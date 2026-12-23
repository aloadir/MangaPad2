#import <Foundation/Foundation.h>

@interface MRTransfer : NSObject
@property(copy) NSString *problem;
@property NSTimeInterval retry;
@property BOOL dnsFailure;
- (NSData *)fetch:(NSURL *)url html:(BOOL)html;
@end
