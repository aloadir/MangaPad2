#import <Foundation/Foundation.h>

@interface MRSeries : NSObject
@property(copy) NSString *sourceId, *ident, *title, *author, *artist, *desc, *status;
@property(copy) NSString *coverFile, *originalLang;
@property(copy) NSArray *langs;
@property BOOL longStrip;
- (NSString *)key;
@end

@interface MRChapter : NSObject
// Remote ident is the provider's stable release ID, never the chapter number.
@property(copy) NSString *kind, *sourceId, *ident, *mangaId, *number, *volume, *title;
@property(copy) NSString *lang, *group, *readableAt, *externalURL, *variant;
@property(copy) NSDictionary *sourceData;
@property NSInteger pages;
- (NSString *)key;
@end

// Transient. Never serialize page URLs or request headers in state.json.
@interface MRPage : NSObject
@property NSInteger index;
@property(copy) NSString *imageURL;
@property(copy) NSDictionary *headers, *sourceMetadata, *transformation;
@end

@interface MRSource : NSObject
@property(readonly,copy) NSString *sourceId, *name;
@property(copy) NSString *baseURL, *rating, *version, *lastVerifiedAt;
@property(copy) NSArray *languages;
@property(copy) NSSet *capabilities;
@property(readonly) NSUInteger wave;
@end

@interface MRSourceRegistry : NSObject
+ (NSDictionary *)sources;
+ (NSDictionary *)defaultsFor:(NSString *)sourceId;
+ (BOOL)validSettings:(NSDictionary *)settings source:(NSString *)sourceId;
@end

NSString *MRText(NSString *key, NSString *language);
