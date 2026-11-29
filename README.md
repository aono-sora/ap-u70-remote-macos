# AP-U70 Remote

> ## ⚠️ Unofficial and experimental
> - This is an **unofficial, third-party** tool. It is **not affiliated with, endorsed by, or supported by** the manufacturer of the amplifier.
> - It was built by **reverse-engineering** the USB protocol and is **work in progress and incomplete**. Many functions are untested.
> - It sends commands to real hardware, including **volume**. A wrong value can **damage your speakers or hearing**. **Use entirely at your own risk** (see [LICENSE](LICENSE): no warranty).
> - Tested only with **one unit, firmware V1.000fB202**, on macOS. It may not work, or may misbehave, with other units or firmware. **It is not guaranteed to work with every unit.**

A menu-bar app and command-line tool for macOS that control the **YAMAHA AP-U70** USB amplifier over USB (HID).
It also exposes settings that the unit's remote and front panel do not offer (for example, fine-grained EQ).

"YAMAHA" and "AP-U70" are trademarks of their respective owners. They are used here only to identify the compatible product.

## Status

| Feature | Status |
|---|---|
| Power on / standby | verified on one unit |
| Volume, mute (the slider sends every step while dragging) | verified |
| Left/right balance (-12 to +12) | verified by ear on one unit |
| Input switching: USB, PC-DG, PC-AN, AUX1-DG, AUX1-AN, AUX2 | switching verified; **audio from each input not verified** |
| Maximum-volume setting (the unit caps at 90%) | verified |
| 7-band EQ (±6 dB), flat | verified |
| 3 user EQ presets (stored in the app) | available (separate from the unit's own presets) |
| DSP program select / off (HALL, JAZZ, CHURCH, GAME, MOVIE, LIVE, VDD) | verified (program names, switching, audible effect) |
| Liveness | verified (including the audible effect) |
| Other DSP parameters, the unit's built-in EQ presets, D-RANGE | **not implemented** |
| Notifications from the unit's dial and buttons | verified |

## User EQ presets

- Save: press "登録" (register), then one of "プリセット1"–"プリセット3" (preset 1–3) to store the current slider values.
- Recall: press a saved preset to show its values and send them to the unit.
- Presets are stored in the app and are not synced with the unit.

## Safety design

- Volume sent from the app is limited to the smaller of: a limit derived from the unit's maximum-volume setting, and an in-app safety limit (default 60, adjustable, at most 72).
- Raising the maximum volume needs a confirmation dialog in the app, and `--yes --allow-raise` in the CLI.
- The CLI only prints the bytes it would send unless you pass `--yes`.
- Out-of-range values (EQ beyond ±6 dB, volume outside 0–79) are rejected when the frame is built.
- These checks reduce risk but do not remove it. **Keep the volume low when trying anything new.**

## Download (prebuilt app)

The zip on the [Releases](https://github.com/aono-sora/ap-u70-remote-macos/releases) page contains a prebuilt app. You do not need Xcode just to use it.

> **This app is not notarized by Apple.** It is only ad-hoc signed: the developer is not verified and Apple has not scanned it for malware. You must explicitly allow it on first launch. Use it only if you are comfortable with that; otherwise read the source and build it yourself.

### First launch (macOS 15 or later)

1. Unzip and move `AP-U70 Remote.app` to the Applications folder.
2. Open the app. A warning says Apple cannot check it; press "Done" (not "Move to Trash").
3. Open System Settings → Privacy & Security, scroll down and click "Open Anyway". The button is available for about an hour after you try to open the app.
4. Confirm with "Open Anyway" or "Open", and enter your login password if asked.

Reference: [Apple Support, "Safely open apps on your Mac"](https://support.apple.com/en-us/102445). Wording may differ between macOS versions. On macOS 14 or earlier, right-click the app → Open (not tested by the author).

### Input Monitoring

To talk to the unit, turn on `AP-U70 Remote` in System Settings → Privacy & Security → Input Monitoring, then quit and reopen the app.

### After updating to a new version

You may have to allow the app again. If Input Monitoring is on but the unit is not detected, remove `AP-U70 Remote` from the list with "−" and add it again.

## Requirements

- macOS 13 or later, a USB connection to the unit.
- To build from source: Xcode (the Command Line Tools alone cannot build the SwiftUI app).
- Tested on macOS 27 on Apple silicon. The prebuilt app also contains Intel code, but Intel Macs and macOS 26 or earlier are untested.
- The first launch asks for **Input Monitoring** permission (System Settings → Privacy & Security). Without it the unit is not detected.

## Build

```bash
./make_app.sh                    # creates build/AP-U70 Remote.app (ad-hoc signed)
open "build/AP-U70 Remote.app"
swift run APU70SelfTest          # protocol-layer self-check against recorded byte vectors
swift run apu70ctl status        # command-line tool
```

An app you build on your own Mac opens directly. If you copy it to another Mac, follow "First launch" above. The app lives in the menu bar (no Dock icon). After rebuilding, you may have to allow Input Monitoring again.

## Known issues

- In the author's setup, a USB cable once prevented the connection. If the unit is not detected, try another cable.
- Power-cycling the unit sometimes resets settings (maximum volume, EQ, volume); the conditions are not understood. The app re-reads all values after power-on.
- With fast dial turns on the unit, some notifications may be missed. Use "再取得" (refresh) to resync.
- Only one unit is supported (the first one found).
- The UI is in Japanese.
- The app appends a diagnostic log (connection events and raw frames) to `~/Library/Logs/AP-U70-Remote.log`.

## Protocol notes

See [docs/PROTOCOL.md](docs/PROTOCOL.md) (in Japanese). Entries are marked ◎ verified on hardware, ○ inferred, × unverified. They are unofficial findings and may contain errors.

## Third-party material

This repository contains **only original source code and documentation**. It does **not** include any file, code, text, image, or binary provided by the manufacturer of the amplifier, such as its SDK, sample code, libraries (DLLs), the Windows application, help files, or manuals.

The protocol notes in [docs/PROTOCOL.md](docs/PROTOCOL.md) were written independently, based on observation of the unit's USB communication and on interoperability analysis. They are provided for interoperability with hardware the user owns. Function identifiers and values are described as facts about the interface, not as a reproduction of any vendor document.

If you are a rights holder and believe something here should not be published, please open an issue.

## Author

Created by あおのそら (@aono_sora).

This tool was built with Claude Code (Anthropic's AI coding tool).

## License

MIT. See [LICENSE](LICENSE).
