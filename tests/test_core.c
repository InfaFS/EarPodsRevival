// Unit tests for core.h. Self-contained: run with `make -C tests`.
#include <stdio.h>
#include <string.h>
#include "../core.h"

static int failures;
#define CHECK(c) do { if (!(c)) { failures++; printf("  %s:%d: %s\n", __FILE__, __LINE__, #c); } } while (0)

static void acceptsOnlyTheJack(void) {
    for (long type = -1; type <= 10; type++) {
        int wireless = type == 1 || type == 2 || type == 3; // AirPlay, Bluetooth, CarPlay
        for (long subtype = -1; subtype <= 20; subtype++) {
            int headphones = subtype == 2 || subtype == 3;
            CHECK(ep_isJack(type, subtype) == (!wireless && headphones));
        }
    }
}

static void countsTypesLikeAVFoundation(void) {
    for (long type = 0; type <= 10; type++)
        for (long subtype = 0; subtype <= 20; subtype++)
            CHECK(ep_isJackAV(type - 1, subtype) == ep_isJack(type, subtype));
}

// Values seen in reports from an iPhone 6s with iOS 15.8.8.
static void knowsTheOutputsOfTheReports(void) {
    CHECK(ep_isJackAV(4, 2));
    CHECK(ep_isJack(5, 2));
    CHECK(!ep_isJackAV(3, 1)); // speaker
    CHECK(!ep_isJack(4, 1));
}

static int read(ep_output *output, int jack, int plug) {
    return ep_apply(output, ep_newCheck(output), jack, plug);
}

static void startsSilently(void) {
    ep_output plugged = EP_OUTPUT_START, empty = EP_OUTPUT_START;
    CHECK(read(&plugged, 1, 1) == EP_JACK_CHANGED);
    CHECK(plugged.jack == 1 && plugged.plug == 1);
    CHECK(read(&empty, 0, 0) == 0);
    CHECK(empty.jack == 0 && empty.plug == 0);
    CHECK(read(&empty, 1, 1) == (EP_JACK_CHANGED | EP_PLUG_CHANGED));
}

static void announcesEachChangeOnce(void) {
    ep_output output = EP_OUTPUT_START;
    read(&output, 0, 0);
    for (int i = 0; i < 3; i++) {
        for (int on = 1; on >= 0; on--) {
            unsigned long check = ep_newCheck(&output); // reads three times, as the tweak does
            CHECK(ep_apply(&output, check, on, on) == (EP_JACK_CHANGED | EP_PLUG_CHANGED));
            CHECK(ep_apply(&output, check, on, on) == 0);
            CHECK(ep_apply(&output, check, on, on) == 0);
        }
    }
}

static void noticesWhatSettlesLater(void) {
    ep_output output = EP_OUTPUT_START;
    read(&output, 0, 0);
    unsigned long check = ep_newCheck(&output);
    CHECK(ep_apply(&output, check, 0, 1) == EP_PLUG_CHANGED);
    CHECK(ep_apply(&output, check, 1, 1) == EP_JACK_CHANGED);
}

static void separatesThePlugFromTheSound(void) {
    ep_output output = EP_OUTPUT_START;
    read(&output, 1, 1);
    CHECK(read(&output, 0, 1) == EP_JACK_CHANGED); // sound moves to Bluetooth
    CHECK(read(&output, 0, 0) == EP_PLUG_CHANGED); // unplugged meanwhile
    CHECK(read(&output, 0, 1) == EP_PLUG_CHANGED);
    CHECK(read(&output, 1, 1) == EP_JACK_CHANGED); // and back
}

static void keepsThePlugWhenUnknown(void) {
    ep_output output = EP_OUTPUT_START;
    CHECK(read(&output, 1, EP_UNKNOWN) == EP_JACK_CHANGED);
    CHECK(output.plug == EP_UNKNOWN);
    CHECK(read(&output, 1, 1) == 0);               // first time known
    CHECK(read(&output, 1, EP_UNKNOWN) == 0);
    CHECK(output.plug == 1);
    CHECK(read(&output, 1, 1) == 0);
    CHECK(read(&output, 1, 0) == EP_PLUG_CHANGED);
}

static void ignoresOldChecks(void) {
    ep_output output = EP_OUTPUT_START;
    read(&output, 0, 0);
    unsigned long old = ep_newCheck(&output), latest = ep_newCheck(&output);
    CHECK(old != latest);
    CHECK(ep_apply(&output, old, 1, 1) == 0);
    CHECK(output.jack == 0 && output.plug == 0);
    CHECK(ep_apply(&output, latest, 1, 1) == (EP_JACK_CHANGED | EP_PLUG_CHANGED));
    CHECK(ep_apply(&output, old, 0, 0) == 0);
    CHECK(output.jack == 1 && output.plug == 1);
}

static void namesTheStateOfThePlug(void) {
    CHECK(strcmp(ep_plugText(1), "Connected") == 0);
    CHECK(strcmp(ep_plugText(0), "Disconnected") == 0);
}

static void scalesTheSymbol(void) {
    CHECK(ep_symbolSize(24, 30, 30) == 24);
    CHECK(ep_symbolSize(24, 30, 15) == 12);
    CHECK(ep_symbolSize(24, 12, 24) == 48);
    CHECK(ep_symbolSize(24, 30, 0) == 24);   // no size asked for
    CHECK(ep_symbolSize(24, 0, 30) == 24);   // the symbol does not exist
    CHECK(ep_symbolSize(24, -1, 30) == 24);
    CHECK(ep_symbolSize(24, 30, -1) == 24);
}

int main(void) {
    static const struct { const char *name; void (*run)(void); } tests[] = {
#define TEST(name) {#name, name}
        TEST(acceptsOnlyTheJack),
        TEST(countsTypesLikeAVFoundation),
        TEST(knowsTheOutputsOfTheReports),
        TEST(startsSilently),
        TEST(announcesEachChangeOnce),
        TEST(noticesWhatSettlesLater),
        TEST(separatesThePlugFromTheSound),
        TEST(keepsThePlugWhenUnknown),
        TEST(ignoresOldChecks),
        TEST(namesTheStateOfThePlug),
        TEST(scalesTheSymbol),
    };
    for (size_t i = 0; i < sizeof tests / sizeof *tests; i++) {
        int before = failures;
        tests[i].run();
        printf("%s %s\n", failures == before ? "ok  " : "FAIL", tests[i].name);
    }
    return failures != 0;
}
