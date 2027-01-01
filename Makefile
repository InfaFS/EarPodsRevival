export THEOS_PACKAGE_SCHEME = rootless
TARGET := iphone:clang:latest:15.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = EarPodsRevival
EarPodsRevival_FILES = Tweak.x Routes.x StatusBar.x ControlCenter.x Report.m
EarPodsRevival_CFLAGS = -fobjc-arc
EarPodsRevival_FRAMEWORKS = UIKit AVFoundation

include $(THEOS_MAKE_PATH)/tweak.mk

BUNDLE_NAME = EarPodsRevivalSettings
EarPodsRevivalSettings_FILES = Settings/EPRRootListController.m
EarPodsRevivalSettings_CFLAGS = -fobjc-arc
EarPodsRevivalSettings_RESOURCE_DIRS = Settings/Resources
EarPodsRevivalSettings_FRAMEWORKS = UIKit
EarPodsRevivalSettings_PRIVATE_FRAMEWORKS = Preferences
EarPodsRevivalSettings_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
