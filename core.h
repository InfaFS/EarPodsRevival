// Logic with no iOS dependencies, so it can be tested on the PC (tests/).
#pragma once

// Types and subtypes of an output, as MediaRemote counts them in iOS 15.
enum { EP_AIRPLAY = 1, EP_BLUETOOTH = 2, EP_CARPLAY = 3 };
enum { EP_HEADPHONES = 2, EP_HEADSET = 3 };

// Whether an output is the headphone jack.
static inline int ep_isJack(long type, long subtype) {
    if (type == EP_AIRPLAY || type == EP_BLUETOOTH || type == EP_CARPLAY) return 0;
    return subtype == EP_HEADPHONES || subtype == EP_HEADSET;
}

// The same for AVFoundation, which counts the types from 0, one less. The subtypes are the same.
static inline int ep_isJackAV(long type, long subtype) {
    return ep_isJack(type + 1, subtype);
}

// What is known about the output. Start it with EP_OUTPUT_START.
#define EP_UNKNOWN (-1)
#define EP_OUTPUT_START {0, 0, EP_UNKNOWN}
typedef struct {
    unsigned long check; // The last one that started.
    int jack;            // Whether sound goes out through the jack.
    int plug;            // Whether something is plugged into it, or EP_UNKNOWN.
} ep_output;

enum { EP_JACK_CHANGED = 1, EP_PLUG_CHANGED = 2 };

// Starts a check, which makes the previous ones old.
static inline unsigned long ep_newCheck(ep_output *output) {
    return ++output->check;
}

// Saves what a check has read and returns what changed. Old checks are ignored. The first time
// that the plug is known is not a change: it may have been there since before.
static inline int ep_apply(ep_output *output, unsigned long check, int jack, int plug) {
    if (check != output->check) return 0;
    int changes = 0;
    if (plug != EP_UNKNOWN && plug != output->plug) {
        if (output->plug != EP_UNKNOWN) changes |= EP_PLUG_CHANGED;
        output->plug = plug;
    }
    if (jack != output->jack) {
        output->jack = jack;
        changes |= EP_JACK_CHANGED;
    }
    return changes;
}

static inline const char *ep_plugText(int plug) {
    return plug ? "Connected" : "Disconnected";
}

// Point size that makes a symbol measure `target`, if with `points` it measures `current`.
static inline double ep_symbolSize(double points, double current, double target) {
    return current > 0 && target > 0 ? points * target / current : points;
}
