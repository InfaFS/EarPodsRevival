#pragma once
#import <UIKit/UIKit.h>

#define EARPODS_NAME @"EarPods"

// The name iOS gives to the headphone jack while sound goes out through it; nil otherwise.
extern NSString *jackName;

// The symbol, as large as `original`, or `side` points when there is none.
UIImage *earPodsImage(UIImage *original, CGFloat side);

void hookRoutes(void);

void hookStatusBar(void);
void refreshStatusBar(void);
