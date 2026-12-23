#import "MRModels.h"
#import "MRCore.h"
#include <stdlib.h>
#include <string.h>

static NSString *remote(NSString *source, NSString *series, NSString *chapter) {
    NSUInteger bytes = 16;
    for (NSString *part in @[source ?: @"",series ?: @"",chapter ?: @""]) {
        NSUInteger n = [part lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        if (n > 65536 || !part.UTF8String || strlen(part.UTF8String) != n) return nil;
        bytes += 3*n;
    }
    char *buffer = malloc(bytes);
    size_t n = MRKey(buffer,bytes,source.UTF8String,series.UTF8String,chapter.UTF8String);
    NSString *result = n ? [[NSString alloc] initWithBytes:buffer length:n encoding:NSUTF8StringEncoding] : nil;
    free(buffer);
    return result;
}

@implementation MRSeries
- (NSString *)key { return remote(self.sourceId,self.ident,nil); }
@end
@implementation MRChapter
- (NSString *)key {
    if (!self.ident.length) return nil;
    if ([self.kind isEqual:@"remote"]) return remote(self.sourceId,self.mangaId,self.ident);
    if ([@[@"file",@"dir"] containsObject:self.kind] && self.ident.isAbsolutePath)
        return [NSString stringWithFormat:@"%@:%@", self.kind,self.ident.stringByStandardizingPath];
    return nil;
}
@end
@implementation MRPage
@end
@implementation MRSource
- (instancetype)initWithId:(NSString *)key name:(NSString *)name wave:(NSUInteger)wave {
    if ((self = [super init])) {
        _sourceId = [key copy];
        _name = [name copy];
        _wave = wave;
        _languages = @[];
        _capabilities = [NSSet set]; // Added only after provider verification.
    }
    return self;
}
@end

@implementation MRSourceRegistry
+ (NSDictionary *)sources {
    static NSDictionary *all;
    @synchronized(self) {
        if (!all) {
            NSMutableDictionary *map = [NSMutableDictionary dictionary];
            for (NSArray *row in @[
                @[@"mangadex",@"MangaDex",@1], @[@"brscans",@"BRScans",@1],
                @[@"weebcentral",@"Weeb Central",@1], @[@"comick",@"Comick",@1],
                @[@"mangafox",@"MangaFox",@2], @[@"mangahub",@"MangaHub",@2],
                @[@"mangago",@"Mangago",@3], @[@"mangahere",@"MangaHere",@3],
                @[@"asurascans",@"Asura Scans",@3], @[@"mangafire",@"MangaFire",@4]]) {
                map[row[0]] = [[MRSource alloc] initWithId:row[0] name:row[1] wave:[row[2] unsignedIntegerValue]];
            }
            all = map.copy;
        }
        return all;
    }
}
+ (NSDictionary *)defaultsFor:(NSString *)sourceId {
    if (![self sources][sourceId]) return nil;
    NSMutableDictionary *d = [@{@"enabled":@NO, @"languages":@[], @"rating":@"safe"} mutableCopy];
    if ([sourceId isEqual:@"mangadex"]) d[@"quality"] = @"saver";
    return d.copy;
}
+ (BOOL)validSettings:(NSDictionary *)settings source:(NSString *)sourceId {
    NSDictionary *defaults = [self defaultsFor:sourceId];
    if (!defaults || ![settings isKindOfClass:NSDictionary.class]) return NO;
    for (NSString *key in settings) if (!defaults[key]) return NO;
    NSDictionary *s = settings;
    if (s[@"enabled"] && ![@[@NO,@YES] containsObject:s[@"enabled"]]) return NO;
    if (s[@"quality"] && ![@[@"saver",@"original"] containsObject:s[@"quality"]]) return NO;
    if (s[@"rating"] && ![@[@"safe",@"suggestive",@"erotica"] containsObject:s[@"rating"]]) return NO;
    if (s[@"languages"] && ![s[@"languages"] isKindOfClass:NSArray.class]) return NO;
    MRSource *source = [self sources][sourceId];
    for (NSString *lang in s[@"languages"]) {
        if (![lang isKindOfClass:NSString.class] || !lang.length || lang.length>32 ||
            (source.languages.count && ![source.languages containsObject:lang])) return NO;
    }
    return YES;
}
@end

NSString *MRText(NSString *key, NSString *language) {
    NSDictionary *strings = @{@"library":@[@"Library",@"Biblioteca"],
        @"sources":@[@"Online Sources",@"Fontes online"], @"files":@[@"Files",@"Arquivos"],
        @"updates":@[@"Updates",@"Atualizações"], @"settings":@[@"Settings",@"Configurações"],
        @"defaults":@[@"Use the defaults",@"Usar os padrões"]};
    return strings[key][[language.lowercaseString isEqual:@"pt-br"] ? 1 : 0] ?: key;
}
