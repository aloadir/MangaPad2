#import "MRCatalog.h"
#include <libxml/HTMLparser.h>
#include <libxml/xpath.h>

static NSDictionary *hosts(void) {
    return @{@"mangadex":@"https://api.mangadex.org",
             @"comick":@"https://api.comick.dev",
             @"brscans":@"https://3wzrvo9ltl.execute-api.sa-east-1.amazonaws.com/dev",
             @"weebcentral":@"https://weebcentral.com"};
}
void MRRegisterSources(void) {
    for (NSString *key in hosts()) {
        MRSource *source = [MRSourceRegistry sources][key];
        source.baseURL = hosts()[key];
        source.capabilities = [NSSet setWithArray:@[@"search",@"details",@"chapters",@"metadata"]];
        source.version = @"0.3";
    }
}

static NSDictionary *map(id obj) { return [obj isKindOfClass:NSDictionary.class] ? obj : @{}; }
static NSArray *list(id obj) { return [obj isKindOfClass:NSArray.class] ? obj : nil; }
static NSString *str(id value) {
    if ([value isKindOfClass:NSNumber.class]) return [value stringValue];
    return [value isKindOfClass:NSString.class] ? value : @"";
}
static NSString *escaped(NSString *s) {
    NSCharacterSet *safe = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~"];
    return [str(s) stringByAddingPercentEncodingWithAllowedCharacters:safe];
}
static id json(NSData *data) {
    return data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
}
static NSDictionary *result(NSArray *rows, BOOL more) {
    return rows ? @{@"rows":rows,@"more":@(more)} : nil;
}
static NSDictionary *series(NSString *identifier,NSString *title,NSString *slug,NSString *desc) {
    return @{@"id":identifier,@"title":title,@"slug":slug,@"desc":desc};
}
static NSDictionary *chapter(NSString *identifier, NSString *name, NSString *lang, NSString *variant) {
    return @{@"id":identifier,@"title":name.length?name:identifier,@"lang":lang,@"variant":variant};
}
static NSDictionary *pages(NSArray *items) {
    return items ? @{@"pages":items} : nil;
}
static MRPage *page(NSUInteger i, NSString *url, NSDictionary *metadata) {
    MRPage *p = [MRPage new];
    p.index = (NSInteger)i;
    p.sourceMetadata = metadata;
    if (url.length) {
        NSURL *u = [NSURL URLWithString:url];
        if (![u.scheme.lowercaseString isEqual:@"https"] || !u.host.length) return nil;
        p.imageURL = url;
    }
    return p;
}
@implementation MRCatalog
+ (instancetype)catalog:(NSString *)key {
    Class type = @{@"comick":MRComickProvider.class,@"mangadex":MRMangaDexProvider.class,
                   @"brscans":MRBRScansProvider.class,@"weebcentral":MRWeebCentralProvider.class}[key];
    MRCatalog *c = [type new];
    c.source = key;
    c.page = 1;
    return c;
}
- (NSURL *)url {
    NSString *path = [self path];
    if (!path.length || self.page<1 || !hosts()[self.source]) return nil;
    return [NSURL URLWithString:[hosts()[self.source] stringByAppendingString:path]];
}
- (NSString *)path { return nil; }
- (NSDictionary *)parse:(NSData *)data { return nil; }
- (NSArray *)langs {
    NSArray *langs = list(self.settings[@"languages"]);
    return langs.count ? langs : @[@"pt-br",@"en"];
}
@end

