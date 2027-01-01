// Shows wired headphones as EarPods, with their name and symbol. This file has the volume bar
// and Control Center, in SpringBoard; the player and its outputs are in Routes.x. The headphone jack
// does not say what is connected, so anything plugged into it counts as EarPods.

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "core.h"
#import "earpods.h"
#import "log.h"
#import "report.h"
#import "settings.h"

// Name and icon of an audio output. The icon is either an image or an animated package.
@interface MRUOutputDeviceAsset : NSObject
- (UIImage *)icon;
- (id)packageDescription;
@end

@interface MRUSystemOutputDeviceRouteController : NSObject
+ (instancetype)sharedController;
- (NSHashTable *)observers;
- (id)systemOutputDeviceRoute;
- (MRUOutputDeviceAsset *)systemOutputDeviceAsset;
@end

@interface MediaControlsVolumeSliderView : UIControl
@property (nonatomic, retain) UIImage *glyphImage;
@property (nonatomic, retain) id glyphPackageDescription;
@end

@interface MRUVolumeView : UIView
- (MediaControlsVolumeSliderView *)primarySlider;
@end

@interface MRUVolumeViewController : UIViewController
- (void)updateSliderAsset;
@end

@interface SBElasticRouteDisplayContext : NSObject
+ (instancetype)routeContextWithName:(NSString *)name glyphImage:(UIImage *)image;
@end

@interface AVOutputContext : NSObject
+ (instancetype)sharedAudioPresentationOutputContext;
+ (instancetype)sharedSystemAudioContext;
- (NSArray *)outputDevices;
@end

@interface NSObject (EarPodsRevivalRoute)
- (void)systemOutputDeviceRouteControllerDidUpdateOutputDevices:(id)controller;
@end

static char jackKey, sliderKey;
BOOL jackInUse;
static ep_output output = EP_OUTPUT_START; // Main thread only.
static BOOL ready;

// The output chosen in AirPlay, asked directly: the copies that the player keeps can be old.
// It may ask another process, so never from the main thread.
static BOOL readJack(void) {
    Class class = %c(AVOutputContext);
    if ([class respondsToSelector:@selector(sharedAudioPresentationOutputContext)]) {
        AVOutputContext *context = [class sharedAudioPresentationOutputContext];
        NSArray *devices = [context respondsToSelector:@selector(outputDevices)] ? [context outputDevices] : nil;
        if (devices.count) return devices.count == 1 && isJackOutputDevice(devices[0]);
    }
    return isJackRoute([[%c(MRUSystemOutputDeviceRouteController) sharedController] systemOutputDeviceRoute]);
}

static NSString *describeContext(SEL which) {
    Class class = %c(AVOutputContext);
    if (![class respondsToSelector:which]) return @"none";
    AVOutputContext *context = which == @selector(sharedSystemAudioContext)
        ? [class sharedSystemAudioContext] : [class sharedAudioPresentationOutputContext];
    NSMutableArray *devices = [NSMutableArray array];
    for (id device in [context outputDevices])
        [devices addObject:[NSString stringWithFormat:@"%@/%@", [device valueForKey:@"deviceType"], [device valueForKey:@"deviceSubType"]]];
    return [devices componentsJoinedByString:@"+"];
}

// What each part of iOS says about the output. AVFoundation counts the types one less.
static NSString *describeOutput(void) {
    NSArray *ports = [AVAudioSession.sharedInstance.currentRoute.outputs valueForKey:@"portType"];
    return [NSString stringWithFormat:@"presentation %@, system %@, route %@, session %@",
        describeContext(@selector(sharedAudioPresentationOutputContext)),
        describeContext(@selector(sharedSystemAudioContext)),
        describeRoute([[%c(MRUSystemOutputDeviceRouteController) sharedController] systemOutputDeviceRoute]),
        [ports componentsJoinedByString:@"+"]];
}

// iOS can announce a change of output before the output says what it is now, so the status bar
// asks again until it settles. A new change starts over. Main thread only.
void checkJack(void) {
    if (!ready) return;
    unsigned long check = ep_newCheck(&output);
    for (NSNumber *delay in @[@0, @0.3, @1]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay.doubleValue * NSEC_PER_SEC),
                       dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            BOOL inUse = readJack();
            int plug = readPlug();
            note(@"check %lu after %@: jack %d plug %d; %@", check, delay, inUse, plug, describeOutput());
            dispatch_async(dispatch_get_main_queue(), ^{
                int changes = ep_apply(&output, check, inUse, plug);
                if (changes & EP_PLUG_CHANGED) showPlug(plug);
                if (!(changes & EP_JACK_CHANGED)) return;
                jackInUse = inUse;
                refreshStatusBar();
                note(@"status bar: jack %d", inUse);
            });
        });
    }
}

