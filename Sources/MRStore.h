#import "MRModels.h"

// Main-thread state. All writes are serialized on the owning thread.
@interface MRStore : NSObject
@property(readonly) BOOL recovered;
- (instancetype)initWithFolder:(NSString *)folder error:(NSError **)error;
- (NSDictionary *)snapshot;
- (BOOL)hasFavorite:(NSDictionary *)series source:(NSString *)source;
- (BOOL)favorite:(NSDictionary *)series source:(NSString *)source remove:(BOOL)remove;
- (void)setLanguage:(NSString *)language;
- (NSDictionary *)sourceSettings:(NSString *)sourceId;
- (BOOL)configure:(NSString *)sourceId changes:(NSDictionary *)changes;
- (BOOL)canUse:(NSString *)operation source:(NSString *)sourceId;
- (BOOL)setDefaultMode:(NSString *)mode twoUp:(BOOL)two;
- (BOOL)setMode:(NSString *)mode twoUp:(NSNumber *)two forSeries:(NSString *)key;
- (NSDictionary *)optionsFor:(NSString *)key longStrip:(BOOL)strip;
- (void)recordPage:(NSInteger)page count:(NSInteger)count chapter:(NSString *)key;
- (NSInteger)resumePage:(NSString *)key;
- (BOOL)flush:(NSError **)error;
@end
