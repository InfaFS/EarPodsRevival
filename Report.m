#import <UIKit/UIKit.h>
#import <notify.h>
#import "log.h"
#import "report.h"

static NSMutableArray<NSString *> *lines;

static dispatch_queue_t queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        lines = [NSMutableArray array];
        queue = dispatch_queue_create("io.github.infafs.earpodsrevival.report", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

void note(NSString *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    NSString *text = [[NSString alloc] initWithFormat:format arguments:arguments];
    va_end(arguments);
    NSTimeInterval time = NSProcessInfo.processInfo.systemUptime;
    dispatch_async(queue(), ^{
        [lines addObject:[NSString stringWithFormat:@"%.2f  %@", time, text]];
        if (lines.count > 600) [lines removeObjectsInRange:NSMakeRange(0, 100)];
    });
}

void startReport(NSString *(^now)(void)) {
    int token;
    notify_register_dispatch(REPORT_REQUEST, &token, dispatch_get_main_queue(), ^(int received) {
        NSString *state = now();
        dispatch_async(queue(), ^{
            NSString *text = [NSString stringWithFormat:@"EarPodsRevival report\niOS %@\n\n== Now (%.2f)\n%@\n\n== Before\n%@\n",
                NSProcessInfo.processInfo.operatingSystemVersionString, NSProcessInfo.processInfo.systemUptime,
                state, [lines componentsJoinedByString:@"\n"]];
            if (![text writeToFile:REPORT_PATH atomically:YES encoding:NSUTF8StringEncoding error:nil])
                LOG("report: could not save");
        });
    });
}
