#import "HarvestPlatformPlugin.h"
#import <Security/Security.h>
#import <WebKit/WebKit.h>
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import <libarkui_ios/StageViewController.h>
#import "EntryEntryAbilityViewController.h"

static CGFloat harvestKeyboardHeight = 0;
static BOOL harvestKeyboardObserverStarted = false;
static __weak HarvestPlatformPlugin *harvestSharedPlatformPlugin = nil;
static BOOL harvestLaunchVisible = YES;
static BOOL harvestAppDarkBars = YES;

@interface HarvestPlatformPlugin () <UNUserNotificationCenterDelegate>
@end

@implementation HarvestPlatformPlugin

+ (void)registerPlatformPlugin:(HarvestPlatformPlugin *)plugin {
    harvestSharedPlatformPlugin = plugin;
    UNUserNotificationCenter.currentNotificationCenter.delegate = plugin;
}

+ (void)setLaunchVisible:(BOOL)visible {
    harvestLaunchVisible = visible;
    UIStatusBarStyle style = (visible || harvestAppDarkBars) ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent;
    [[UIApplication sharedApplication] setStatusBarStyle:style animated:NO];
}

+ (void)startKeyboardObserver {
    if (harvestKeyboardObserverStarted) return;
    harvestKeyboardObserverStarted = true;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    void (^handler)(NSNotification *) = ^(NSNotification *note) {
        UIWindow *window = [UIApplication sharedApplication].keyWindow;
        CGRect end = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
        CGRect frame = [window convertRect:end fromWindow:nil];
        CGFloat overlap = MAX(0, CGRectGetMaxY(window.bounds) - CGRectGetMinY(frame));
        if (CGRectGetMinY(frame) >= CGRectGetMaxY(window.bounds)) overlap = 0;
        harvestKeyboardHeight = overlap;
        [harvestSharedPlatformPlugin sendMessage:@{ @"event": @"keyboardChange" }];
    };
    [center addObserverForName:UIKeyboardWillChangeFrameNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:handler];
    [center addObserverForName:UIKeyboardWillHideNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        harvestKeyboardHeight = 0;
        [harvestSharedPlatformPlugin sendMessage:@{ @"event": @"keyboardChange" }];
    }];
}

- (id)callMethodSync:(NSString *)methodName parameters:(id)firstObj, ... {
    NSMutableArray *parameters = [NSMutableArray array];
    if (firstObj) {
        [parameters addObject:firstObj];
        va_list args;
        va_start(args, firstObj);
        id value;
        while ((value = va_arg(args, id))) [parameters addObject:value];
        va_end(args);
    }
    return [self dispatchMethod:methodName parameters:parameters];
}

- (void)userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler {
    completionHandler(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList |
                      UNNotificationPresentationOptionSound);
}

- (NSString *)notificationStatus {
    static NSString *status = @"pending";
    @synchronized (self) {
        [UNUserNotificationCenter.currentNotificationCenter getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
            BOOL granted = settings.authorizationStatus == UNAuthorizationStatusAuthorized ||
                           settings.authorizationStatus == UNAuthorizationStatusProvisional ||
                           settings.authorizationStatus == UNAuthorizationStatusEphemeral;
            @synchronized (self) {
                status = granted ? @"granted" : (settings.authorizationStatus == UNAuthorizationStatusNotDetermined ? @"unknown" : @"denied");
            }
        }];
        return status;
    }
}

- (NSString *)notificationRequest {
    static BOOL requesting = NO;
    @synchronized (self) {
        if (requesting) return @"pending";
        requesting = YES;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [UNUserNotificationCenter.currentNotificationCenter requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionBadge | UNAuthorizationOptionSound
            completionHandler:^(BOOL granted, NSError *error) {
                @synchronized (self) { requesting = NO; }
                [self notificationStatus];
            }];
    });
    return @"pending";
}

