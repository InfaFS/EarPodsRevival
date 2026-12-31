#pragma once
#import <UIKit/UIKit.h>

#define EARPODS_NAME @"EarPods"

// Whether sound goes out through the headphone jack. Only for the status bar: it is known a
// moment after the change.
extern BOOL jackInUse;

// Whether this output of the player is the headphone jack.
BOOL isJackRoute(id route);

// The symbol, as large as `original`, or `side` points when there is none.
UIImage *earPodsImage(UIImage *original, CGFloat side);

void hookRoutes(void);

void hookStatusBar(void);
void refreshStatusBar(void);
