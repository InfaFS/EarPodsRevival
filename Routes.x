// Name and icon of the wired output in the AirPlay button and in the list of outputs.
// Every place is optional: the ones this iOS does not have are left alone.

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "earpods.h"
#import "log.h"

@interface MPAVRoute : NSObject
- (NSString *)routeName;
@end

@interface MRURoutingTableViewCell : UITableViewCell
- (void)setIconImage:(UIImage *)image;
@end

static char iconKey, earPodsKey;

// Other headphones can be in the same list, so the name iOS gives to the jack decides.
static BOOL isJackName(NSString *name) {
    return [name isEqual:knownJackName] || [name isEqual:EARPODS_NAME];
}

static BOOL isJackRoute(id route) {
    return [route respondsToSelector:@selector(routeName)] && isJackName([route routeName]);
}

%group RouteName
%hook MPAVRoute
- (NSString *)routeName {
    NSString *name = %orig;
    return isJackName(name) ? EARPODS_NAME : name;
}
%end
%end

%group OutputRouteName
%hook MPAVOutputDeviceRoute
- (NSString *)routeName {
    NSString *name = %orig;
    return isJackName(name) ? EARPODS_NAME : name;
}
%end
%end

%group EndpointRouteName
%hook MPAVEndpointRoute
- (NSString *)routeName {
    NSString *name = %orig;
    return isJackName(name) ? EARPODS_NAME : name;
}
%end
%end

%group RouteIcon
%hook MPAVRoutingController
+ (UIImage *)_iconImageForRoute:(id)route {
    UIImage *image = %orig;
    return image && isJackRoute(route) ? earPodsImage(image, 0) : image;
}
%end
%end

%group CellRouteIcon
%hook MPAVRoutingTableViewCell
- (UIImage *)_iconImageForRoute:(id)route {
    UIImage *image = %orig;
    return image && isJackRoute(route) ? earPodsImage(image, 0) : image;
}
%end
%end

// Symbols used by the player. While the jack is in use, its headphones are the EarPods.
%group PlayerSymbol
%hook MRUAssetsProvider
+ (UIImage *)systemImageNamedNumberAware:(NSString *)name {
    UIImage *image = %orig;
    if (!image || ![name isEqual:@"headphones"]) return image;
    if (!jackName) syncJack();
    return jackName ? earPodsImage(image, 0) : image;
}
%end
%end

// Rows are reused and the title and the icon can come in any order.
%group ListCell
%hook MRURoutingTableViewCell

- (void)setTitle:(NSString *)title {
    BOOL jack = isJackName(title), before = objc_getAssociatedObject(self, &earPodsKey) != nil;
    objc_setAssociatedObject(self, &earPodsKey, jack ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig(jack ? EARPODS_NAME : title);
    UIImage *icon = objc_getAssociatedObject(self, &iconKey);
    if (jack != before && icon) [self setIconImage:icon];
}

- (void)setIconImage:(UIImage *)image {
    objc_setAssociatedObject(self, &iconKey, image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL jack = image && objc_getAssociatedObject(self, &earPodsKey);
    %orig(jack ? earPodsImage(image, 0) : image);
}

%end
%end

static BOOL has(const char *name, NSString *method, BOOL classMethod) {
    Class class = objc_getClass(name);
    if (class && classMethod) class = object_getClass(class);
    BOOL found = class && class_getInstanceMethod(class, NSSelectorFromString(method));
    LOG("routes: %{public}s %{public}@ %d", name, method, found);
    return found;
}

void hookRoutes(void) {
    // The subclasses go first: they may be using the method of MPAVRoute.
    if (has("MPAVOutputDeviceRoute", @"routeName", NO)) { %init(OutputRouteName); }
    if (has("MPAVEndpointRoute", @"routeName", NO)) { %init(EndpointRouteName); }
    if (has("MPAVRoute", @"routeName", NO)) { %init(RouteName); }
    if (has("MPAVRoutingController", @"_iconImageForRoute:", YES)) { %init(RouteIcon); }
    if (has("MPAVRoutingTableViewCell", @"_iconImageForRoute:", NO)) { %init(CellRouteIcon); }
    if (has("MRUAssetsProvider", @"systemImageNamedNumberAware:", YES)) { %init(PlayerSymbol); }
    if (has("MRURoutingTableViewCell", @"setTitle:", NO) &&
        has("MRURoutingTableViewCell", @"setIconImage:", NO)) { %init(ListCell); }
}
