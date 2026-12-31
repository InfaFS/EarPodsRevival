// Name and symbol of the headphone jack in everything that plays: the AirPlay button, the
// list of outputs (which apps show through MusicUIService) and Apple Music. Each output says what it is, so nothing here
// depends on when iOS draws it. Every place is optional: the missing ones are left alone.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "earpods.h"
#import "log.h"

@interface MRAVOutputDevice : NSObject
+ (NSString *)localDeviceLocalizedName;
- (unsigned int)deviceType;
- (unsigned int)deviceSubtype;
@end

@interface MRAVDistantEndpoint : NSObject
- (NSArray *)outputDevices;
@end

@interface MPAVOutputDeviceRoute : NSObject
- (void *)logicalLeaderOutputDevice;
@end

@interface AVOutputDevice : NSObject
- (NSInteger)deviceType;
- (NSInteger)deviceSubType;
@end

// Values of MediaRemote in iOS 15.
enum { TypeAirPlay = 1, TypeBluetooth = 2, TypeCarPlay = 3 };
enum { SubtypeHeadphones = 2, SubtypeHeadset = 3 };

static BOOL isJackDevice(id device) {
    if (![device respondsToSelector:@selector(deviceType)] ||
        ![device respondsToSelector:@selector(deviceSubtype)]) return NO;
    unsigned int type = [(MRAVOutputDevice *)device deviceType], subtype = [device deviceSubtype];
    if (type == TypeAirPlay || type == TypeBluetooth || type == TypeCarPlay) return NO;
    return subtype == SubtypeHeadphones || subtype == SubtypeHeadset;
}

// AVFoundation counts the types from 0, one less than MediaRemote. The subtypes are the same.
BOOL isJackOutputDevice(id device) {
    if (![device respondsToSelector:@selector(deviceSubType)]) return NO;
    NSInteger type = [(AVOutputDevice *)device deviceType] + 1, subtype = [device deviceSubType];
    if (type == TypeAirPlay || type == TypeBluetooth || type == TypeCarPlay) return NO;
    return subtype == SubtypeHeadphones || subtype == SubtypeHeadset;
}

NSString *describeRoute(id route) {
    if (![route respondsToSelector:@selector(logicalLeaderOutputDevice)]) return @"none";
    id device = (__bridge id)[route logicalLeaderOutputDevice];
    if (![device respondsToSelector:@selector(deviceSubtype)]) return @"no device";
    return [NSString stringWithFormat:@"%u/%u", [(MRAVOutputDevice *)device deviceType], [device deviceSubtype]];
}

BOOL isJackRoute(id route) {
    if (![route respondsToSelector:@selector(logicalLeaderOutputDevice)]) return NO;
    return isJackDevice((__bridge id)[route logicalLeaderOutputDevice]);
}

%group LocalDevice
%hook MRAVConcreteOutputDevice
- (NSString *)name {
    NSString *name = %orig;
    return name && isJackDevice(self) ? EARPODS_NAME : name;
}
%end
%end

// The same output, described by another process.
%group DistantDevice
%hook MRAVDistantOutputDevice
- (NSString *)name {
    NSString *name = %orig;
    return name && isJackDevice(self) ? EARPODS_NAME : name;
}
%end
%end

%group DistantEndpoint
%hook MRAVDistantEndpoint
- (NSString *)localizedName {
    NSString *name = %orig;
    NSArray *devices = [self outputDevices];
    if (!name || devices.count != 1 || !isJackDevice(devices[0])) return name;
    // Some places want the name of the iPhone and not the one of the output.
    return [name isEqual:[%c(MRAVOutputDevice) localDeviceLocalizedName]] ? name : EARPODS_NAME;
}
%end
%end

%group RouteName
%hook MPAVOutputDeviceRoute
- (NSString *)routeName {
    return isJackRoute(self) ? EARPODS_NAME : %orig;
}
%end
%end

// iOS turns this name into the image, with the size that each place needs.
%group RouteSymbol
%hook MPAVRoutingController
+ (NSString *)_iconNameForRoute:(id)route isSymbol:(BOOL)symbol {
    return symbol && isJackRoute(route) ? @"earpods" : %orig;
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

// Only sets up the hooks, so it can run before the app has started.
void hookRoutes(void) {
    if (has("MRAVConcreteOutputDevice", @"name", NO)) { %init(LocalDevice); }
    if (has("MRAVDistantOutputDevice", @"name", NO)) { %init(DistantDevice); }
    if (has("MRAVDistantEndpoint", @"localizedName", NO) &&
        has("MRAVDistantEndpoint", @"outputDevices", NO) &&
        has("MRAVOutputDevice", @"localDeviceLocalizedName", YES)) { %init(DistantEndpoint); }
    if (has("MPAVOutputDeviceRoute", @"routeName", NO)) { %init(RouteName); }
    if (has("MPAVRoutingController", @"_iconNameForRoute:isSymbol:", YES)) { %init(RouteSymbol); }
}