@implementation MRComickProvider
- (NSString *)path {
    NSString *key = escaped(self.item[@"id"]);
    switch (self.step) {
        case MRSearch: return [NSString stringWithFormat:@"/v1.0/search/?page=%ld&limit=15%@",
            (long)self.page,self.query.length ? [@"&q=" stringByAppendingString:escaped(self.query)] : @""];
        case MRDetails: return [NSString stringWithFormat:@"/v1.0/comic/%@/",escaped(self.item[@"slug"])];
        case MRChapters: return [NSString stringWithFormat:@"/v1.0/comic/%@/chapters?lang=%@&page=%ld&limit=12",
            key,escaped([[self langs] componentsJoinedByString:@","]),(long)self.page];
        case MRImages: return [NSString stringWithFormat:@"/chapter/%@/get_images",key];
    }
    return nil;
}
- (NSDictionary *)parse:(NSData *)data {
    id root = json(data);
    if (self.step==MRDetails) {
        NSDictionary *comic = map(map(root)[@"comic"]);
        if (!str(comic[@"hid"]).length) return nil;
        return series(str(comic[@"hid"]),str(comic[@"title"]),str(self.item[@"slug"]),str(comic[@"desc"]));
    }
    NSArray *items = self.step==MRChapters ? list(map(root)[@"chapters"]) : list(root);
    if (!items) return nil;
    NSMutableArray *rows = [NSMutableArray array];
    for (id value in items) {
        NSDictionary *d = map(value);
        NSString *hid = str(d[@"hid"]);
        if (self.step==MRImages) {
            if (!str(d[@"b2key"]).length && !str(d[@"name"]).length && !str(d[@"url"]).length) return nil;
            MRPage *p = page(rows.count,str(d[@"url"]),d);
            if (!p) return nil;
            [rows addObject:p];
        } else if (self.step==MRSearch && str(d[@"slug"]).length && str(d[@"title"]).length) {
            [rows addObject:series(hid.length?hid:str(d[@"slug"]),str(d[@"title"]),str(d[@"slug"]),@"")];
        } else if (self.step==MRChapters && hid.length) {
            NSString *label = [NSString stringWithFormat:@"%@  %@",str(d[@"chap"]),str(d[@"title"])];
            [rows addObject:chapter(hid,label,str(d[@"lang"]),str(list(d[@"group_name"]).firstObject))];
        }
    }
    if (items.count && !rows.count) return nil;
    if (self.step==MRImages) return pages(rows);
    NSInteger total = [str(map(root)[@"total"]) integerValue];
    BOOL more = self.step==MRSearch ? (items.count==15 && self.page<50) :
        (items.count && (total>0 ? self.page*12<total : items.count==12));
    return result(rows,more);
}
@end

static NSString *localized(id dict) {
    NSDictionary *d = map(dict);
    return str(d[@"en"] ?: d[@"pt-br"] ?: d.allValues.firstObject);
}
static NSString *relation(NSDictionary *d, NSString *type) {
    for (id obj in list(d[@"relationships"])) {
        NSDictionary *r = map(obj);
        if ([r[@"type"] isEqual:type]) return str(map(r[@"attributes"])[@"name"]);
    }
    return @"";
}
@implementation MRMangaDexProvider
- (NSString *)path {
    NSString *key = escaped(self.item[@"id"]);
    if (self.step==MRImages) return [@"/at-home/server/" stringByAppendingString:key];
    if (self.step==MRDetails) return [NSString stringWithFormat:@"/manga/%@?includes%%5B%%5D=author",key];
    BOOL search = self.step==MRSearch;
    long limit = search ? 30 : 100;
    long offset = (self.page-1)*limit;
    NSMutableString *s = [NSMutableString stringWithFormat:@"%@?limit=%ld&offset=%ld&contentRating%%5B%%5D=safe",
        search ? @"/manga" : [NSString stringWithFormat:@"/manga/%@/feed",key],MIN(limit,10000-offset),offset];
    NSString *rating = self.settings[@"rating"];
    if ([rating isEqual:@"suggestive"] || [rating isEqual:@"erotica"]) [s appendString:@"&contentRating%5B%5D=suggestive"];
    if ([rating isEqual:@"erotica"]) [s appendString:@"&contentRating%5B%5D=erotica"];
    if (search) {
        [s appendString:@"&hasAvailableChapters=true&includes%5B%5D=author"];
        if (self.query.length) [s appendFormat:@"&title=%@",escaped(self.query)];
        else [s appendString:@"&order%5BfollowedCount%5D=desc"];
    } else [s appendString:@"&includes%5B%5D=scanlation_group&order%5Bchapter%5D=desc"];
    for (NSString *lang in self.langs)
        [s appendFormat:@"&%@%%5B%%5D=%@",search?@"availableTranslatedLanguage":@"translatedLanguage",escaped(lang)];
    return s;
}
- (NSDictionary *)parse:(NSData *)data {
    NSDictionary *root = map(json(data));
    if (![root[@"result"] isEqual:@"ok"]) return nil;
    NSMutableArray *rows = [NSMutableArray array];
    if (self.step==MRImages) {
        NSDictionary *d = map(root[@"chapter"]);
        BOOL saver = [self.settings[@"quality"] isEqual:@"saver"] && list(d[@"dataSaver"]).count>0;
        NSArray *files = list(d[saver?@"dataSaver":@"data"]);
        if (!files || !str(d[@"hash"]).length) return nil;
        for (id file in files) {
            if (!str(file).length) return nil;
            NSString *url = [NSString stringWithFormat:@"%@/%@/%@/%@",str(root[@"baseUrl"]),
                saver?@"data-saver":@"data",escaped(d[@"hash"]),escaped(file)];
            MRPage *p = page(rows.count,url,@{});
            if (!p) return nil;
            [rows addObject:p];
        }
        return pages(rows);
    }
    NSArray *items = self.step==MRDetails ? @[map(root[@"data"])] : list(root[@"data"]);
    if (!items) return nil;
    for (id obj in items) {
        NSDictionary *d=map(obj), *a=map(d[@"attributes"]);
        NSString *key=str(d[@"id"]);
        if (!key.length) continue;
        if (self.step==MRChapters) {
            NSString *title=[NSString stringWithFormat:@"%@  %@",str(a[@"chapter"]),str(a[@"title"])];
            NSMutableDictionary *row=[chapter(key,title,str(a[@"translatedLanguage"]),relation(d,@"scanlation_group")) mutableCopy];
            row[@"external"]=@(str(a[@"externalUrl"]).length>0);
            [rows addObject:row];
        } else {
            NSString *name=localized(a[@"title"]);
            if (!name.length) continue;
            NSMutableDictionary *row=[series(key,name,@"",localized(a[@"description"])) mutableCopy];
            row[@"author"]=relation(d,@"author");
            [rows addObject:row];
        }
    }
    if (self.step==MRDetails) return rows.firstObject;
    if (items.count && !rows.count) return nil;
    NSInteger next=[str(root[@"offset"]) integerValue]+(NSInteger)items.count;
    return result(rows,items.count && next<MIN(10000,[str(root[@"total"]) integerValue]));
}
@end

