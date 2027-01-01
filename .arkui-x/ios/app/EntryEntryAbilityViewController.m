#import "EntryEntryAbilityViewController.h"

static __weak EntryEntryAbilityViewController *harvestCurrentEntryController = nil;

@interface EntryEntryAbilityViewController () <UIGestureRecognizerDelegate>
@end

@implementation EntryEntryAbilityViewController
- (instancetype)initWithInstanceName:(NSString *)instanceName {
    self = [super initWithInstanceName:instanceName];
    harvestCurrentEntryController = self;
    return self;
}

+ (void)harvestNotifyAppReady {
    EntryEntryAbilityViewController *controller = harvestCurrentEntryController;
    if (controller.harvestAppReady) controller.harvestAppReady();
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return self.harvestDarkSystemBars ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.harvestViewDidAppear) self.harvestViewDidAppear();
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (self.traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle) {
        [self.platformPlugin sendMessage:@{ @"event": @"systemThemeChange" }];
    }
}

- (BOOL)harvestContentHasRendered {
    UIView *view = [self getWindowView];
    if (!view) view = self.view;
    CGRect bounds = view.bounds;
    if (CGRectIsEmpty(bounds) || !view.window) return NO;

    UIGraphicsBeginImageContextWithOptions(bounds.size, YES, 0.25);
    BOOL drawn = [view drawViewHierarchyInRect:bounds afterScreenUpdates:NO];
    UIImage *snapshot = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (!drawn || !snapshot) return NO;

    const size_t width = 64;
    const size_t height = 128;
    unsigned char pixels[64 * 128 * 4];
    memset(pixels, 0, sizeof(pixels));
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, width, height, 8, width * 4, colorSpace,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), snapshot.CGImage);
    CGContextRelease(context);
    CGColorSpaceRelease(colorSpace);

    NSUInteger different = 0;
    BOOL colorBuckets[512] = { NO };
    for (size_t i = 0; i < width * height; i++) {
        NSInteger r = pixels[i * 4];
        NSInteger g = pixels[i * 4 + 1];
        NSInteger b = pixels[i * 4 + 2];
        colorBuckets[((r / 32) << 6) | ((g / 32) << 3) | (b / 32)] = YES;
        if (labs(r - 13) + labs(g - 27) + labs(b - 46) > 45) different++;
    }
    NSUInteger distinctColors = 0;
    for (NSUInteger i = 0; i < 512; i++) {
        if (colorBuckets[i]) distinctColors++;
    }
    double ratio = (double)different / (width * height);
    if (ratio > 0.015 && distinctColors >= 6) {
        return YES;
    }
    return NO;
}

// ArkUI-X 主界面只有一个原生控制器，页面返回必须交由 ArkUI 的路由栈处理。
- (void)handleBackEdgeSwipe:(UIScreenEdgePanGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded) return;
    CGPoint offset = [gesture translationInView:self.view];
    CGPoint velocity = [gesture velocityInView:self.view];
    if (offset.x >= 52.0 || (offset.x >= 20.0 && velocity.x > 450.0)) {
        [self processBackPress];
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if ([gestureRecognizer isKindOfClass:[UIScreenEdgePanGestureRecognizer class]]) {
        CGPoint velocity = [(UIScreenEdgePanGestureRecognizer *)gestureRecognizer velocityInView:self.view];
        return velocity.x > 0 && velocity.x > fabs(velocity.y);
    }
    return YES;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.view.backgroundColor = [UIColor colorWithRed:13.0/255.0 green:27.0/255.0 blue:46.0/255.0 alpha:1.0];
    self.extendedLayoutIncludesOpaqueBars = YES;
    self.securePlugin = [[HarvestPlatformPlugin alloc] initBridgePlugin:@"harvest_secure" bridgeManager:[self getBridgeManager]];
    self.platformPlugin = [[HarvestPlatformPlugin alloc] initBridgePlugin:@"harvest_platform" bridgeManager:[self getBridgeManager]];
    [HarvestPlatformPlugin registerPlatformPlugin:self.platformPlugin];

    UIScreenEdgePanGestureRecognizer *backSwipe =
        [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(handleBackEdgeSwipe:)];
    backSwipe.edges = UIRectEdgeLeft;
    backSwipe.delegate = self;
    backSwipe.cancelsTouchesInView = YES;
    [self.view addGestureRecognizer:backSwipe];
}
@end
