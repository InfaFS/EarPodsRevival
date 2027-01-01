# EarPodsRevival

A jailbreak tweak that shows wired headphones as EarPods on iOS 15, with their name and
Apple's own symbol, instead of the generic “Headphones”.

## Features
- Name and symbol in the bar of the volume buttons
- Name and symbol in the Control Center volume, also when expanded
- Name and symbol in the AirPlay button and in its list of outputs, in Control Center, the lock
  screen, Apple Music and Podcasts
- Icon in the status bar or in Control Center, wherever iOS shows the one of Bluetooth
  headphones
- A short text in Control Center, while it is open, when they are connected or disconnected
- A panel in Settings lets you turn the tweak on or off and respring; close Apple Music and
  Podcasts too, so they pick up the change

AirPods, other Bluetooth headphones and the speaker stay the same.

### Limitations
- The headphone jack is analog and does not say what is connected, so anything plugged into
  it is shown as EarPods.
- Apps that draw their own list of outputs may still say “Headphones”.

## Compatibility
| | |
|---|---|
| iOS | 15 (tested on 15.8.8) |
| Device | arm64 (tested on iPhone 6s); arm64e is not supported |
| Jailbreak | Rootless (tested on Dopamine with ElleKit) |

If the tweak does not find the system classes it expects, it changes nothing there.

## Recovery
- **Something is not working right:** turn EarPodsRevival off in Settings and respring.
- **An icon is wrong:** use “Share report” in Settings while it is still wrong. The report has no
  names of devices.
- **SpringBoard keeps crashing:** uninstall EarPodsRevival from Sileo.
- **You cannot uninstall it:** reboot (the device starts unjailbroken), disable tweak
  injection in Dopamine, jailbreak again and uninstall.

## Tests
`make -C tests` tests the logic that does not depend on iOS. It only needs `make` and a C compiler.

## License
[MIT](LICENSE).

Not affiliated with Apple. EarPods is a trademark of Apple Inc.
