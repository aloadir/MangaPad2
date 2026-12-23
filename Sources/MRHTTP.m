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
            NSData *body=[transfer fetch:request.url html:[key isEqual:@"weebcentral"]];
            if (transfer.retry>0) MRPause(rate,NSProcessInfo.processInfo.systemUptime,transfer.retry);
            NSDictionary *value=body?[request parse:body]:nil;
            NSString *problem=value?nil:(transfer.problem ?: @"Unexpected catalog response. Try again later.");
            [[NSOperationQueue mainQueue] addOperationWithBlock:^{done(value,problem);}];
        }
    }];
}
@end
