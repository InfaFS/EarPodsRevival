#pragma once
#import <UIKit/UIKit.h>

#define EARPODS_NAME @"EarPods"

// The name iOS gives to the headphone jack while sound goes out through it; nil otherwise.
extern NSString *jackName;

// The same name, known even when nothing is connected.
extern NSString *knownJackName;

// Asks iOS now, if it was not asked a moment ago. Used when something is about to be drawn,
// because the interface can find out about a change before this tweak does.
void syncJack(void);

// The symbol, as large as `original`, or `side` points when there is none.
UIImage *earPodsImage(UIImage *original, CGFloat side);

void hookRoutes(void);

void hookStatusBar(void);
void refreshStatusBar(void);
