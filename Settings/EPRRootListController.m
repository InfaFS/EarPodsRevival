// Settings panel: logo, on/off switch and respring button.

#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <dlfcn.h>
#import <notify.h>
#import "../log.h"
#import "../report.h"
#import "../settings.h"

@interface SBSRelaunchAction : NSObject
+ (instancetype)actionWithReason:(NSString *)reason options:(NSUInteger)options targetURL:(NSURL *)url;
@end

@interface FBSSystemService : NSObject
+ (instancetype)sharedService;
- (void)sendActions:(NSSet *)actions withResult:(id)result;
@end

@interface EPRRootListController : PSListController
@end

@implementation EPRRootListController

- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    UIImage *logo = [UIImage imageNamed:@"logo" inBundle:[NSBundle bundleForClass:self.class]
          compatibleWithTraitCollection:nil];
    UIImageView *imageView = [[UIImageView alloc] initWithImage:logo];
    imageView.contentMode = UIViewContentModeCenter;
    imageView.frame = CGRectMake(0, 0, 0, 120);
    self.table.tableHeaderView = imageView;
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

- (void)shareReport {
    [NSFileManager.defaultManager removeItemAtPath:REPORT_PATH error:nil];
    notify_post(REPORT_REQUEST);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (![NSFileManager.defaultManager fileExistsAtPath:REPORT_PATH]) {
            [self showMessage:@"There is no report. The tweak has to be on; respring and try again."];
            return;
        }
        [self presentViewController:[[UIActivityViewController alloc]
            initWithActivityItems:@[[NSURL fileURLWithPath:REPORT_PATH]] applicationActivities:nil]
                           animated:YES completion:nil];
    });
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
