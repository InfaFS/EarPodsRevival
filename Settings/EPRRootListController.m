// Settings panel: on/off switch and respring button.

#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <dlfcn.h>
#import "../log.h"
#import "../settings.h"
#import "../report.h"
#import <notify.h>

@interface SBSRelaunchAction : NSObject
+ (instancetype)actionWithReason:(NSString *)reason options:(NSUInteger)options targetURL:(NSURL *)url;
@end

@interface FBSSystemService : NSObject
+ (instancetype)sharedService;
- (void)sendActions:(NSSet *)actions withResult:(id)result;
@end

@interface EPRRootListController : PSListController
@end

@implementation EPRRootListController {
    int _token;
    BOOL _waiting;
}

- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    return @(settingsEnabled());
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *folder = SETTINGS_PATH.stringByDeletingLastPathComponent;
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES
                                             attributes:nil error:nil];
    if (![@{@"Enabled": @([value boolValue])} writeToFile:SETTINGS_PATH atomically:YES]) {
        LOG("settings: could not save");
        [self reloadSpecifiers];
        [self showMessage:@"The setting could not be saved."];
    }
}

- (void)createReport {
    if (_waiting) return;
    _waiting = YES;
    [NSFileManager.defaultManager removeItemAtPath:REPORT_PATH error:nil];
    __weak EPRRootListController *weakSelf = self;
    notify_register_dispatch(REPORT_READY, &_token, dispatch_get_main_queue(), ^(int token) {
        [weakSelf finish:YES];
    });
    notify_post(REPORT_REQUEST);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [weakSelf finish:NO];
    });
}

- (void)finish:(BOOL)ready {
    if (!_waiting) return;
    _waiting = NO;
    notify_cancel(_token);
    UIViewController *next;
    if (ready) {
        next = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:REPORT_PATH]]
                                                 applicationActivities:nil];
    } else {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"EarPodsRevival"
            message:@"No report. Respring and try again." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        next = alert;
    }
    [self presentViewController:next animated:YES completion:nil];
}

- (void)respring {
    dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_NOW);
    dlopen("/System/Library/PrivateFrameworks/FrontBoardServices.framework/FrontBoardServices", RTLD_NOW);
    Class action = NSClassFromString(@"SBSRelaunchAction");
    Class service = NSClassFromString(@"FBSSystemService");
    if (![action respondsToSelector:@selector(actionWithReason:options:targetURL:)] ||
        ![service respondsToSelector:@selector(sharedService)] ||
        ![service instancesRespondToSelector:@selector(sendActions:withResult:)]) {
        [self showMessage:@"Respring is not available here. Use your jailbreak app instead."];
        return;
    }
    const NSUInteger fadeToBlack = 1 << 2;
    id relaunch = [action actionWithReason:@"RestartRenderServer" options:fadeToBlack targetURL:nil];
    if (relaunch) [[service sharedService] sendActions:[NSSet setWithObject:relaunch] withResult:nil];
}

- (void)showMessage:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"EarPodsRevival" message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
