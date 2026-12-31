// SpringBoard: on request, writes the declarations of the classes that show the volume
// and the audio output. It only reads; nothing is hooked.

#import <AVFoundation/AVFoundation.h>
#import <notify.h>
#import <objc/runtime.h>
#import "log.h"
#import "report.h"

static BOOL isWanted(NSString *name) {
    static NSRegularExpression *wanted;
    if (!wanted) wanted = [NSRegularExpression regularExpressionWithPattern:
        @"^(MRU.*(Asset|Volume|OutputDevice|Route)|SB.*(Volume|Elastic)|CCUI.*Slider|CCUICAPackage|MRAVOutputDevice$)"
                                                                    options:0 error:nil];
    return [wanted firstMatchInString:name options:0 range:NSMakeRange(0, name.length)] != nil;
}

static void addMethods(NSMutableString *out, Class class, char kind) {
    unsigned count = 0;
    Method *methods = class_copyMethodList(class, &count);
    for (unsigned i = 0; i < count; i++) {
        [out appendFormat:@"%c %s  %s\n", kind, sel_getName(method_getName(methods[i])),
            method_getTypeEncoding(methods[i]) ?: ""];
    }
    free(methods);
}

static void addClass(NSMutableString *out, Class class) {
    Class parent = class_getSuperclass(class);
    [out appendFormat:@"\n@interface %s : %s\n", class_getName(class), parent ? class_getName(parent) : "-"];
    unsigned count = 0;
    Ivar *ivars = class_copyIvarList(class, &count);
    for (unsigned i = 0; i < count; i++) {
        [out appendFormat:@"  %s  %s\n", ivar_getName(ivars[i]) ?: "", ivar_getTypeEncoding(ivars[i]) ?: ""];
    }
    free(ivars);
    addMethods(out, object_getClass((id)class), '+');
    addMethods(out, class, '-');
}

static void writeReport(void) {
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"EarPodsRevival report\niOS %@\n", NSProcessInfo.processInfo.operatingSystemVersionString];
    // The type of output only: names of Bluetooth devices can be personal.
    for (AVAudioSessionPortDescription *port in AVAudioSession.sharedInstance.currentRoute.outputs) {
        [out appendFormat:@"output: %@\n", port.portType];
    }

    unsigned count = 0;
    const char **names = NULL;
    NSMutableArray *found = [NSMutableArray array];
    unsigned images = 0;
    const char **paths = objc_copyImageNames(&images);
    for (unsigned i = 0; i < images; i++) {
        if (!strstr(paths[i], "MediaControls") && !strstr(paths[i], "SpringBoard") &&
            !strstr(paths[i], "ControlCenterUIKit") && !strstr(paths[i], "MediaRemote")) continue;
        names = objc_copyClassNamesForImage(paths[i], &count);
        for (unsigned j = 0; j < count; j++) {
            NSString *name = @(names[j]);
            if (name && isWanted(name)) [found addObject:name];
        }
        free(names);
    }
    free(paths);
    for (NSString *name in [found sortedArrayUsingSelector:@selector(compare:)]) {
        Class class = objc_getClass(name.UTF8String);
        if (class) addClass(out, class);
    }

    NSError *error;
    if ([out writeToFile:REPORT_PATH atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
        notify_post(REPORT_READY);
    } else {
        LOG("report: could not save, error %ld", (long)error.code);
    }
}

__attribute__((constructor)) static void start(void) {
    int token;
    notify_register_dispatch(REPORT_REQUEST, &token, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0),
                             ^(int received) { @autoreleasepool { writeReport(); } });
}
