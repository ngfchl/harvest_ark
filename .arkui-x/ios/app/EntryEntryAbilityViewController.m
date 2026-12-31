#import "EntryEntryAbilityViewController.h"

@implementation EntryEntryAbilityViewController
- (instancetype)initWithInstanceName:(NSString *)instanceName {
    self = [super initWithInstanceName:instanceName];
    return self;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return self.harvestDarkSystemBars ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.extendedLayoutIncludesOpaqueBars = YES;
    self.securePlugin = [[HarvestPlatformPlugin alloc] initBridgePlugin:@"harvest_secure" bridgeManager:[self getBridgeManager]];
    self.platformPlugin = [[HarvestPlatformPlugin alloc] initBridgePlugin:@"harvest_platform" bridgeManager:[self getBridgeManager]];
    [HarvestPlatformPlugin registerPlatformPlugin:self.platformPlugin];
}
@end
