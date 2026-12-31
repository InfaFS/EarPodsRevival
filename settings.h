// The on/off switch, shared by the tweak and its Settings panel.
#pragma once
#import <Foundation/Foundation.h>
#import <rootless.h>

#define SETTINGS_PATH ROOT_PATH_NS(@"/var/mobile/Library/Preferences/io.github.infafs.earpodsrevival.plist")

// On unless the user turned it off.
static inline BOOL settingsEnabled(void) {
    id value = [NSDictionary dictionaryWithContentsOfFile:SETTINGS_PATH][@"Enabled"];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : YES;
}
