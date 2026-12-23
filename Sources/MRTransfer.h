#import <Foundation/Foundation.h>

@interface MRTransfer : NSObject
@property(copy) NSString *problem;
@property NSTimeInterval retry;
- (NSData *)fetch:(NSURL *)url html:(BOOL)html;
@end
