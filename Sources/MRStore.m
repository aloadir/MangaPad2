#import "MRStore.h"

static NSDictionary *fresh(void) {
    return @{@"schemaVersion":@1, @"settings":@{@"uiLang":@"en", @"langs":@[@"pt-br",@"en"],
        @"mode":@"rtl", @"twoUp":@YES, @"auto":@YES, @"awake":@YES, @"theme":@0},
        @"sourceSettings":@{}, @"library":@[], @"progress":@{}, @"modes":@{},
        @"pairs":@{}, @"seen":@{}, @"recents":@[], @"updates":@[]};
}
static BOOL modeOK(id value) {
    return [@[@"ltr",@"rtl",@"vertical"] containsObject:value];
}
static NSMutableDictionary *decode(NSData *data) {
    if (!data) return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:NULL];
    if (![obj isKindOfClass:NSDictionary.class] || ![obj[@"schemaVersion"] isEqual:@1]) return nil;
    NSDictionary *defaults = fresh();
    for (NSString *key in defaults) {
        Class type = [defaults[key] isKindOfClass:NSArray.class] ? NSArray.class :
                     [defaults[key] isKindOfClass:NSDictionary.class] ? NSDictionary.class : NSNumber.class;
        if (![obj[key] isKindOfClass:type]) return nil;
    }
    for (NSDictionary *item in obj[@"library"]) {
        if (![item isKindOfClass:NSDictionary.class]) return nil;
        for (NSString *key in @[@"key",@"id",@"source",@"title",@"slug"])
            if (![item[key] isKindOfClass:NSString.class]) return nil;
    }
    if (!modeOK(obj[@"settings"][@"mode"]) || ![obj[@"settings"][@"twoUp"] isKindOfClass:NSNumber.class]) return nil;
    for (NSString *key in obj[@"sourceSettings"])
        if (![MRSourceRegistry validSettings:obj[@"sourceSettings"][key] source:key]) return nil;
    for (NSDictionary *m in [obj[@"modes"] allValues])
        if (![m isKindOfClass:NSDictionary.class] || (m[@"m"] && !modeOK(m[@"m"])) ||
            (m[@"two"] && ![m[@"two"] isKindOfClass:NSNumber.class])) return nil;
    for (NSDictionary *p in [obj[@"progress"] allValues]) {
        if (![p isKindOfClass:NSDictionary.class]) return nil;
        for (NSString *key in @[@"p",@"c",@"r",@"t"]) if (![p[key] isKindOfClass:NSNumber.class]) return nil;
        if ([p[@"p"] integerValue]<0 || [p[@"p"] integerValue]>=[p[@"c"] integerValue]) return nil;
    }
    return obj;
}

