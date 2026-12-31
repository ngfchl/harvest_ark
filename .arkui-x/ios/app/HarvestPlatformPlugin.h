#import <Foundation/Foundation.h>
#import <libarkui_ios/BridgePlugin.h>

@interface HarvestPlatformPlugin : BridgePlugin
+ (void)startKeyboardObserver;
+ (void)registerPlatformPlugin:(HarvestPlatformPlugin *)plugin;
+ (void)setLaunchVisible:(BOOL)visible;
@end