static NSString *xmlString(xmlChar *s);
static NSString *nodeTitle(xmlNodePtr node);
static BOOL digits(NSString *s) {
    return s.length && [s rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location==NSNotFound;
}
@implementation MRBRScansProvider
// Only used when the JSON hostname fails to resolve. Never retry a denial.
- (NSURL *)publicURL {
    NSString *base=@"https://brscans.vercel.app";
    if (self.step==MRSearch && self.page==1)
        return [NSURL URLWithString:[base stringByAppendingString:@"/mangas"]];
    NSString *key=str(self.item[@"id"]);
    if (!digits(key)) return nil;
    if (self.step==MRDetails)
        return [NSURL URLWithString:[NSString stringWithFormat:@"%@/manga/%@",base,key]];
    if (self.step==MRImages && [self.item[@"variant"] isEqual:@"Site"] && digits(str(self.item[@"seriesID"])))
        return [NSURL URLWithString:[NSString stringWithFormat:@"%@/manga/%@/chapter/%@",base,self.item[@"seriesID"],key]];
    return nil;
}
- (NSDictionary *)parsePublic:(NSData *)data {
    if (!data.length || data.length>12000000 || !self.publicURL) return nil;
    htmlDocPtr doc=htmlReadMemory(data.bytes,(int)data.length,NULL,"UTF-8",
        HTML_PARSE_NONET|HTML_PARSE_NOERROR|HTML_PARSE_NOWARNING|HTML_PARSE_RECOVER);
    if (!doc) return nil;
    xmlXPathContextPtr ctx=xmlXPathNewContext(doc);
    const char *query=self.step==MRImages?"//img[@src and @alt]":"//a[contains(@href,'/manga/')]";
    xmlXPathObjectPtr obj=ctx?xmlXPathEvalExpression(BAD_CAST query,ctx):NULL;
    xmlNodeSetPtr nodes=obj?obj->nodesetval:NULL;
    NSMutableArray *rows=[NSMutableArray array];
    NSMutableSet *seen=[NSMutableSet set];
    NSURL *base=self.publicURL;
    for (int i=0;nodes && i<nodes->nodeNr;i++) {
        xmlNodePtr node=nodes->nodeTab[i];
        if (self.step==MRImages) {
            NSString *alt=xmlString(xmlGetProp(node,BAD_CAST "alt"));
            if (![alt hasPrefix:@"Página "] && ![alt hasPrefix:@"Page "]) continue;
            NSString *src=xmlString(xmlGetProp(node,BAD_CAST "src"));
            NSURL *url=src.length?[NSURL URLWithString:src relativeToURL:base]:nil;
            MRPage *image=url?page(rows.count,url.absoluteString,@{}):nil;
            if (!image) { [rows removeAllObjects]; break; }
            [rows addObject:image];
            continue;
        }
        NSString *href=xmlString(xmlGetProp(node,BAD_CAST "href"));
        NSURL *url=[NSURL URLWithString:href relativeToURL:base];
        NSArray *path=url.pathComponents;
        if (![url.host isEqual:base.host] || path.count<3 || ![path[1] isEqual:@"manga"]) continue;
        NSString *key=path.lastObject;
        if (!digits(key) || [seen containsObject:key]) continue;
        NSString *name=nodeTitle(node);
        if (!name.length) continue;
        if (self.step==MRSearch && path.count==3) {
            [seen addObject:key];
            if (self.query.length && [name rangeOfString:self.query options:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch].location==NSNotFound) continue;
            [rows addObject:series(key,name,@"",@"")];
        } else if (self.step==MRDetails && path.count==5 && [path[2] isEqual:self.item[@"id"]] &&
                   [path[3] isEqual:@"chapter"]) {
            [seen addObject:key];
            NSMutableDictionary *release=[chapter(key,name,@"",@"Site") mutableCopy];
            release[@"seriesID"]=path[2];
            [rows addObject:release];
        }
    }
    if (obj) xmlXPathFreeObject(obj);
    if (ctx) xmlXPathFreeContext(ctx);
    xmlFreeDoc(doc);
    if (self.step==MRImages) return rows.count?pages(rows):nil;
    if (!seen.count) return nil;
    if (self.step==MRSearch) return result(rows,NO);
    NSMutableDictionary *detail=[self.item mutableCopy];
    detail[@"rows"]=rows;
    return detail;
}

- (NSString *)path {
    if (self.step==MRSearch) return self.query.length ?
        [@"/manhwas/search/?query=" stringByAppendingString:escaped(self.query)] :
        [NSString stringWithFormat:@"/manhwas/?page=%ld",(long)self.page];
    return [NSString stringWithFormat:@"/%@/%@/",self.step==MRImages?@"chapters":@"manhwas",escaped(self.item[@"id"])];
}
- (NSDictionary *)parse:(NSData *)data {
    id root=json(data);
    NSDictionary *d=map(root);
    NSMutableArray *rows=[NSMutableArray array];
    if (self.step==MRSearch) {
        NSArray *items=list(root) ?: list(d[@"results"]);
        if (!items) return nil;
        for (id obj in items) {
            NSDictionary *item=map(obj);
            if (str(item[@"id"]).length && str(item[@"title"]).length)
                [rows addObject:series(str(item[@"id"]),str(item[@"title"]),@"",str(item[@"description"]))];
        }
        if (items.count && !rows.count) return nil;
        return result(rows,!self.query.length && str(d[@"next"]).length>0);
    }
    if (self.step==MRImages) {
        NSArray *items=list(d[@"pages"]);
        if (!items) return nil;
        for (id obj in items) {
            NSString *url=str(map(map(obj)[@"images"])[self.item[@"variant"]]);
            if (!url.length) return pages(@[]);
            MRPage *p=page(rows.count,url,@{});
            if (!p) return nil;
            [rows addObject:p];
        }
        return pages(rows);
    }
    if (!str(d[@"id"]).length || !list(d[@"chapters"])) return nil;
    for (id obj in list(d[@"chapters"])) {
        NSDictionary *c=map(obj);
        if (!str(c[@"id"]).length) continue;
        for (NSString *v in @[@"translated",@"original",@"raw"]) {
            [rows addObject:chapter(str(c[@"id"]),str(c[@"title"]),[v isEqual:@"translated"]?@"pt-br":@"",v)];
        }
    }
    NSMutableDictionary *detail=[series(str(d[@"id"]),str(d[@"title"]),@"",str(d[@"description"])) mutableCopy];
    detail[@"rows"]=rows;
    return detail;
}
@end

static NSString *xmlString(xmlChar *s) {
    if (!s) return @"";
    NSString *value=[NSString stringWithUTF8String:(const char *)s];
    xmlFree(s);
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}
static NSString *nodeTitle(xmlNodePtr node) {
    NSString *s=xmlString(xmlNodeGetContent(node));
    NSArray *lines=[s componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    for (NSString *line in lines.reverseObjectEnumerator) {
        NSString *v=[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (v.length) return v;
    }
    return @"";
}
@implementation MRWeebCentralProvider
- (NSString *)path {
    if (self.step==MRSearch)
        return [NSString stringWithFormat:@"/search/data?text=%@&limit=24&offset=%ld&display_mode=Full%%20Display",
            escaped(self.query),(long)(self.page-1)*24];
    if (self.step==MRImages) return [NSString stringWithFormat:@"/chapters/%@/images?is_prev=False&reading_style=long_strip",escaped(self.item[@"id"])];
    if (self.step==MRDetails) return [NSString stringWithFormat:@"/series/%@/%@",escaped(self.item[@"id"]),escaped(self.item[@"slug"])];
    return [NSString stringWithFormat:@"/series/%@/full-chapter-list",escaped(self.item[@"id"])];
}
- (NSDictionary *)parse:(NSData *)data {
    if (!data.length || data.length>12000000) return nil;
    htmlDocPtr doc=htmlReadMemory(data.bytes,(int)data.length,NULL,"UTF-8",
        HTML_PARSE_NONET|HTML_PARSE_NOERROR|HTML_PARSE_NOWARNING|HTML_PARSE_RECOVER);
    if (!doc) return nil;
    xmlXPathContextPtr ctx=xmlXPathNewContext(doc);
    const char *queries[]={"//article/section/a[contains(@href,'/series/')]","//h1",
        "//a[contains(@href,'/chapters/')]","//section[contains(@x-data,'scroll')]/img[@src]"};
    xmlXPathObjectPtr obj=ctx?xmlXPathEvalExpression(BAD_CAST queries[self.step],ctx):NULL;
    xmlNodeSetPtr nodes=obj?obj->nodesetval:NULL;
    NSMutableArray *rows=[NSMutableArray array];
    for (int i=0;nodes && i<nodes->nodeNr;i++) {
        xmlNodePtr node=nodes->nodeTab[i];
        if (self.step==MRImages) {
            NSString *url=xmlString(xmlGetProp(node,BAD_CAST "src"));
            MRPage *p=url.length?page(rows.count,url,@{}):nil;
            if (!p) { [rows removeAllObjects]; break; }
            [rows addObject:p];
        } else if (self.step==MRDetails) {
            NSString *name=nodeTitle(node);
            if (name.length) [rows addObject:series(self.item[@"id"],name,self.item[@"slug"],@"")];
        } else {
            NSURL *link=[NSURL URLWithString:xmlString(xmlGetProp(node,BAD_CAST "href")) relativeToURL:self.url];
            NSArray *parts=link.pathComponents;
            if (![link.host isEqual:@"weebcentral.com"] || parts.count<3) continue;
            if (self.step==MRSearch && parts.count>=4 && [parts[1] isEqual:@"series"]) {
                xmlNodePtr label=xmlLastElementChild(node);
                NSString *name=nodeTitle(label ?: node);
                if (!name.length) name=[parts[3] stringByReplacingOccurrencesOfString:@"-" withString:@" "];
                [rows addObject:series(parts[2],name,parts[3],@"")];
            } else if (self.step==MRChapters && [parts[1] isEqual:@"chapters"]) {
                [rows addObject:chapter(parts[2],nodeTitle(node),@"en",@"")];
            }
        }
    }
    if (obj) xmlXPathFreeObject(obj);
    if (ctx) xmlXPathFreeContext(ctx);
    xmlFreeDoc(doc);
    if (self.step==MRDetails) return rows.firstObject;
    if (self.step==MRImages) return rows.count ? pages(rows) : nil;
    if (!rows.count && self.step==MRChapters) return nil;
    return result(rows,self.step==MRSearch && rows.count>=24);
}
@end
