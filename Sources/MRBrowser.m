#import "MRBrowser.h"
#import "MRHTTP.h"

typedef NS_ENUM(NSInteger, Screen) { Library, Sources, Files, Updates, Settings, Preferences, Search, Details };
static NSArray *wave(void) { return @[@"mangadex",@"comick",@"brscans",@"weebcentral"]; }
static NSString *nameOf(NSString *key) {
    MRSource *source=[MRSourceRegistry sources][key];
    return source.name;
}
static NSDictionary *row(NSString *title, NSString *note, NSString *action) {
    return @{@"title":title ?: @"",@"note":note ?: @"",@"action":action ?: @""};
}
@interface MRBrowser : UITableViewController <UISearchBarDelegate>
@property Screen screen;
@property(strong) MRStore *store;
@property(copy) NSString *source, *query, *language;
@property(copy) NSDictionary *item;
@property(copy) NSArray *rows;
@property(strong) NSMutableArray *results;
@property NSInteger generation, pageNumber;
@property BOOL busy, more;
@property(copy) NSString *problem;
@property(strong) UISearchBar *bar;
@property(strong) NSDictionary *selectedChapter;
@property(copy) NSDictionary *lastSettings;
@end

@implementation MRBrowser
- (NSString *)en:(NSString *)en pt:(NSString *)pt {
    return [self.language isEqual:@"pt-br"]?pt:en;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=64;
    self.tableView.cellLayoutMarginsFollowReadableWidth=YES;
    self.results=[NSMutableArray array];
    if (self.screen==Search) {
        self.bar=[[UISearchBar alloc] initWithFrame:CGRectMake(0,0,320,54)];
        self.bar.placeholder=[self en:@"Search by title" pt:@"Buscar por título"];
        self.bar.delegate=self;
        self.tableView.tableHeaderView=self.bar;
        self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:MRText(@"settings",self.language)
            style:UIBarButtonItemStylePlain target:self action:@selector(preferences)];
    }
    if (self.screen==Search || self.screen==Details) [self reloadCatalog];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if ((self.screen==Search || self.screen==Details) && self.lastSettings &&
        ![self.lastSettings isEqual:[self.store sourceSettings:self.source]]) {
        [self reloadCatalog];
        return;
    }
    [self refresh];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isMovingFromParentViewController) self.generation++;
}
- (void)push:(Screen)screen source:(NSString *)key item:(NSDictionary *)item {
    MRBrowser *vc=[[MRBrowser alloc] initWithStyle:UITableViewStyleGrouped];
    vc.store=self.store;
    vc.language=self.language;
    vc.screen=screen;
    vc.source=key;
    vc.item=item;
    vc.title=screen==Details?item[@"title"]:nameOf(key);
    [self.navigationController pushViewController:vc animated:YES];
}
- (void)preferences { [self push:Preferences source:self.source item:nil]; }
- (void)alert:(NSString *)message {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:self.title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (BOOL)saved {
    return [self.store hasFavorite:self.item source:self.source];
}
- (void)refresh {
    NSDictionary *state=self.store.snapshot;
    NSMutableArray *rows=[NSMutableArray array];
    NSString *on=[self en:@"Enabled" pt:@"Ativa"], *off=[self en:@"Disabled" pt:@"Desativada"];
    if (self.screen==Library) {
        for (NSDictionary *entry in state[@"library"])
            [rows addObject:row(entry[@"title"],nameOf(entry[@"source"]),@"favorite")];
        if (!rows.count) [rows addObject:row([self en:@"Start your library" pt:@"Comece sua biblioteca"],
            [self en:@"Find a series in Online Sources and tap Save." pt:@"Encontre uma série em Fontes online e toque em Salvar."],@"browse")];
    } else if (self.screen==Files) {
        NSArray *names=[NSFileManager.defaultManager contentsOfDirectoryAtPath:@"/var/mobile/Documents/MangaPadTest/Manga" error:NULL];
        for (NSString *name in [names sortedArrayUsingSelector:@selector(localizedStandardCompare:)])
            if (![name hasPrefix:@"."]) [rows addObject:row(name,[self en:@"Local item" pt:@"Item local"],nil)];
        if (!rows.count) [rows addObject:row([self en:@"No local files" pt:@"Nenhum arquivo local"],@"Documents/MangaPadTest/Manga",nil)];
    } else if (self.screen==Updates) {
        [rows addObject:row([self en:@"No updates yet" pt:@"Nenhuma atualização"],
            [self en:@"Automatic checks arrive in Stage 6." pt:@"Verificação automática na etapa 6."],nil)];
    } else if (self.screen==Settings || self.screen==Sources) {
        if (self.screen==Settings) {
            NSDictionary *s=state[@"settings"];
            [rows addObject:row([self en:@"Interface language" pt:@"Idioma"],[self en:@"English" pt:@"Português (Brasil)"],@"language")];
            [rows addObject:row([self en:@"Reading direction" pt:@"Direção da leitura"],s[@"mode"],@"mode")];
            [rows addObject:row([self en:@"Two pages in landscape" pt:@"Duas páginas na horizontal"],[s[@"twoUp"] boolValue]?on:off,@"two")];
        }
        for (NSString *key in wave()) {
            BOOL enabled=[[self.store sourceSettings:key][@"enabled"] boolValue];
            NSString *note=[NSString stringWithFormat:@"%@  ·  %@",enabled?on:off,
                @{@"brscans":@"Português / Original / Raw",@"weebcentral":@"English · Online",
                  @"mangadex":@"MangaDex API",@"comick":@"Catalog API"}[key]];
            [rows addObject:row(nameOf(key),note,key)];
        }
    } else if (self.screen==Preferences) {
        NSDictionary *s=[self.store sourceSettings:self.source];
        BOOL enabled=[s[@"enabled"] boolValue];
        [rows addObject:row([self en:@"Use this source" pt:@"Usar esta fonte"],enabled?on:off,@"enabled")];
        if ([@[@"comick",@"mangadex"] containsObject:self.source]) {
            NSString *langs=[s[@"languages"] componentsJoinedByString:@", "];
            [rows addObject:row([self en:@"Chapter languages" pt:@"Idiomas dos capítulos"],langs.length?langs:@"pt-br, en",@"languages")];
        }
        if ([self.source isEqual:@"mangadex"]) {
            [rows addObject:row([self en:@"Image quality" pt:@"Qualidade"],s[@"quality"],@"quality")];
            [rows addObject:row([self en:@"Content rating" pt:@"Classificação"],s[@"rating"],@"rating")];
        }
        if (enabled && self.navigationController.viewControllers.count==2) [rows addObject:row([self en:@"Browse" pt:@"Explorar"],nameOf(self.source),@"open")];
    } else {
        if (self.screen==Details) {
            [rows addObject:row(self.item[@"title"],self.item[@"author"] ?: nameOf(self.source),nil)];
            if ([self.item[@"desc"] length]) [rows addObject:row([self en:@"About" pt:@"Sinopse"],self.item[@"desc"],nil)];
            if ([self.item[@"id"] length] && [self.item[@"title"] length]) {
                NSString *save=self.saved?[self en:@"Remove from library" pt:@"Remover da biblioteca"]:[self en:@"Save" pt:@"Salvar"];
                [rows addObject:row(save,nameOf(self.source),@"save")];
            }
        }
        for (NSDictionary *d in self.results) {
            NSString *note=self.screen==Search?d[@"author"]:[NSString stringWithFormat:@"%@  %@",d[@"lang"],d[@"variant"]];
            [rows addObject:row(d[@"title"],note,@"result")];
        }
        if (self.busy) [rows addObject:row([self en:@"Loading…" pt:@"Carregando…"],nil,nil)];
        else if (self.problem) [rows addObject:row([self en:@"Tap to retry" pt:@"Toque para tentar novamente"],self.problem,@"retry")];
        else if (self.more) [rows addObject:row([self en:@"Load more" pt:@"Carregar mais"],nil,@"more")];
        else if (!self.results.count) [rows addObject:row([self en:@"No results" pt:@"Sem resultados"],
            [self en:@"Try a different title or language." pt:@"Tente outro título ou idioma."],nil)];
    }
    self.rows=rows;
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return (NSInteger)self.rows.count; }
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[table dequeueReusableCellWithIdentifier:@"row"];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"row"];
    NSDictionary *d=self.rows[path.row];
    cell.textLabel.text=d[@"title"];
    cell.textLabel.numberOfLines=2;
    cell.detailTextLabel.text=d[@"note"];
    cell.detailTextLabel.numberOfLines=0;
    cell.detailTextLabel.textColor=UIColor.grayColor;
    BOOL active=[d[@"action"] length]>0;
    cell.accessoryType=active?UITableViewCellAccessoryDisclosureIndicator:UITableViewCellAccessoryNone;
    cell.selectionStyle=active?UITableViewCellSelectionStyleDefault:UITableViewCellSelectionStyleNone;
    return cell;
}
- (void)load:(MRStep)step {
    self.busy=YES;
    self.problem=nil;
    [self refresh];
    NSInteger token=++self.generation;
    MRCatalog *request=[MRCatalog catalog:self.source];
    request.step=step;
    request.settings=[self.store sourceSettings:self.source];
    self.lastSettings=request.settings;
    request.query=self.query;
    request.page=self.pageNumber;
    request.item=step==MRImages?self.selectedChapter:self.item;
    __weak MRBrowser *weakSelf=self;
    [MRHTTP load:request store:self.store completion:^(NSDictionary *response,NSString *error) {
        MRBrowser *vc=weakSelf;
        if (!vc || token!=vc.generation) return;
        vc.busy=NO;
        if (step==MRImages) {
            [vc refresh];
            NSArray *pages=response[@"pages"];
            NSString *message=error ?: (pages.count ?
                [NSString stringWithFormat:[vc en:@"%lu pages indexed. Reader arrives in Stage 4." pt:@"%lu páginas. Leitor na etapa 4."],(unsigned long)pages.count] :
                [vc en:@"No images available for this release." pt:@"Sem imagens nesta versão."]);
            if (vc.navigationController.topViewController==vc) [vc alert:message];
            return;
        }
        if (error) {
            NSString *stage=step==MRDetails?[vc en:@"Series details" pt:@"Detalhes da série"]:
                step==MRChapters?[vc en:@"Chapter list" pt:@"Lista de capítulos"]:
                [vc en:@"Search" pt:@"Busca"];
            vc.problem=[NSString stringWithFormat:@"%@ · %@ — %@",nameOf(vc.source),stage,error];
        }
        else {
            if (step==MRDetails) {
                NSMutableDictionary *detail=[response mutableCopy];
                if (![detail[@"title"] length]) detail[@"title"]=vc.item[@"title"];
                vc.item=detail;
                vc.title=detail[@"title"];
                if (!response[@"rows"]) { [vc load:MRChapters]; return; }
            }
            [vc.results addObjectsFromArray:response[@"rows"] ?: @[]];
            vc.more=[response[@"more"] boolValue];
        }
        [vc refresh];
    }];
}
- (void)reloadCatalog {
    self.pageNumber=1;
    self.more=NO;
    [self.results removeAllObjects];
    [self load:self.screen==Details?MRDetails:MRSearch];
}
- (void)searchBarSearchButtonClicked:(UISearchBar *)bar {
    [bar resignFirstResponder];
    self.query=[bar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [self reloadCatalog];
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    NSString *action=self.rows[path.row][@"action"];
    if (self.busy && ![action isEqual:@"save"]) return;
    NSDictionary *state=self.store.snapshot;
    if (!action.length) return;
    if ([action isEqual:@"browse"]) { self.tabBarController.selectedIndex=1; return; }
    if ([action isEqual:@"favorite"]) {
        NSDictionary *item=state[@"library"][path.row];
        NSString *key=item[@"source"];
        if ([self.store canUse:@"details" source:key]) [self push:Details source:key item:item];
        else [self push:Preferences source:key item:nil];
        return;
    }
    if ([wave() containsObject:action]) {
        BOOL browse=self.screen==Sources && [self.store canUse:@"search" source:action];
        [self push:browse?Search:Preferences source:action item:nil];
        return;
    }
    if ([action isEqual:@"open"]) { [self push:Search source:self.source item:nil]; return; }
    if ([action isEqual:@"retry"]) { [self reloadCatalog]; return; }
    if ([action isEqual:@"more"]) { self.pageNumber++; [self load:self.screen==Search?MRSearch:MRChapters]; return; }
    if ([action isEqual:@"result"]) {
        NSUInteger start=[self.rows indexOfObjectPassingTest:^BOOL(NSDictionary *r,NSUInteger i,BOOL *stop){
            return [r[@"action"] isEqual:@"result"];
        }];
        NSDictionary *d=self.results[(NSUInteger)path.row-start];
        if (self.screen==Search) [self push:Details source:self.source item:d];
        else if ([d[@"external"] boolValue]) [self alert:[self en:@"External release. No hosted pages." pt:@"Capítulo externo."]];
        else { self.selectedChapter=d; [self load:MRImages]; }
        return;
    }
    if ([action isEqual:@"save"]) {
        BOOL saved=self.saved;
        if (![self.store favorite:self.item source:self.source remove:saved]) {
            [self alert:[self en:@"Unable to change library." pt:@"Falha ao alterar a biblioteca."]];
            return;
        }
    } else if (self.screen==Preferences) {
        NSDictionary *s=[self.store sourceSettings:self.source];
        id value=nil;
        if ([action isEqual:@"enabled"]) value=@(![s[action] boolValue]);
        if ([action isEqual:@"quality"]) value=[s[action] isEqual:@"saver"]?@"original":@"saver";
        if ([action isEqual:@"rating"]) value=[s[action] isEqual:@"safe"]?@"suggestive":@"safe";
        if ([action isEqual:@"languages"]) {
            NSArray *old=s[action];
            value=old.count!=1?@[@"en"]:([old.firstObject isEqual:@"en"]?@[@"pt-br"]:@[@"pt-br",@"en"]);
        }
        if (value) [self.store configure:self.source changes:@{action:value}];
    } else if ([action isEqual:@"language"]) {
        [self.store setLanguage:[self en:@"pt-br" pt:@"en"]];
        [self.store flush:NULL];
        UIWindow *w=self.view.window;
        w.rootViewController=MRRoot(self.store);
        return;
    } else {
        NSDictionary *s=state[@"settings"];
        NSString *mode=s[@"mode"];
        BOOL two=[s[@"twoUp"] boolValue];
        if ([action isEqual:@"mode"]) mode=@{@"rtl":@"ltr",@"ltr":@"vertical",@"vertical":@"rtl"}[mode];
        if ([action isEqual:@"two"]) two=!two;
        [self.store setDefaultMode:mode twoUp:two];
    }
    if (![self.store flush:NULL]) [self alert:[self en:@"Unable to save changes." pt:@"Falha ao salvar."]];
    [self refresh];
}
@end

UIViewController *MRRoot(MRStore *store) {
    if (!store) {
        UIViewController *error=[UIViewController new];
        UILabel *label=[UILabel new];
        label.backgroundColor=UIColor.whiteColor;
        label.textAlignment=NSTextAlignmentCenter;
        label.text=@"Unable to open state.json. Your files have been preserved.";
        error.view=label;
        return error;
    }
    MRRegisterSources();
    UITabBarController *tabs=[UITabBarController new];
    tabs.view.tintColor=[UIColor colorWithRed:0.03 green:0.40 blue:0.39 alpha:1];
    NSMutableArray *controllers=[NSMutableArray array];
    NSString *language=store.snapshot[@"settings"][@"uiLang"];
    for (NSString *key in @[@"library",@"sources",@"files",@"updates",@"settings"]) {
        MRBrowser *vc=[[MRBrowser alloc] initWithStyle:UITableViewStyleGrouped];
        vc.screen=(Screen)controllers.count;
        vc.language=language;
        vc.store=store;
        vc.title=MRText(key,language);
        UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:vc];
        nav.tabBarItem=[[UITabBarItem alloc] initWithTitle:vc.title image:[UIImage imageNamed:key] tag:vc.screen];
        [controllers addObject:nav];
    }
    tabs.viewControllers=controllers;
    return tabs;
}
