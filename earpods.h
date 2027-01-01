#pragma once
#import <UIKit/UIKit.h>

#define EARPODS_NAME @"EarPods"

// Whether sound goes out through the headphone jack. Only for the status bar.
extern BOOL jackInUse;

// Updates it and the text of Control Center, now and until the output settles.
void checkJack(void);

// Whether this output of the player is the headphone jack.
BOOL isJackRoute(id route);

// The same for an AVOutputDevice.
BOOL isJackOutputDevice(id device);

// The symbol, as large as `original`, or `side` points when there is none.
UIImage *earPodsImage(UIImage *original, CGFloat side);

// Type and subtype of an output, for the report.
NSString *describeRoute(id route);

void hookRoutes(void);

void hookStatusBar(void);
void refreshStatusBar(void);
NSString *describeStatusBars(void);

void hookControlCenter(void);

// Whether something is plugged into the jack, even if sound goes out elsewhere. Nil if unknown.
// It may ask another process, so never from the main thread.
NSNumber *readPlug(void);

// Shows the text in Control Center, if it is open and this changed. Main thread only.
void plugChecked(NSNumber *plug);
NSString *describePlug(void);
