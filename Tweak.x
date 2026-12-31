// SpringBoard: shows wired headphones as EarPods, with their name and symbol, in the volume
// bar and in Control Center. The headphone jack does not say what is connected, so
// anything plugged into it counts as EarPods.

#import <AVFoundation/AVFoundation.h>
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
@end

@interface SBElasticRouteDisplayContext : NSObject
+ (instancetype)routeContextWithName:(NSString *)name glyphImage:(UIImage *)image;
@end

@interface NSObject (EarPodsRevivalRoute)
- (BOOL)isDeviceRoute;
@end

static char localKey;
NSString *jackName;

static NSString *readJackName(void) {
    NSArray<AVAudioSessionPortDescription *> *outputs = AVAudioSession.sharedInstance.currentRoute.outputs;
    if (outputs.count != 1 || ![outputs[0].portType isEqualToString:AVAudioSessionPortHeadphones]) return nil;
    return outputs[0].portName ?: @"Headphones";
}

// Marks the outputs of this iPhone, so an AirPlay one is never taken for the EarPods.
static id markLocal(id asset, id route) {
    BOOL local = route && (![route respondsToSelector:@selector(isDeviceRoute)] || [route isDeviceRoute]);
    if (asset && local) objc_setAssociatedObject(asset, &localKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return asset;
}

static BOOL isEarPods(id asset) {
    return jackName && asset && objc_getAssociatedObject(asset, &localKey);
}

UIImage *earPodsImage(UIImage *original, CGFloat side) {
    const CGFloat points = 24;
    UIImage *(^symbol)(CGFloat) = ^(CGFloat size) {
        UIImageConfiguration *configuration = [UIImageSymbolConfiguration configurationWithPointSize:size];
        return [UIImage systemImageNamed:@"earpods" withConfiguration:configuration]
            ?: [UIImage systemImageNamed:@"headphones" withConfiguration:configuration];
    };
    UIImage *image = symbol(points);
    CGFloat target = MAX(original.size.width, original.size.height);
    if (target <= 0) target = side;
    CGFloat current = MAX(image.size.width, image.size.height);
    if (target > 0 && current > 0) image = symbol(points * target / current);
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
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
    %orig;
    MRUOutputDeviceAsset *asset = [[%c(MRUSystemOutputDeviceRouteController) sharedController] primaryOutputDeviceAsset];
    if (!isEarPods(asset) || ![self.viewIfLoaded respondsToSelector:@selector(primarySlider)]) return;
    MediaControlsVolumeSliderView *slider = [(MRUVolumeView *)self.viewIfLoaded primarySlider];
    if (![slider respondsToSelector:@selector(setGlyphImage:)] ||
        ![slider respondsToSelector:@selector(setGlyphPackageDescription:)]) return;
    if (slider.glyphPackageDescription) slider.glyphPackageDescription = nil;
    if (!slider.glyphImage) slider.glyphImage = earPodsImage(nil, 0);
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
    jackName = readJackName();
    MRUSystemOutputDeviceRouteController *controller = [%c(MRUSystemOutputDeviceRouteController) sharedController];
    [controller updateOutputDevices];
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
        !has(volume, @selector(updateSliderAsset), "volume")) return;
    %init;
    hookRoutes();
    refresh();

    [NSNotificationCenter.defaultCenter addObserverForName:AVAudioSessionRouteChangeNotification object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        if ((readJackName() != nil) != (jackName != nil)) refresh();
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
