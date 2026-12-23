#import <UIKit/UIKit.h>

#import "MRStore.h"

@interface MRAppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) MRStore *store;
@property(nonatomic, strong) UIWindow *window;
@end

@implementation MRAppDelegate
- (BOOL)application:(UIApplication *)application
        didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    NSError *error = nil;
    self.store = [[MRStore alloc] initWithFolder:@"/var/mobile/Documents/MangaPadTest" error:&error];
    if (!self.store) NSLog(@"Unable to open test state: %@", error);
    UIViewController *root = [[UIViewController alloc] init];
    root.view.backgroundColor = [UIColor whiteColor];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
    return YES;
}
- (void)applicationDidEnterBackground:(UIApplication *)application {
    NSError *error = nil;
    if (self.store && ![self.store flush:&error]) NSLog(@"Unable to save state: %@",error);
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([MRAppDelegate class]));
    }
}