@implementation MRStore {
    NSString *_path, *_backup;
    NSMutableDictionary *_state;
    BOOL _dirty;
}
- (instancetype)initWithFolder:(NSString *)folder error:(NSError **)error {
    if (!(self=[super init])) return nil;
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:error]) return nil;
    _path = [folder stringByAppendingPathComponent:@"state.json"];
    _backup = [_path stringByAppendingString:@".bak"];
    _state = decode([NSData dataWithContentsOfFile:_path]);
    if (!_state) {
        _state = decode([NSData dataWithContentsOfFile:_backup]);
        if (_state) _dirty = _recovered = YES;
        else if ([fm fileExistsAtPath:_path] || [fm fileExistsAtPath:_backup]) {
            if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:nil];
            return nil;
        } else {
            _state = decode([NSJSONSerialization dataWithJSONObject:fresh() options:0 error:error]);
            _dirty = YES;
        }
    }
    return self;
}
- (NSDictionary *)snapshot {
    NSData *data = [NSJSONSerialization dataWithJSONObject:_state options:0 error:NULL];
    return [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
}
- (void)changed {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveLater) object:nil];
    _dirty = YES;
    [self performSelector:@selector(saveLater) withObject:nil afterDelay:1];
}
- (void)setLanguage:(NSString *)language {
    if (![@[@"pt-br",@"en"] containsObject:language]) return;
    _state[@"settings"][@"uiLang"]=language;
    [self changed];
}
// Search may supply only the Comick slug. After details load prefer the HID.
// A slug can alias a provisional ID, but never two different known HIDs.
- (BOOL)entry:(NSDictionary *)entry matches:(NSDictionary *)series source:(NSString *)source {
    if (![entry[@"source"] isEqual:source]) return NO;
    if ([entry[@"id"] isEqual:series[@"id"]]) return YES;
    NSString *slug=series[@"slug"];
    return [source isEqual:@"comick"] && slug.length && [entry[@"slug"] isEqual:slug] &&
        ([entry[@"id"] isEqual:slug] || [series[@"id"] isEqual:slug]);
}
- (BOOL)hasFavorite:(NSDictionary *)series source:(NSString *)source {
    for (NSDictionary *entry in _state[@"library"])
        if ([self entry:entry matches:series source:source]) return YES;
    return NO;
}
- (BOOL)favorite:(NSDictionary *)series source:(NSString *)source remove:(BOOL)remove {
    MRSeries *model=[MRSeries new];
    model.sourceId=source;
    model.ident=series[@"id"];
    NSString *key=model.key;
    if (!key || ![MRSourceRegistry sources][source] || ![series[@"title"] length]) return NO;
    NSMutableArray *library=_state[@"library"];
    for (NSDictionary *entry in library.copy)
        if ([self entry:entry matches:series source:source]) [library removeObject:entry];
    if (!remove) [library insertObject:@{@"key":key,@"source":source,@"id":model.ident,
        @"title":series[@"title"],@"slug":series[@"slug"] ?: @"",@"kind":@"remote"} atIndex:0];
    [self changed];
    return YES;
}
- (void)saveLater {
    NSError *error=nil;
    if (![self flush:&error]) NSLog(@"State write failed: %@",error);
}
- (BOOL)flush:(NSError **)error {
    if (!_dirty) return YES;
    NSData *data = [NSJSONSerialization dataWithJSONObject:_state options:0 error:error];
    if (!decode(data)) return NO;
    NSData *old = [NSData dataWithContentsOfFile:_path];
    if (decode(old) && ![old writeToFile:_backup options:NSDataWritingAtomic error:error]) return NO;
    if (![data writeToFile:_path options:NSDataWritingAtomic error:error]) return NO;
    _dirty = NO;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveLater) object:nil];
    return YES;
}
- (NSDictionary *)sourceSettings:(NSString *)sourceId {
    NSMutableDictionary *result = [[MRSourceRegistry defaultsFor:sourceId] mutableCopy];
    [result addEntriesFromDictionary:_state[@"sourceSettings"][sourceId] ?: @{}];
    if (result[@"languages"]) result[@"languages"] = [result[@"languages"] copy];
    return result.copy;
}
- (BOOL)configure:(NSString *)sourceId changes:(NSDictionary *)changes {
    if (![MRSourceRegistry validSettings:changes source:sourceId]) return NO;
    NSMutableDictionary *result = [[self sourceSettings:sourceId] mutableCopy];
    [result addEntriesFromDictionary:changes];
    NSData *serialized = [NSJSONSerialization dataWithJSONObject:result options:0 error:NULL];
    if (!serialized) return NO;
    _state[@"sourceSettings"][sourceId] = [NSJSONSerialization JSONObjectWithData:serialized options:0 error:NULL];
    [self changed];
    return YES;
}
- (BOOL)canUse:(NSString *)operation source:(NSString *)sourceId {
    MRSource *source = [MRSourceRegistry sources][sourceId];
    if ([operation isEqual:@"download"] && [sourceId isEqual:@"weebcentral"]) return NO;
    return [[self sourceSettings:sourceId][@"enabled"] boolValue] && [source.capabilities containsObject:operation];
}
- (BOOL)setDefaultMode:(NSString *)mode twoUp:(BOOL)two {
    if (!modeOK(mode)) return NO;
    _state[@"settings"][@"mode"] = mode;
    _state[@"settings"][@"twoUp"] = @(two);
    [self changed];
    return YES;
}
- (BOOL)setMode:(NSString *)mode twoUp:(NSNumber *)two forSeries:(NSString *)key {
    if (!key.length || (mode && !modeOK(mode)) || (two && ![@[@YES,@NO] containsObject:two])) return NO;
    NSMutableDictionary *modes = _state[@"modes"];
    if (!mode && !two) [modes removeObjectForKey:key];
    else {
        NSMutableDictionary *m = [modes[key] mutableCopy] ?: [NSMutableDictionary dictionary];
        if (mode) m[@"m"] = mode;
        if (two) m[@"two"] = two;
        modes[key] = m;
    }
    [self changed];
    return YES;
}
- (NSDictionary *)optionsFor:(NSString *)key longStrip:(BOOL)strip {
    NSDictionary *m = _state[@"modes"][key], *s = _state[@"settings"];
    return @{@"m":m[@"m"] ?: (strip ? @"vertical" : s[@"mode"]), @"two":m[@"two"] ?: s[@"twoUp"]};
}
- (void)recordPage:(NSInteger)page count:(NSInteger)count chapter:(NSString *)key {
    if (!key.length || page<0 || page>=count) return;
    BOOL read = [_state[@"progress"][key][@"r"] boolValue] || page==count-1;
    _state[@"progress"][key] = @{@"p":@(page),@"c":@(count),@"r":@(read),
        @"t":@((long long)([NSDate date].timeIntervalSince1970*1000))};
    [self changed];
}
- (NSInteger)resumePage:(NSString *)key {
    NSDictionary *p = _state[@"progress"][key];
    return [p[@"r"] boolValue] ? 0 : [p[@"p"] integerValue];
}
@end
