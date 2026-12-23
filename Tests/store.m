#import "MRStore.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
        NSString *file = [folder stringByAppendingPathComponent:@"state.json"];
        MRStore *s = [[MRStore alloc] initWithFolder:folder error:NULL];
        assert(s && [MRSourceRegistry sources].count==10);
        MRSeries *a = [MRSeries new];
        a.sourceId=@"comick";
        a.ident=@"same:1";
        NSString *key=a.key;
        assert([key isEqual:@"remote:comick:same%3A1"]);
        a.sourceId=@"mangadex";
        assert(![key isEqual:a.key]);
        MRChapter *c=[MRChapter new];
        c.kind=@"remote";
        c.sourceId=a.sourceId;
        c.mangaId=a.ident;
        c.number=@"10.5";
        c.ident=@"group1";
        NSString *first=c.key;
        c.ident=@"group2";
        assert(![first isEqual:c.key]);
        assert([s configure:@"mangadex" changes:@{@"quality":@"original"}]);
        assert(![s configure:@"comick" changes:@{@"quality":@"original"}]);
        assert(![s configure:@"mangadire" changes:@{}]);
        assert([s configure:@"weebcentral" changes:@{@"enabled":@YES}]);
        assert(![s canUse:@"download" source:@"weebcentral"]);
        assert([s setMode:@"vertical" twoUp:@NO forSeries:key]);
        assert([s setMode:@"ltr" twoUp:@YES forSeries:a.key]);
        assert([s setDefaultMode:@"rtl" twoUp:NO]);
        [s recordPage:2 count:4 chapter:first];
        [s recordPage:3 count:4 chapter:c.key];
        [s recordPage:1 count:4 chapter:c.key];
        assert([s flush:NULL]);
        s=[[MRStore alloc] initWithFolder:folder error:NULL];
        assert([s resumePage:first]==2 && [s resumePage:c.key]==0);
        assert([[s sourceSettings:@"mangadex"][@"quality"] isEqual:@"original"]);
        assert(![s sourceSettings:@"comick"][@"quality"]);
        assert([[s optionsFor:key longStrip:NO][@"m"] isEqual:@"vertical"]);
        assert([[s optionsFor:a.key longStrip:NO][@"two"] boolValue]);
        assert([s setMode:nil twoUp:nil forSeries:key]);
        assert([[s optionsFor:key longStrip:NO][@"m"] isEqual:@"rtl"]);
        assert([[s optionsFor:key longStrip:YES][@"m"] isEqual:@"vertical"]);
        assert([s flush:NULL]);
        assert([@"{" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        s=[[MRStore alloc] initWithFolder:folder error:NULL];
        assert(s.recovered && [s resumePage:first]==2);
        assert([[s optionsFor:key longStrip:NO][@"m"] isEqual:@"vertical"]);
        assert([s flush:NULL]);
        s=[[MRStore alloc] initWithFolder:folder error:NULL];
        assert(s && !s.recovered);
        for (NSString *path in @[file,[file stringByAppendingString:@".bak"]])
            assert([@"{}" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        assert(![[MRStore alloc] initWithFolder:folder error:NULL]);
        assert([NSFileManager.defaultManager removeItemAtPath:folder error:NULL]);
    }
    return 0;
}
