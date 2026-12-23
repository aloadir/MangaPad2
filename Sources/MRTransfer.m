#import "MRTransfer.h"
#define LIMIT (12*1024*1024)
#define AGENT "MangaPad/2.0 (iPad; iOS 9; personal manga reader)"
#ifdef MR_CURL
#include <curl/curl.h>
static size_t collect(char *ptr,size_t unit,size_t n,void *context) {
    NSMutableData *data=(__bridge NSMutableData *)context;
    if (unit && n>(LIMIT-data.length)/unit) return 0;
    [data appendBytes:ptr length:unit*n];
    return unit*n;
}
#else
@interface MRTransfer () <NSURLSessionDataDelegate>
@property(strong) NSMutableData *buffer;
@property(strong) NSCondition *condition;
@property BOOL finished;
@property BOOL html;
@end
#endif

@implementation MRTransfer
- (BOOL)accept:(NSInteger)code type:(NSString *)type html:(BOOL)html {
    if (code==429) {
        self.retry=MAX(self.retry,60);
        self.problem=@"Rate limit reached. Please wait before trying again.";
    } else if (code!=200) {
        self.problem=[NSString stringWithFormat:@"Catalog returned HTTP %ld.",(long)code];
    } else if (!html && ![type.lowercaseString containsString:@"json"]) {
        self.problem=@"Expected JSON. The source may require browser verification.";
    } else if (html && ![type.lowercaseString containsString:@"html"]) {
        self.problem=@"Expected a catalog page.";
    }
    return !self.problem;
}
#ifdef MR_CURL
- (NSData *)fetch:(NSURL *)url html:(BOOL)html {
    static BOOL initialized;
    if (!initialized) initialized=curl_global_init(CURL_GLOBAL_DEFAULT)==CURLE_OK;
    NSString *cert=[NSBundle.mainBundle pathForResource:@"cacert" ofType:@"pem"];
    if (!initialized || !cert) { self.problem=@"Missing TLS configuration."; return nil; }
    CURL *easy=curl_easy_init();
    CURLM *multi=curl_multi_init();
    if (!easy || !multi) {
        if (easy) curl_easy_cleanup(easy);
        if (multi) curl_multi_cleanup(multi);
        return nil;
    }
    NSMutableData *data=[NSMutableData data];
    curl_easy_setopt(easy,CURLOPT_URL,url.absoluteString.UTF8String);
    curl_easy_setopt(easy,CURLOPT_CAINFO,cert.fileSystemRepresentation);
    curl_easy_setopt(easy,CURLOPT_PROTOCOLS_STR,"https");
    curl_easy_setopt(easy,CURLOPT_USERAGENT,AGENT);
    curl_easy_setopt(easy,CURLOPT_NOSIGNAL,1L);
    curl_easy_setopt(easy,CURLOPT_CONNECTTIMEOUT,25L);
    curl_easy_setopt(easy,CURLOPT_TIMEOUT,60L);
    curl_easy_setopt(easy,CURLOPT_LOW_SPEED_LIMIT,50L);
    curl_easy_setopt(easy,CURLOPT_LOW_SPEED_TIME,30L);
    curl_easy_setopt(easy,CURLOPT_WRITEFUNCTION,collect);
    curl_easy_setopt(easy,CURLOPT_WRITEDATA,(__bridge void *)data);
    int running=1, left=0;
    CURLMcode rc=curl_multi_add_handle(multi,easy);
    while (rc==CURLM_OK && running) {
        rc=curl_multi_perform(multi,&running);
        if (running && rc==CURLM_OK) rc=curl_multi_poll(multi,NULL,0,500,NULL);
    }
    CURLMsg *msg=curl_multi_info_read(multi,&left);
    if (!msg || msg->msg!=CURLMSG_DONE) self.problem=@"Connection failed.";
    else if (msg->data.result==CURLE_COULDNT_RESOLVE_HOST) {
        self.dnsFailure=YES;
        self.problem=@"Could not resolve the catalog hostname.";
    }
    else if (msg->data.result==CURLE_PEER_FAILED_VERIFICATION)
        self.problem=@"Certificate refused. Check the iPad date and time.";
    else if (msg->data.result!=CURLE_OK) self.problem=[NSString stringWithUTF8String:curl_easy_strerror(msg->data.result)];
    else {
        long code=0;
        char *mime=NULL;
        curl_off_t delay=0;
        curl_easy_getinfo(easy,CURLINFO_RESPONSE_CODE,&code);
        curl_easy_getinfo(easy,CURLINFO_CONTENT_TYPE,&mime);
        curl_easy_getinfo(easy,CURLINFO_RETRY_AFTER,&delay);
        if (code==429) self.retry=(double)delay;
        [self accept:code type:mime?[NSString stringWithUTF8String:mime]:@"" html:html];
    }
    curl_multi_remove_handle(multi,easy);
    curl_easy_cleanup(easy);
    curl_multi_cleanup(multi);
    return self.problem?nil:data;
}
#else
- (NSData *)fetch:(NSURL *)url html:(BOOL)html {
    self.html=html;
    self.buffer=[NSMutableData data];
    self.condition=[NSCondition new];
    NSURLSessionConfiguration *config=[NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.timeoutIntervalForRequest=25;
    config.timeoutIntervalForResource=60;
    config.HTTPShouldSetCookies=NO;
    NSURLSession *session=[NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:nil];
    NSMutableURLRequest *req=[NSMutableURLRequest requestWithURL:url];
    [req setValue:[NSString stringWithUTF8String:AGENT] forHTTPHeaderField:@"User-Agent"];
    [self.condition lock];
    [[session dataTaskWithRequest:req] resume];
    while (!self.finished) [self.condition wait];
    [self.condition unlock];
    [session finishTasksAndInvalidate];
    return self.problem?nil:self.buffer;
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
 willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
 completionHandler:(void (^)(NSURLRequest *))completion {
    self.problem=@"Unexpected redirect. Check source availability.";
    completion(nil);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
 didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completion {
    NSHTTPURLResponse *http=(NSHTTPURLResponse *)response;
    if (http.statusCode==429) self.retry=[http.allHeaderFields[@"Retry-After"] doubleValue];
    if (response.expectedContentLength>LIMIT) self.problem=@"Catalog response too large.";
    completion([self accept:http.statusCode type:response.MIMEType html:self.html]?NSURLSessionResponseAllow:NSURLSessionResponseCancel);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    if (data.length>LIMIT-self.buffer.length) { self.problem=@"Catalog response too large."; [task cancel]; }
    else [self.buffer appendData:data];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    [self.condition lock];
    self.dnsFailure=[error.domain isEqual:NSURLErrorDomain] &&
        (error.code==NSURLErrorCannotFindHost || error.code==NSURLErrorDNSLookupFailed);
    if (error && !self.problem) self.problem=(error.code<=-1200 && error.code>=-1206)?
        @"TLS failed. Check the iPad date and use the curl build.":error.localizedDescription;
    self.finished=YES;
    [self.condition signal];
    [self.condition unlock];
}
#endif
@end
