// EarPods icon in the status bar and in Control Center, while sound goes out through the jack.
// It uses the place iOS keeps for Bluetooth headphones, so iOS decides where it goes in each
// style of status bar.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "earpods.h"
#import "log.h"

@interface _UIStatusBarDataEntry : NSObject
@property (getter=isEnabled, nonatomic) BOOL enabled;
+ (instancetype)entry;
+ (instancetype)disabledEntry;
@end

@interface _UIStatusBarDataBluetoothEntry : _UIStatusBarDataEntry
@property (nonatomic) NSInteger state;
@end

// An update: the entries that are nil do not change.
@interface _UIStatusBarData : NSObject <NSCopying>
@property (nonatomic, copy) _UIStatusBarDataBluetoothEntry *bluetoothEntry;
@end

@interface _UIStatusBar : UIView
- (void)updateWithData:(_UIStatusBarData *)data;
@end

static NSHashTable<_UIStatusBar *> *bars;
static char realEntryKey; // What iOS last asked for in each bar, to restore it.
static NSInteger connectedState = 2;

static _UIStatusBarDataBluetoothEntry *jackEntry(void) {
    _UIStatusBarDataBluetoothEntry *entry = [%c(_UIStatusBarDataBluetoothEntry) entry];
    entry.enabled = YES;
    entry.state = connectedState;
    return entry;
}

%group StatusBar

%hook _UIStatusBar

- (void)updateWithData:(_UIStatusBarData *)data {
    [bars addObject:self];
    _UIStatusBarDataBluetoothEntry *real = data.bluetoothEntry;
    // A new bar may not get this entry at first.
    if (!real && jackInUse && !objc_getAssociatedObject(self, &realEntryKey))
        real = [%c(_UIStatusBarDataBluetoothEntry) disabledEntry];
    if (real) {
        if (real.enabled) connectedState = real.state;
        objc_setAssociatedObject(self, &realEntryKey, real, OBJC_ASSOCIATION_COPY_NONATOMIC);
        if (jackInUse) {
            data = [data copy];
            data.bluetoothEntry = jackEntry();
        }
    }
    %orig(data);
}

%end

%hook _UIStatusBarBluetoothItem

- (UIImage *)imageForUpdate:(id)update {
    UIImage *original = %orig;
    return jackInUse ? earPodsImage(original, 13) : original;
}

%end
%end

static BOOL has(Class class, SEL method) {
    if (class && class_getInstanceMethod(class, method)) return YES;
    LOG("status bar: this iOS is different, no icon: %{public}s", sel_getName(method));
    return NO;
}

// Only sets up the hooks, so it can run before SpringBoard has started.
void hookStatusBar(void) {
    Class entry = %c(_UIStatusBarDataBluetoothEntry), data = %c(_UIStatusBarData);
    if (!has(%c(_UIStatusBar), @selector(updateWithData:)) ||
        !has(%c(_UIStatusBarBluetoothItem), @selector(imageForUpdate:)) ||
        !has(data, @selector(bluetoothEntry)) || !has(data, @selector(setBluetoothEntry:)) ||
        !has(data, @selector(copyWithZone:)) ||
        !has(entry, @selector(setEnabled:)) || !has(entry, @selector(setState:)) ||
        !has(object_getClass(entry), @selector(entry)) ||
        !has(object_getClass(entry), @selector(disabledEntry))) return;
    bars = [NSHashTable weakObjectsHashTable];
    %init(StatusBar);
}

// The hook above decides what to show.
void refreshStatusBar(void) {
    for (_UIStatusBar *bar in bars.allObjects) {
        _UIStatusBarData *data = [%c(_UIStatusBarData) new];
        data.bluetoothEntry = objc_getAssociatedObject(bar, &realEntryKey)
            ?: [%c(_UIStatusBarDataBluetoothEntry) disabledEntry];
        [bar updateWithData:data];
    }
}
