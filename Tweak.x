// SpringBoard: shows wired headphones as EarPods, with their name and symbol, in the volume
// bar and in Control Center. The headphone jack does not say what is connected, so
// anything plugged into it counts as EarPods.

#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "earpods.h"
#import "log.h"
#import "settings.h"

// Name and icon of an audio output. The icon is either an image or an animated package.
@interface MRUOutputDeviceAsset : NSObject
- (NSInteger)type;
- (UIImage *)icon;
- (id)packageDescription;
@end

@interface MRUSystemOutputDeviceRouteController : NSObject
+ (instancetype)sharedController;
- (void)updateOutputDevices;
- (NSHashTable *)observers;
- (MRUOutputDeviceAsset *)primaryOutputDeviceAsset;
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

@interface NSObject (EarPodsRevivalRoute)
- (BOOL)isDeviceRoute;
- (void)systemOutputDeviceRouteControllerDidUpdateOutputDevices:(id)controller;
@end

static char localKey, sliderKey;
NSString *jackName;
NSString *knownJackName = @"Headphones";
static void refresh(void);

static NSString *readJackName(void) {
    NSArray<AVAudioSessionPortDescription *> *outputs = AVAudioSession.sharedInstance.currentRoute.outputs;
    if (outputs.count != 1 || ![outputs[0].portType isEqualToString:AVAudioSessionPortHeadphones]) return nil;
    return outputs[0].portName ?: @"Headphones";
}

// Main thread only.
static void setJackName(NSString *name) {
    static NSMutableSet *names; // Never released: other threads may be reading the current one.
    if (!names) names = [NSMutableSet setWithObject:knownJackName];
    if (name) {
        [names addObject:name];
        knownJackName = [names member:name];
    }
    BOOL changed = (name != nil) != (jackName != nil);
    jackName = name ? knownJackName : nil;
    if (changed) dispatch_async(dispatch_get_main_queue(), ^{ refresh(); });
}

void syncJack(void) {
    static CFTimeInterval last;
    if (!NSThread.isMainThread || CACurrentMediaTime() - last < 0.1) return;
    last = CACurrentMediaTime();
    setJackName(readJackName());
}

// Without making the interface wait. The first answer can still be the old output.
static void checkJack(void) {
    for (NSNumber *delay in @[@0, @0.5, @1.5]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay.doubleValue * NSEC_PER_SEC),
                       dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSString *name = readJackName();
            dispatch_async(dispatch_get_main_queue(), ^{ setJackName(name); });
        });
    }
}

// Marks the outputs of this iPhone, so an AirPlay one is never taken for the EarPods.
static id markLocal(id asset, id route) {
    BOOL local = route && (![route respondsToSelector:@selector(isDeviceRoute)] || [route isDeviceRoute]);
    if (asset && local && !jackName) syncJack();
    if (asset && local) objc_setAssociatedObject(asset, &localKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return asset;
}

static BOOL isEarPods(id asset) {
    return jackName && asset && objc_getAssociatedObject(asset, &localKey);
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
    if (target > 0 && current > 0) image = symbol(points * target / current);
    image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (image) [cache setObject:image forKey:@(target)];
    return image;
}

%hook MRUOutputDeviceAsset

- (id)initWithOutputDeviceRoute:(id)route {
    return markLocal(%orig, route);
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

- (id)outputDeviceAssetForOutputDeviceRoute:(id)route {
    return markLocal(%orig, route);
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

    MRUOutputDeviceAsset *asset = [[%c(MRUSystemOutputDeviceRouteController) sharedController] primaryOutputDeviceAsset];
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
    checkJack();
    [self updateSliderAsset];
}

%end

// Bar of the volume buttons, in case it only looks at the package.
%hook SBElasticRouteDisplayContext

+ (id)routeContextWithName:(NSString *)name valueTransformer:(id)transformer glyphPackage:(id)package {
    if (package || !jackName || ![name isEqual:EARPODS_NAME]) return %orig;
    return [self routeContextWithName:name glyphImage:earPodsImage(nil, 0)];
}

%end

static void refresh(void) {
    MRUSystemOutputDeviceRouteController *controller = [%c(MRUSystemOutputDeviceRouteController) sharedController];
    [controller updateOutputDevices];
    // The outputs may be the same as before for iOS, so everything that shows them is told.
    if ([controller respondsToSelector:@selector(observers)]) {
        for (id observer in [controller observers].allObjects) {
            if ([observer respondsToSelector:@selector(systemOutputDeviceRouteControllerDidUpdateOutputDevices:)])
                [observer systemOutputDeviceRouteControllerDidUpdateOutputDevices:controller];
        }
    }
    refreshStatusBar();
    MRUOutputDeviceAsset *asset = [controller primaryOutputDeviceAsset];
    LOG("output changed: wired %d, type %ld, shown as EarPods %d", jackName != nil, (long)asset.type, isEarPods(asset));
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
        !has(controller, @selector(primaryOutputDeviceAsset), "controller") ||
        !has(object_getClass(controller), @selector(sharedController), "controller") ||
        !has(context, @selector(routeContextWithName:valueTransformer:glyphPackage:), "context") ||
        !has(context, @selector(routeContextWithName:glyphImage:), "context") ||
        !has(volume, @selector(viewWillAppear:), "volume") ||
        !has(volume, @selector(updateSliderAsset), "volume")) return;
    %init;
    hookRoutes();
    checkJack();

    [NSNotificationCenter.defaultCenter addObserverForName:AVAudioSessionRouteChangeNotification object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        checkJack();
    }];
    LOG("loaded");
}

%ctor {
    if (!settingsEnabled()) return;
    hookStatusBar();
    // Nothing else is touched until SpringBoard has started: using images before can hang it.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                    object:nil queue:nil
                                                usingBlock:^(NSNotification *note) {
        static dispatch_once_t once;
        dispatch_once(&once, ^{ dispatch_async(dispatch_get_main_queue(), ^{ start(); }); });
    }];
}
