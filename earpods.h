#pragma once
#import <UIKit/UIKit.h>

#define EARPODS_NAME @"EarPods"

// Whether sound goes out through the headphone jack. Only for the status bar.
extern BOOL jackInUse;

// Updates it, now and until the output settles.
void checkJack(void);

// Whether this output of the player is the headphone jack.
BOOL isJackRoute(id route);

// The same for an AVOutputDevice.
BOOL isJackOutputDevice(id device);

// The symbol, as large as `original`, or `side` points when there is none.
UIImage *earPodsImage(UIImage *original, CGFloat side);

void hookRoutes(void);

void hookStatusBar(void);
void refreshStatusBar(void);
