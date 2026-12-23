#import "MRCatalog.h"

typedef void (^MRCompletion)(NSDictionary *value, NSString *problem);
@interface MRHTTP : NSObject
+ (void)load:(MRCatalog *)request store:(MRStore *)store completion:(MRCompletion)done;
@end
