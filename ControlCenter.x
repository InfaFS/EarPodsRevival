// Short text at the top of Control Center when something is plugged into the headphone jack or taken
// out, like the one of the orientation lock. iOS draws it, as it does for its own modules.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "core.h"
#import "earpods.h"
#import "log.h"
#import "report.h"

@interface AVSystemController : NSObject
+ (instancetype)sharedAVSystemController;
- (id)attributeForKey:(NSString *)key;
@end

@interface SBControlCenterController : NSObject
+ (instancetype)sharedInstance;
- (BOOL)isVisible;
@end

@interface CCUIStatusUpdate : NSObject
+ (instancetype)statusUpdateWithMessage:(NSString *)message type:(NSUInteger)type;
@end

@interface CCUIContentModuleContext : NSObject
- (instancetype)initWithModuleIdentifier:(NSString *)identifier;
@end

@interface CCUIModularControlCenterOverlayViewController : UIViewController
- (void)contentModuleContext:(CCUIContentModuleContext *)context enqueueStatusUpdate:(CCUIStatusUpdate *)update;
@end

static __weak CCUIModularControlCenterOverlayViewController *controlCenter;

%group ControlCenter
%hook CCUIModularControlCenterOverlayViewController

- (void)viewDidLoad {
    %orig;
    controlCenter = self;
}

%end
%end

static BOOL has(Class class, SEL method) {
    if (class && class_getInstanceMethod(class, method)) return YES;
    LOG("control center: this iOS is different, no text: %{public}s", sel_getName(method));
    return NO;
}

// Only sets up the hooks, so it can run before SpringBoard has started.
void hookControlCenter(void) {
    Class overlay = %c(CCUIModularControlCenterOverlayViewController);
    if (!has(overlay, @selector(viewDidLoad)) ||
        !has(overlay, @selector(contentModuleContext:enqueueStatusUpdate:)) ||
        !has(%c(CCUIContentModuleContext), @selector(initWithModuleIdentifier:)) ||
        !has(object_getClass(%c(CCUIStatusUpdate)), @selector(statusUpdateWithMessage:type:)) ||
        !has(object_getClass(%c(SBControlCenterController)), @selector(sharedInstance)) ||
        !has(%c(SBControlCenterController), @selector(isVisible))) return;
    %init(ControlCenter);
}

int readPlug(void) {
    Class class = %c(AVSystemController);
    if (![class respondsToSelector:@selector(sharedAVSystemController)]) return EP_UNKNOWN;
    AVSystemController *system = [class sharedAVSystemController];
    if (![system respondsToSelector:@selector(attributeForKey:)]) return EP_UNKNOWN;
    id value = [system attributeForKey:@"AVSystemController_HeadphoneJackIsConnectedAttribute"];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : EP_UNKNOWN;
}

void showPlug(BOOL plug) {
    // The hook is only there if everything used below exists. With Control Center closed, the
    // text could wait and come out when it is opened.
    CCUIModularControlCenterOverlayViewController *controller = controlCenter;
    BOOL visible = controller && [[%c(SBControlCenterController) sharedInstance] isVisible];
    note(@"plug: %d, control center loaded %d visible %d", plug, controller != nil, visible);
    if (!visible) return;
    NSString *message = [NSString stringWithFormat:@"%@: %s", EARPODS_NAME, ep_plugText(plug)];
    [controller contentModuleContext:[[%c(CCUIContentModuleContext) alloc]
                                         initWithModuleIdentifier:@"io.github.infafs.earpodsrevival"]
                 enqueueStatusUpdate:[%c(CCUIStatusUpdate) statusUpdateWithMessage:message type:0]];
}
