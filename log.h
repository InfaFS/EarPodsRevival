#pragma once
#import <os/log.h>

#define LOG(fmt, ...) os_log(OS_LOG_DEFAULT, "[EarPodsRevival] " fmt, ##__VA_ARGS__)
