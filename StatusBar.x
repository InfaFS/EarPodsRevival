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
@property (nonatomic, copy) _UIStatusBarDataEntry *batteryEntry;
@end

// An update: the entries that are nil do not change.
@interface _UIStatusBarData : NSObject <NSCopying>
@property (nonatomic, copy) _UIStatusBarDataBluetoothEntry *bluetoothEntry;
@end

@interface _UIStatusBar : UIView
- (void)updateWithData:(_UIStatusBarData *)data;
@end

@interface _UIStatusBarDisplayItem : NSObject
- (id)identifier;
@end

@interface _UIStatusBarBluetoothItem : NSObject
+ (id)defaultDisplayIdentifier;
- (UIImageView *)imageView;
- (UIImage *)imageForUpdate:(id)update;
@end

static NSHashTable<_UIStatusBar *> *bars;
static BOOL clearing;
static char realEntryKey; // What iOS last asked for in each bar, to restore it.

// iOS only shows the headphones in this state. Bluetooth ones that are connected but not
// playing have another, so theirs is never copied.
static const NSInteger stateInUse = 2;

static _UIStatusBarDataBluetoothEntry *jackEntry(_UIStatusBarDataBluetoothEntry *real) {
    _UIStatusBarDataBluetoothEntry *entry = [%c(_UIStatusBarDataBluetoothEntry) entry];
    entry.enabled = YES;
    entry.state = stateInUse;
    // Always different from the real one: iOS does not draw the icon again if they are equal.
    if (!real.batteryEntry) entry.batteryEntry = [%c(_UIStatusBarDataBatteryEntry) disabledEntry];
    return entry;
}

%group StatusBar

%hook _UIStatusBar

- (void)updateWithData:(_UIStatusBarData *)data {
    if (clearing) return %orig;
    [bars addObject:self];
    _UIStatusBarDataBluetoothEntry *real = data.bluetoothEntry;
    // A new bar may not get this entry at first.
    if (!real && jackInUse && !objc_getAssociatedObject(self, &realEntryKey))
        real = [%c(_UIStatusBarDataBluetoothEntry) disabledEntry];
    if (real) {
        // Bluetooth headphones were connected, taken off or disconnected: the output may change.
        if (![real isEqual:objc_getAssociatedObject(self, &realEntryKey)]) checkJack();
        objc_setAssociatedObject(self, &realEntryKey, real, OBJC_ASSOCIATION_COPY_NONATOMIC);
        if (jackInUse) {
            data = [data copy];
            data.bluetoothEntry = jackEntry(real);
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

// iOS hides the icon of headphones that are connected but not playing, and can show it again
// with the old image. This sets the right one every time.
- (id)applyUpdate:(id)update toDisplayItem:(_UIStatusBarDisplayItem *)item {
    id animation = %orig;
    if ([item.identifier isEqual:[[self class] defaultDisplayIdentifier]]) {
        UIImage *image = [self imageForUpdate:update];
        if (image && self.imageView.image != image) self.imageView.image = image;
    }
    return animation;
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
        !has(%c(_UIStatusBarBluetoothItem), @selector(applyUpdate:toDisplayItem:)) ||
        !has(%c(_UIStatusBarBluetoothItem), @selector(imageView)) ||
        !has(object_getClass(%c(_UIStatusBarBluetoothItem)), @selector(defaultDisplayIdentifier)) ||
        !has(%c(_UIStatusBarDisplayItem), @selector(identifier)) ||
        !has(data, @selector(bluetoothEntry)) || !has(data, @selector(setBluetoothEntry:)) ||
        !has(data, @selector(copyWithZone:)) ||
        !has(entry, @selector(setEnabled:)) || !has(entry, @selector(setState:)) ||
        !has(entry, @selector(batteryEntry)) || !has(entry, @selector(setBatteryEntry:)) ||
        !has(object_getClass(%c(_UIStatusBarDataBatteryEntry)), @selector(disabledEntry)) ||
        !has(object_getClass(entry), @selector(entry)) ||
        !has(object_getClass(entry), @selector(disabledEntry))) return;
    bars = [NSHashTable weakObjectsHashTable];
    %init(StatusBar);
}

static void updateBar(_UIStatusBar *bar, _UIStatusBarDataBluetoothEntry *entry) {
    _UIStatusBarData *data = [%c(_UIStatusBarData) new];
    data.bluetoothEntry = entry;
    [bar updateWithData:data];
}

// Takes the icon out and puts it back: while it stays, iOS can keep the old image. The hook
// above decides what to show.
void refreshStatusBar(void) {
    [UIView performWithoutAnimation:^{
        for (_UIStatusBar *bar in bars.allObjects) {
            clearing = YES;
            updateBar(bar, [%c(_UIStatusBarDataBluetoothEntry) disabledEntry]);
            clearing = NO;
            updateBar(bar, objc_getAssociatedObject(bar, &realEntryKey)
                ?: [%c(_UIStatusBarDataBluetoothEntry) disabledEntry]);
        }
    }];
}