- (NSString *)notificationDeliver:(NSString *)payload {
    NSDictionary *parameters = [NSJSONSerialization JSONObjectWithData:[payload dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if (![parameters isKindOfClass:NSDictionary.class]) return @"error";
    UNMutableNotificationContent *content = [UNMutableNotificationContent new];
    content.title = parameters[@"title"];
    content.body = parameters[@"content"];
    content.sound = UNNotificationSound.defaultSound;
    UNNotificationRequest *request = [UNNotificationRequest requestWithIdentifier:parameters[@"id"] content:content trigger:nil];
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:request withCompletionHandler:nil];
    return @"ok";
}

- (NSString *)notificationCancel:(NSString *)identifier {
    [UNUserNotificationCenter.currentNotificationCenter removePendingNotificationRequestsWithIdentifiers:@[identifier]];
    [UNUserNotificationCenter.currentNotificationCenter removeDeliveredNotificationsWithIdentifiers:@[identifier]];
    return @"ok";
}

- (NSString *)notificationClear {
    [UNUserNotificationCenter.currentNotificationCenter removeAllPendingNotificationRequests];
    [UNUserNotificationCenter.currentNotificationCenter removeAllDeliveredNotifications];
    return @"ok";
}

- (void)callMethod:(MethodData *)method {
    id result = [self dispatchMethod:method.methodName parameters:method.parameter ?: @[]];
    if ([self.methodResult respondsToSelector:@selector(onSuccess:resultValue:)]) {
        [self.methodResult onSuccess:method.methodName resultValue:result];
    }
}

- (id)dispatchMethod:(NSString *)name parameters:(NSArray *)p {
    if ([name isEqualToString:@"notificationStatus"]) return [self notificationStatus];
    if ([name isEqualToString:@"notificationRequest"]) return [self notificationRequest];
    if ([name isEqualToString:@"notificationDeliver"] && p.count >= 1) return [self notificationDeliver:p[0]];
    if ([name isEqualToString:@"notificationCancel"] && p.count >= 1) return [self notificationCancel:p[0]];
    if ([name isEqualToString:@"notificationClear"]) return [self notificationClear];
    if ([name isEqualToString:@"write"] && p.count >= 2) return [self write:p[0] value:p[1]];
    if ([name isEqualToString:@"read"] && p.count >= 1) return [self read:p[0]];
    if ([name isEqualToString:@"remove"] && p.count >= 1) return [self remove:p[0]];
    if ([name isEqualToString:@"webCookieSet"] && p.count >= 2) return [self webCookieSet:p[0] value:p[1]];
    if ([name isEqualToString:@"platformName"]) return @"Apple";
    if ([name isEqualToString:@"systemTheme"]) return [self systemTheme];
    if ([name isEqualToString:@"windowMetrics"]) return [self windowMetrics];
    if ([name isEqualToString:@"appReady"]) {
        [EntryEntryAbilityViewController harvestNotifyAppReady];
        return @"ok";
    }
    if ([name isEqualToString:@"setSystemBars"] && p.count >= 2) return [self setSystemBars:p[0] background:p[1]];
    if ([name isEqualToString:@"openUrl"] && p.count >= 1) return [self openUrl:p[0]];
    if ([name isEqualToString:@"shareText"] && p.count >= 2) return [self shareText:p[0] title:p[1]];
    if ([name isEqualToString:@"shareFile"] && p.count >= 2) return [self shareFile:p[0] title:p[1]];
    if ([name isEqualToString:@"saveFile"] && p.count >= 2) return [self saveFile:p[0] data:p[1]];
    return nil;
}

- (NSString *)write:(NSString *)alias value:(NSString *)value {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: @"HarvestSecureStorage",
        (__bridge id)kSecAttrAccount: alias
    };
    SecItemDelete((__bridge CFDictionaryRef)query);
    NSData *data = [value dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *attributes = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: @"HarvestSecureStorage",
        (__bridge id)kSecAttrAccount: alias,
        (__bridge id)kSecValueData: data,
        (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    };
    OSStatus status = SecItemAdd((__bridge CFDictionaryRef)attributes, NULL);
    return status == errSecSuccess ? @"ok" : @"error";
}

- (NSString *)read:(NSString *)alias {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: @"HarvestSecureStorage",
        (__bridge id)kSecAttrAccount: alias,
        (__bridge id)kSecReturnData: @YES,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne
    };
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status != errSecSuccess || !result) return @"";
    NSData *data = (__bridge NSData *)result;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
}

- (NSString *)remove:(NSString *)alias {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: @"HarvestSecureStorage",
        (__bridge id)kSecAttrAccount: alias
    };
    SecItemDelete((__bridge CFDictionaryRef)query);
    return @"ok";
}

