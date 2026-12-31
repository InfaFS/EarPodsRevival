// A record of the last changes of output, to find out why an icon is wrong. It is kept in
// memory and only written when it is asked for in Settings. It never has names of devices.
#pragma once
#import <Foundation/Foundation.h>
#import <rootless.h>

#define REPORT_PATH ROOT_PATH_NS(@"/var/mobile/Library/Preferences/EarPodsRevival-report.txt")
#define REPORT_REQUEST "io.github.infafs.earpodsrevival.report"

void note(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

// Waits for the request of the Settings panel. `now` describes the current state.
void startReport(NSString *(^now)(void));
