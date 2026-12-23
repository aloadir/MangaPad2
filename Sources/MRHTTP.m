#import "MRHTTP.h"
#import "MRTransfer.h"
#import "MRRate.h"

// Catalog operations are serialized. No credentials, document cookies or image bytes.
@implementation MRHTTP
+ (void)load:(MRCatalog *)request store:(MRStore *)store completion:(MRCompletion)done {
    static NSOperationQueue *queue;
    if (!queue) {
        queue=[NSOperationQueue new];
        queue.maxConcurrentOperationCount=1;
    }
    NSString *op=@[@"search",@"details",@"chapters",@"metadata"][request.step];
    if (![store canUse:op source:request.source] || !request.url) {
        done(nil,@"Source unavailable. Check Settings.");
        return;
    }
    [queue addOperationWithBlock:^{
        @autoreleasepool {
            static MRRate rates[4];
            NSString *key=request.source;
            NSUInteger position=[@[@"mangadex",@"comick",@"brscans",@"weebcentral"] indexOfObject:key];
            if (position==NSNotFound) {
                [[NSOperationQueue mainQueue] addOperationWithBlock:^{done(nil,@"Unsupported catalog.");}];
                return;
            }
            MRRate *rate=&rates[position];
            BOOL dex=[key isEqual:@"mangadex"];
            BOOL atHome=dex && request.step==MRImages;
            double wait=MRDelay(rate,NSProcessInfo.processInfo.systemUptime,atHome);
            if (wait>2.1) {
                [[NSOperationQueue mainQueue] addOperationWithBlock:^{done(nil,@"Rate limit. Please try again later.");}];
                return;
            }
            if (wait>0) [NSThread sleepForTimeInterval:wait];
            __block BOOL active=NO;
            [[NSOperationQueue mainQueue] addOperations:@[[NSBlockOperation blockOperationWithBlock:^{
                active=[store canUse:op source:key];
            }]] waitUntilFinished:YES];
            double now=NSProcessInfo.processInfo.systemUptime;
            double gap=[key isEqual:@"weebcentral"] ? 2.0 : (dex ? 0.26 : 0.4);
            if (!active || !MRBegin(rate,now,gap,atHome)) {
                [[NSOperationQueue mainQueue] addOperationWithBlock:^{done(nil,active?@"Try again in a minute.":@"Source disabled.");}];
                return;
            }
            MRTransfer *transfer=[MRTransfer new];
            BOOL siteRelease=[key isEqual:@"brscans"] && request.step==MRImages && [request.item[@"variant"] isEqual:@"Site"];
            NSData *body=siteRelease?nil:[transfer fetch:request.url html:[key isEqual:@"weebcentral"]];
            NSDictionary *value=nil;
            if ((siteRelease || transfer.dnsFailure) && [request isKindOfClass:MRBRScansProvider.class]) {
                MRBRScansProvider *br=(MRBRScansProvider *)request;
                NSURL *url=br.publicURL;
                if (url) {
                    transfer=[MRTransfer new];
                    NSData *html=[transfer fetch:url html:YES];
                    if (html) value=[br parsePublic:html];
                    if (!value && !transfer.problem) transfer.problem=@"BRScans public page unavailable.";
                }
            } else if (body) value=[request parse:body];
            if (transfer.retry>0) MRPause(rate,NSProcessInfo.processInfo.systemUptime,transfer.retry);
            NSString *problem=value?nil:(transfer.problem ?: @"Unexpected catalog response. Try again later.");
            [[NSOperationQueue mainQueue] addOperationWithBlock:^{done(value,problem);}];
        }
    }];
}
@end