- (NSString *)webCookieSet:(NSString *)url value:(NSString *)value {
    NSURL *address = [NSURL URLWithString:url];
    NSString *host = address.host;
    if (!host.length || !value.length) return @"error";
    NSString *first = [value componentsSeparatedByString:@";"][0];
    NSRange equal = [first rangeOfString:@"="];
    if (equal.location == NSNotFound || equal.location == 0) return @"error";
    NSString *name = [[first substringToIndex:equal.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSString *cookieValue = [[first substringFromIndex:equal.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSString *path = @"/";
    for (NSString *part in [value componentsSeparatedByString:@";"]) {
        NSString *trimmed = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([trimmed.lowercaseString hasPrefix:@"path="]) path = [trimmed substringFromIndex:5];
    }
    NSMutableDictionary *properties = [@{
        NSHTTPCookieName: name,
        NSHTTPCookieValue: cookieValue,
        NSHTTPCookieDomain: host,
        NSHTTPCookiePath: path
    } mutableCopy];
    if ([address.scheme.lowercaseString isEqualToString:@"https"]) properties[NSHTTPCookieSecure] = @YES;
    NSHTTPCookie *cookie = [NSHTTPCookie cookieWithProperties:properties];
    if (!cookie) return @"error";
    dispatch_block_t writeCookie = ^{
        WKHTTPCookieStore *store = WKWebsiteDataStore.defaultDataStore.httpCookieStore;
        [store setCookie:cookie completionHandler:^{}];
    };
    if ([NSThread isMainThread]) writeCookie();
    else dispatch_sync(dispatch_get_main_queue(), writeCookie);
    return @"ok";
}

- (NSString *)systemTheme {
    __block NSString *theme = @"light";
    dispatch_block_t readTheme = ^{
        theme = UIScreen.mainScreen.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? @"dark" : @"light";
    };
    if ([NSThread isMainThread]) readTheme();
    else dispatch_sync(dispatch_get_main_queue(), readTheme);
    return theme;
}

- (NSString *)windowMetrics {
    __block NSString *result = nil;
    void (^readInsets)(void) = ^{
        UIWindow *window = [UIApplication sharedApplication].keyWindow;
        [window layoutIfNeeded];
        UIEdgeInsets safe = window.safeAreaInsets;
        if (safe.top <= 0 && window.windowScene.statusBarManager.statusBarFrame.size.height > 0) {
            safe.top = window.windowScene.statusBarManager.statusBarFrame.size.height;
        }
        NSDictionary *values = @{
            @"top": @(safe.top),
            @"bottom": @(safe.bottom),
            @"height": @(window.bounds.size.height),
            @"keyboard": @(harvestKeyboardHeight),
            @"platform": @"Apple"
        };
        NSData *data = [NSJSONSerialization dataWithJSONObject:values options:0 error:nil];
        result = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    };
    if ([NSThread isMainThread]) readInsets();
    else dispatch_sync(dispatch_get_main_queue(), readInsets);
    return result ?: @"{\"top\":0,\"bottom\":0,\"height\":0,\"keyboard\":0,\"platform\":\"Apple\"}";
}

- (NSString *)setSystemBars:(BOOL)dark background:(NSString *)background {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *hex = [background hasPrefix:@"#"] ? [background substringFromIndex:1] : background;
        if (hex.length >= 6) {
            unsigned int rgb = 0;
            [[NSScanner scannerWithString:[hex substringFromIndex:hex.length - 6]] scanHexInt:&rgb];
            UIColor *color = [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0
                                             green:((rgb >> 8) & 255) / 255.0
                                              blue:(rgb & 255) / 255.0 alpha:1.0];
            UIWindow *window = [UIApplication sharedApplication].keyWindow;
            window.backgroundColor = color;
            window.rootViewController.view.backgroundColor = color;
        }
        [[UIApplication sharedApplication] setStatusBarStyle:(dark ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent) animated:NO];
        UIViewController *controller = [UIApplication sharedApplication].keyWindow.rootViewController;
        while ([controller isKindOfClass:[UINavigationController class]]) {
            UIViewController *visible = ((UINavigationController *)controller).visibleViewController;
            if (!visible || visible == controller) break;
            controller = visible;
        }
        harvestAppDarkBars = dark;
        if ([controller isKindOfClass:[EntryEntryAbilityViewController class]]) {
            ((EntryEntryAbilityViewController *)controller).harvestDarkSystemBars = dark;
            ((StageViewController *)controller).statusBarStyle = dark ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent;
        }
        [controller setNeedsStatusBarAppearanceUpdate];
        [[UIApplication sharedApplication].keyWindow.rootViewController setNeedsStatusBarAppearanceUpdate];
        [HarvestPlatformPlugin setLaunchVisible:harvestLaunchVisible];
    });
    return @"ok";
}

- (NSString *)openUrl:(NSString *)value {
    NSURL *url = [NSURL URLWithString:value];
    if (!url || (![url.scheme isEqualToString:@"https"] && ![url.scheme isEqualToString:@"http"])) return @"error";
    dispatch_async(dispatch_get_main_queue(), ^{
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
    });
    return @"ok";
}

- (NSString *)shareText:(NSString *)text title:(NSString *)title {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *controller = [UIApplication sharedApplication].keyWindow.rootViewController;
        UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
        [controller presentViewController:activity animated:YES completion:nil];
    });
    return @"ok";
}

- (NSString *)shareFile:(NSString *)path title:(NSString *)title {
    NSURL *url = [NSURL fileURLWithPath:path];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) return @"error";
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *controller = [UIApplication sharedApplication].keyWindow.rootViewController;
        UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
        [controller presentViewController:activity animated:YES completion:nil];
    });
    return @"ok";
}

- (NSString *)saveFile:(NSString *)name data:(id)data {
    NSData *bytes = nil;
    if ([data isKindOfClass:[NSData class]]) bytes = data;
    else if ([data isKindOfClass:[NSString class]]) bytes = [[NSData alloc] initWithBase64EncodedString:data options:0];
    if (!bytes) return @"";
    NSString *safeName = [[name componentsSeparatedByCharactersInSet:[[NSCharacterSet alphanumericCharacterSet] invertedSet]] componentsJoinedByString:@"_"];
    NSString *directory = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) firstObject];
    directory = [directory stringByAppendingPathComponent:@"screenshots"];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *path = [directory stringByAppendingPathComponent:safeName];
    return [bytes writeToFile:path atomically:YES] ? path : @"";
}
@end
