// Settings panel of the test version: asks SpringBoard for the report and shares it.

#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <notify.h>
#import "../report.h"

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

@end
