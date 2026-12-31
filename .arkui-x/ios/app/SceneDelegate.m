#import "SceneDelegate.h"
#import "EntryEntryAbilityViewController.h"
#import "HarvestPlatformPlugin.h"
#import <libarkui_ios/StageApplication.h>

#define BUNDLE_DIRECTORY @"arkui-x"
#define BUNDLE_NAME @"com.harvest.ark"

@implementation HarvestSceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    UIWindowScene *windowScene = (UIWindowScene *)scene;
    self.window = [[UIWindow alloc] initWithWindowScene:windowScene];
    self.window.backgroundColor = [UIColor whiteColor];
    [[UIApplication sharedApplication] setStatusBarStyle:UIStatusBarStyleDarkContent animated:NO];

    [HarvestPlatformPlugin startKeyboardObserver];
    [StageApplication configModuleWithBundleDirectory:BUNDLE_DIRECTORY];
    [StageApplication launchApplication];
    NSString *instanceName = [NSString stringWithFormat:@"%@:%@:%@", BUNDLE_NAME, @"entry", @"EntryAbility"];
    EntryEntryAbilityViewController *mainView = [[EntryEntryAbilityViewController alloc] initWithInstanceName:instanceName];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:mainView];
    navigation.navigationBarHidden = YES;
    navigation.view.backgroundColor = UIColor.whiteColor;
    self.window.rootViewController = navigation;
    [self.window makeKeyAndVisible];
}

- (void)sceneDidBecomeActive:(UIScene *)scene {
    [StageApplication callCurrentAbilityOnForeground];
}

- (void)sceneDidEnterBackground:(UIScene *)scene {
    [StageApplication callCurrentAbilityOnBackground];
}

@end
