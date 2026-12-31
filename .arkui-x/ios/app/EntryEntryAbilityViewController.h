#ifndef EntryEntryAbilityViewController_h
#define EntryEntryAbilityViewController_h
#import <UIKit/UIKit.h>
#import <libarkui_ios/StageViewController.h>
#import "HarvestPlatformPlugin.h"

@interface EntryEntryAbilityViewController : StageViewController
@property(nonatomic,strong) HarvestPlatformPlugin *securePlugin;
@property(nonatomic,strong) HarvestPlatformPlugin *platformPlugin;
@property(nonatomic, assign) BOOL harvestDarkSystemBars;
@property(nonatomic, copy) void (^harvestAppReady)(void);
@property(nonatomic, copy) void (^harvestViewDidAppear)(void);
- (BOOL)harvestContentHasRendered;
+ (void)harvestNotifyAppReady;
@end
#endif
