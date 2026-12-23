#import "MRCatalog.h"
#include <assert.h>

static NSDictionary *parse(MRCatalog *provider, MRStep step, id fixture) {
    provider.step=step;
    return [provider parse:[NSJSONSerialization dataWithJSONObject:fixture options:0 error:NULL]];
}
static NSData *html(NSString *text) {
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

int main(void) {
    @autoreleasepool {
        MRRegisterSources();
        MRCatalog *c=[MRCatalog catalog:@"comick"];
        c.settings=@{@"languages":@[@"en"]};
        c.query=@"A & B";
        assert([c.url.absoluteString isEqual:@"https://api.comick.dev/v1.0/search/?page=1&limit=15&q=A%20%26%20B"]);
        NSDictionary *search=parse(c,MRSearch,@[@{@"slug":@"00-title",@"title":@"Example",@"hid":@"Book"}]);
        c.item=search[@"rows"][0];
        c.step=MRDetails;
        assert([c.path isEqual:@"/v1.0/comic/00-title/"]);
        c.item=parse(c,MRDetails,@{@"comic":@{@"hid":@"Book",@"title":@"Example"}});
        c.step=MRChapters;
        assert([c.path isEqual:@"/v1.0/comic/Book/chapters?lang=en&page=1&limit=12"]);
        NSDictionary *chapters=parse(c,MRChapters,@{@"chapters":@[@{@"hid":@"Release",@"chap":@"1.5",@"lang":@"en"}],@"total":@20});
        assert([chapters[@"more"] boolValue]);
        c.item=chapters[@"rows"][0];
        c.step=MRImages;
        assert([c.path isEqual:@"/chapter/Release/get_images"]);
        MRPage *image=[parse(c,MRImages,@[@{@"b2key":@"page.jpg",@"w":@20}])[@"pages"] firstObject];
        assert(image && !image.imageURL && [image.sourceMetadata[@"w"] isEqual:@20]);
        assert([parse(c,MRImages,@[])[@"pages"] count]==0);
        assert(![c parse:html(@"<html>Access denied</html>")]);

        MRCatalog *m=[MRCatalog catalog:@"mangadex"];
        m.settings=@{@"quality":@"saver",@"rating":@"safe"};
        assert([m.path containsString:@"contentRating%5B%5D=safe"]);
        assert(![m.path containsString:@"suggestive"]);
        NSDictionary *feed=parse(m,MRChapters,@{@"result":@"ok",@"total":@1,@"data":@[
            @{@"id":@"release",@"attributes":@{@"chapter":@"10.5",@"externalUrl":@"https://example.org/"}}]});
        assert([feed[@"rows"][0][@"external"] boolValue]);
        NSDictionary *atHome=@{@"result":@"ok",@"baseUrl":@"https://example.org",@"chapter":
            @{@"hash":@"abc",@"dataSaver":@[@"s.jpg"],@"data":@[@"f.jpg"]}};
        image=[parse(m,MRImages,atHome)[@"pages"] firstObject];
        assert([image.imageURL isEqual:@"https://example.org/data-saver/abc/s.jpg"]);
        m.settings=@{@"quality":@"original"};
        image=[parse(m,MRImages,atHome)[@"pages"] firstObject];
        assert([image.imageURL isEqual:@"https://example.org/data/abc/f.jpg"]);

        MRCatalog *br=[MRCatalog catalog:@"brscans"];
        NSDictionary *detail=parse(br,MRDetails,@{@"id":@1,@"title":@"Livro",@"chapters":@[@{@"id":@2,@"title":@"Capítulo"}]});
        assert([detail[@"rows"] count]==3);
        br.item=detail[@"rows"][0];
        NSDictionary *variants=@{@"pages":@[@{@"images":@{@"translated":@"https://example.org/br.jpg"}}]};
        assert([parse(br,MRImages,variants)[@"pages"] count]==1);
        br.item=detail[@"rows"][1];
        assert([parse(br,MRImages,variants)[@"pages"] count]==0);

        MRBRScansProvider *site=(MRBRScansProvider *)[MRCatalog catalog:@"brscans"];
        site.query=@"genio";
        assert([site.publicURL.absoluteString isEqual:@"https://brscans.vercel.app/mangas"]);
        NSData *index=html(@"<a href='/manga/211'>O Gênio</a><a href='/manga/211'>Repeat</a><a href='/manga/200'>Other</a><a href='/manga/211/chapter/3'>Chapter</a>");
        NSDictionary *matches=[site parsePublic:index];
        assert([matches[@"rows"] count]==1);
        site.item=matches[@"rows"][0];
        site.step=MRDetails;
        NSDictionary *book=[site parsePublic:html(@"<a href='/manga/211/chapter/3'>Ch 3</a><a href='/manga/2/chapter/4'>Other</a>")];
        assert([book[@"rows"] count]==1);
        site.item=book[@"rows"][0];
        site.step=MRImages;
        assert([site.publicURL.path isEqual:@"/manga/211/chapter/3"]);
        assert([[site parsePublic:html(@"<img alt='Página 1' src='https://example.org/1.jpg'>")][@"pages"] count]==1);
        assert(![site parsePublic:html(@"<html>Access denied</html>")]);

        MRCatalog *wc=[MRCatalog catalog:@"weebcentral"];
        NSData *links=html(@"<article><section><a href='/series/X/Example'><div>Tag</div><div>Example</div></a></section></article>");
        wc.item=[wc parse:links][@"rows"][0];
        assert([wc.item[@"title"] isEqual:@"Example"]);
        wc.step=MRChapters;
        assert([wc.path isEqual:@"/series/X/full-chapter-list"]);
        wc.item=[wc parse:html(@"<div><a href='/chapters/Y'>Chapter 1</a></div>")][@"rows"][0];
        wc.step=MRImages;
        assert([wc.path hasPrefix:@"/chapters/Y/images"]);
        assert([[wc parse:html(@"<section x-data='scroll'><img src='https://example.org/page.jpg'></section>")][@"pages"] count]==1);

        NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        MRStore *s=[[MRStore alloc] initWithFolder:dir error:NULL];
        assert(![s canUse:@"search" source:@"comick"]);
        assert([s configure:@"comick" changes:@{@"enabled":@YES}]);
        assert([s canUse:@"search" source:@"comick"]);
        assert([s favorite:search[@"rows"][0] source:@"comick" remove:NO]);
        assert([s favorite:search[@"rows"][0] source:@"comick" remove:NO]);
        assert([s flush:NULL]);
        s=[[MRStore alloc] initWithFolder:dir error:NULL];
        assert([s.snapshot[@"library"] count]==1);
        assert([s hasFavorite:search[@"rows"][0] source:@"comick"]);
        assert(![s hasFavorite:search[@"rows"][0] source:@"mangadex"]);
        NSDictionary *partial=@{@"id":@"00-title",@"slug":@"00-title",@"title":@"Example"};
        assert([s hasFavorite:partial source:@"comick"]);
        assert([s favorite:partial source:@"comick" remove:YES]);
        assert([s favorite:partial source:@"comick" remove:NO]);
        assert([s flush:NULL]);
        s=[[MRStore alloc] initWithFolder:dir error:NULL];
        assert([s hasFavorite:search[@"rows"][0] source:@"comick"]);
        assert([s favorite:search[@"rows"][0] source:@"comick" remove:YES]);
        assert([s.snapshot[@"library"] count]==0);
        assert([s flush:NULL]);
        assert([NSFileManager.defaultManager removeItemAtPath:dir error:NULL]);
    }
    return 0;
}