static id markJack(id asset, id route) {
    if (asset && isJackRoute(route))
        objc_setAssociatedObject(asset, &jackKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return asset;
}

static BOOL isEarPods(id asset) {
    return asset && objc_getAssociatedObject(asset, &jackKey);
}

UIImage *earPodsImage(UIImage *original, CGFloat side) {
    const CGFloat points = 24;
    CGFloat target = MAX(original.size.width, original.size.height);
    if (target <= 0) target = side;
    static NSCache<NSNumber *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    UIImage *cached = [cache objectForKey:@(target)];
    if (cached) return cached;

    UIImage *(^symbol)(CGFloat) = ^(CGFloat size) {
        UIImageConfiguration *configuration = [UIImageSymbolConfiguration configurationWithPointSize:size];
        return [UIImage systemImageNamed:@"earpods" withConfiguration:configuration]
            ?: [UIImage systemImageNamed:@"headphones" withConfiguration:configuration];
    };
    UIImage *image = symbol(points);
    CGFloat current = MAX(image.size.width, image.size.height);
    image = symbol(ep_symbolSize(points, current, target));
    image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (image) [cache setObject:image forKey:@(target)];
    return image;
}

%hook MRUOutputDeviceAsset

- (id)initWithOutputDeviceRoute:(id)route {
    return markJack(%orig, route);
}

- (NSString *)localizedDisplayTitle {
    return isEarPods(self) ? EARPODS_NAME : %orig;
}

- (UIImage *)icon {
    return isEarPods(self) ? earPodsImage(nil, 0) : %orig;
}

- (id)packageDescription {
    return isEarPods(self) ? nil : %orig;
}

%end

%hook MRUSystemOutputDeviceRouteController

// iOS calls this on every change of output, also between headphones that are all connected.
- (void)updateOutputDevices {
    %orig;
    note(@"event: route controller");
    checkJack();
}

- (id)outputDeviceAssetForOutputDeviceRoute:(id)route {
    return markJack(%orig, route);
}

%end

// Volume in Control Center, in case it only looks at the package.
%hook MRUVolumeViewController

- (void)updateSliderAsset {
    MediaControlsVolumeSliderView *slider = nil;
    if ([self.viewIfLoaded respondsToSelector:@selector(primarySlider)])
        slider = [(MRUVolumeView *)self.viewIfLoaded primarySlider];
    if (![slider respondsToSelector:@selector(setGlyphImage:)] ||
        ![slider respondsToSelector:@selector(setGlyphPackageDescription:)]) return %orig;

    MRUOutputDeviceAsset *asset = [[%c(MRUSystemOutputDeviceRouteController) sharedController] systemOutputDeviceAsset];
    BOOL earPods = isEarPods(asset), before = objc_getAssociatedObject(slider, &sliderKey) != nil;
    if (before && !earPods) slider.glyphImage = nil;
    %orig;
    objc_setAssociatedObject(slider, &sliderKey, earPods ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!earPods) return;
    UIImage *image = earPodsImage(nil, 0);
    if (slider.glyphPackageDescription) slider.glyphPackageDescription = nil;
    if (slider.glyphImage != image) slider.glyphImage = image;
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    [self updateSliderAsset];
}

%end

// Bar of the volume buttons, in case it only looks at the package.
%hook SBElasticRouteDisplayContext

+ (id)routeContextWithName:(NSString *)name valueTransformer:(id)transformer glyphPackage:(id)package {
    if (package || ![name isEqual:EARPODS_NAME]) return %orig;
    return [self routeContextWithName:name glyphImage:earPodsImage(nil, 0)];
}

%end

// Whatever was drawn before the hooks were ready is drawn again.
static void redraw(void) {
    MRUSystemOutputDeviceRouteController *controller = [%c(MRUSystemOutputDeviceRouteController) sharedController];
    for (id observer in [controller observers].allObjects) {
        if ([observer respondsToSelector:@selector(systemOutputDeviceRouteControllerDidUpdateOutputDevices:)])
            [observer systemOutputDeviceRouteControllerDidUpdateOutputDevices:controller];
    }
}

static BOOL has(Class class, SEL method, const char *name) {
    if (class_getInstanceMethod(class, method)) return YES;
    LOG("this iOS is different, changing nothing: %{public}s %{public}s", name, sel_getName(method));
    return NO;
}

static void start(void) {
    Class asset = %c(MRUOutputDeviceAsset), controller = %c(MRUSystemOutputDeviceRouteController);
    Class context = object_getClass(%c(SBElasticRouteDisplayContext));
    Class volume = %c(MRUVolumeViewController);
    if (!has(asset, @selector(initWithOutputDeviceRoute:), "asset") ||
        !has(asset, @selector(localizedDisplayTitle), "asset") ||
        !has(asset, @selector(icon), "asset") ||
        !has(asset, @selector(packageDescription), "asset") ||
        !has(controller, @selector(outputDeviceAssetForOutputDeviceRoute:), "controller") ||
        !has(controller, @selector(updateOutputDevices), "controller") ||
        !has(controller, @selector(systemOutputDeviceRoute), "controller") ||
        !has(controller, @selector(observers), "controller") ||
        !has(controller, @selector(systemOutputDeviceAsset), "controller") ||
        !has(object_getClass(controller), @selector(sharedController), "controller") ||
        !has(context, @selector(routeContextWithName:valueTransformer:glyphPackage:), "context") ||
        !has(context, @selector(routeContextWithName:glyphImage:), "context") ||
        !has(volume, @selector(viewWillAppear:), "volume") ||
        !has(volume, @selector(updateSliderAsset), "volume")) return;
    %init;
    ready = YES;
    redraw();
    checkJack();

    for (NSString *name in @[@"AVOutputContextOutputDevicesDidChangeNotification",
                             @"AVOutputContextOutputDeviceDidChangeNotification",
                             @"AVSystemController_HeadphoneJackIsConnectedDidChangeNotification",
                             AVAudioSessionRouteChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil
                                                         queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(NSNotification *notification) {
            note(@"event: %@", name);
            checkJack();
        }];
    }
    startReport(^{
        return [NSString stringWithFormat:@"jack %d plug %d; %@\n%@", output.jack, output.plug, describeOutput(), describeStatusBars()];
    });
    LOG("loaded");
}

%ctor {
    if (!settingsEnabled()) return;
    hookRoutes();
    if (![NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"]) return;
    hookStatusBar();
    hookControlCenter();
    // Nothing else is touched until SpringBoard has started: using images before can hang it.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                    object:nil queue:nil
                                                usingBlock:^(NSNotification *note) {
        static dispatch_once_t once;
        dispatch_once(&once, ^{ dispatch_async(dispatch_get_main_queue(), ^{ start(); }); });
    }];
}
