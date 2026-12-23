#import "MRStore.h"

typedef NS_ENUM(NSInteger, MRStep) { MRSearch, MRDetails, MRChapters, MRImages };

// Each request is a single immutable snapshot of the source preferences.
@interface MRCatalog : NSObject
@property(copy) NSString *source, *query;
@property(copy) NSDictionary *settings, *item;
@property NSInteger page;
@property MRStep step;
+ (instancetype)catalog:(NSString *)source;
- (NSString *)path;
- (NSURL *)url;
- (NSDictionary *)parse:(NSData *)data;
@end

@interface MRComickProvider : MRCatalog
@end
@interface MRMangaDexProvider : MRCatalog
@end
@interface MRBRScansProvider : MRCatalog
- (NSURL *)publicURL;
- (NSDictionary *)parsePublic:(NSData *)data;
@end
@interface MRWeebCentralProvider : MRCatalog
@end

void MRRegisterSources(void);
