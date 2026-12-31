#import "SceneDelegate.h"
#import "EntryEntryAbilityViewController.h"
#import "HarvestPlatformPlugin.h"
#import <libarkui_ios/StageApplication.h>

#define BUNDLE_DIRECTORY @"arkui-x"
#define BUNDLE_NAME @"com.harvest.ark"

@interface HarvestLaunchProgressView : UIProgressView
@property(nonatomic, strong) CADisplayLink *displayLink;
@property(nonatomic, assign) CFTimeInterval startedAt;
@property(nonatomic, assign) BOOL contentReady;
@property(nonatomic, assign) CFTimeInterval contentReadyAt;
@property(nonatomic, assign) float contentReadyProgress;
@property(nonatomic, assign) float displayedProgress;
@end

@implementation HarvestLaunchProgressView

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) {
        [self.displayLink invalidate];
        self.displayLink = nil;
        return;
    }
    if (self.startedAt == 0) self.startedAt = CACurrentMediaTime();
    if (!self.displayLink) {
        self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(updateProgress:)];
        [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
}

- (void)contentDidBecomeReady {
    if (self.contentReady) return;
    self.contentReady = YES;
    self.contentReadyAt = CACurrentMediaTime();
    self.contentReadyProgress = self.progress;
    if (!self.displayLink && self.window) {
        self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(updateProgress:)];
        [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
}

- (void)updateProgress:(CADisplayLink *)displayLink {
    CFTimeInterval now = CACurrentMediaTime();
    if (self.startedAt == 0) self.startedAt = now;
    CFTimeInterval elapsed = now - self.startedAt;
    float nextProgress;
    if (self.contentReady) {
        float fraction = MAX(0.0, MIN(1.0, (now - self.contentReadyAt) / 0.22));
        nextProgress = self.contentReadyProgress + (1.0 - self.contentReadyProgress) * fraction;
    } else if (elapsed < 3.0) {
        nextProgress = 0.08 + 0.84 * elapsed / 3.0;
    } else {
        nextProgress = MIN(0.98, 0.92 + (elapsed - 3.0) * 0.02);
    }
    nextProgress = MAX(0, MIN(1, nextProgress));
    if (nextProgress < self.displayedProgress) {
        nextProgress = self.displayedProgress;
    }
    self.displayedProgress = nextProgress;
    self.progress = self.displayedProgress;
    if (self.contentReady && self.progress >= 1.0) {
        [self.displayLink invalidate];
        self.displayLink = nil;
    }
}

- (void)dealloc {
    [self.displayLink invalidate];
}

@end

@implementation HarvestSceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    UIWindowScene *windowScene = (UIWindowScene *)scene;
    self.window = [[UIWindow alloc] initWithWindowScene:windowScene];
    UIColor *launchColor = [UIColor colorWithRed:13.0/255.0 green:27.0/255.0 blue:46.0/255.0 alpha:1.0];
    self.window.backgroundColor = launchColor;
    [HarvestPlatformPlugin setLaunchVisible:YES];

    [HarvestPlatformPlugin startKeyboardObserver];
    UIViewController *splash = [[UIViewController alloc] init];
    splash.view.backgroundColor = launchColor;
    splash.view.frame = self.window.bounds;
    splash.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    UIImageView *logoView = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"HarvestLogo"]];
    logoView.contentMode = UIViewContentModeScaleAspectFit;
    logoView.translatesAutoresizingMaskIntoConstraints = NO;

    HarvestLaunchProgressView *progress = [[HarvestLaunchProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    progress.translatesAutoresizingMaskIntoConstraints = NO;
    progress.progress = 0.08;
    progress.displayedProgress = 0.08;
    progress.progressTintColor = [UIColor colorWithRed:56.0/255.0 green:189.0/255.0 blue:248.0/255.0 alpha:1.0];
    progress.trackTintColor = [UIColor colorWithRed:38.0/255.0 green:63.0/255.0 blue:86.0/255.0 alpha:1.0];
    progress.layer.cornerRadius = 3.0;
    progress.clipsToBounds = YES;
    [splash.view addSubview:logoView];
    [splash.view addSubview:progress];
    [NSLayoutConstraint activateConstraints:@[
        [logoView.centerXAnchor constraintEqualToAnchor:splash.view.centerXAnchor],
        [logoView.centerYAnchor constraintEqualToAnchor:splash.view.centerYAnchor constant:-37.0],
        [logoView.widthAnchor constraintEqualToConstant:160.0],
        [logoView.heightAnchor constraintEqualToConstant:160.0],
        [progress.centerXAnchor constraintEqualToAnchor:splash.view.centerXAnchor],
        [progress.topAnchor constraintEqualToAnchor:logoView.bottomAnchor constant:28.0],
        [progress.widthAnchor constraintEqualToConstant:160.0],
        [progress.heightAnchor constraintEqualToConstant:6.0]
    ]];

    self.window.rootViewController = splash;
    [self.window makeKeyAndVisible];
    NSTimeInterval launchStarted = CACurrentMediaTime();
    [StageApplication configModuleWithBundleDirectory:BUNDLE_DIRECTORY];
    [StageApplication launchApplication];
    NSString *instanceName = [NSString stringWithFormat:@"%@:%@:%@", BUNDLE_NAME, @"entry", @"EntryAbility"];
    EntryEntryAbilityViewController *mainView = [[EntryEntryAbilityViewController alloc] initWithInstanceName:instanceName];
    mainView.view.backgroundColor = launchColor;

    __weak UIView *weakSplashView = splash.view;
    __weak HarvestLaunchProgressView *weakProgress = progress;
    __weak EntryEntryAbilityViewController *weakMainView = mainView;
    __block BOOL finishRequested = NO;
    __block BOOL readinessReported = NO;
    void (^hideSplash)(void) = ^{
        UIView *splashView = weakSplashView;
        [UIView animateWithDuration:0.18 animations:^{
            splashView.alpha = 0;
        } completion:^(BOOL finished) {
            [splashView removeFromSuperview];
            [HarvestPlatformPlugin setLaunchVisible:NO];
        }];
    };
    void (^__block tryFinish)(void);
    tryFinish = ^{
        NSTimeInterval remaining = 3.0 - (CACurrentMediaTime() - launchStarted);
        if (remaining > 0) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(remaining * NSEC_PER_SEC)), dispatch_get_main_queue(), tryFinish);
        } else {
            hideSplash();
        }
    };
    void (^reportReady)(void) = ^{
        [weakProgress contentDidBecomeReady];
        if (finishRequested) return;
        readinessReported = YES;
        finishRequested = YES;
        tryFinish();
    };
    mainView.harvestAppReady = ^{
        reportReady();
    };
    __block void (^pollForRenderedContent)(void);
    pollForRenderedContent = ^{
        if (readinessReported || finishRequested) return;
        if ([weakMainView harvestContentHasRendered]) {
            reportReady();
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), pollForRenderedContent);
    };
    mainView.harvestViewDidAppear = ^{
        pollForRenderedContent();
    };

    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:mainView];
    navigation.navigationBarHidden = YES;
    navigation.view.backgroundColor = launchColor;
    self.window.rootViewController = navigation;
    splash.view.frame = self.window.bounds;
    [self.window addSubview:splash.view];
    [self.window bringSubviewToFront:splash.view];
    [self.window makeKeyAndVisible];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (finishRequested) return;
        readinessReported = YES;
        finishRequested = YES;
        [weakProgress contentDidBecomeReady];
        tryFinish();
    });
}

- (void)sceneDidBecomeActive:(UIScene *)scene {
    [StageApplication callCurrentAbilityOnForeground];
}

- (void)sceneDidEnterBackground:(UIScene *)scene {
    [StageApplication callCurrentAbilityOnBackground];
}

@end
