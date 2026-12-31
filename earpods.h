#pragma once
#import <UIKit/UIKit.h>

#define EARPODS_NAME @"EarPods"

// The name iOS gives to the headphone jack while sound goes out through it; nil otherwise.
extern NSString *jackName;

// The symbol, as large as `original` when there is one.
UIImage *earPodsImage(UIImage *original);

void hookRoutes(void);
