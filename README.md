# Mac Power Utils

A small macOS menu bar app for settings that usually take a trip to System Settings.

> The name and icon are placeholders and will change. This is a personal project, so there are no prebuilt downloads. Build it from source with the steps below.

## Features

- **Auto-hide Dock:** turn Dock auto-hide on or off instantly.
- **Sound output:** choose the output device.
- **Sound input:** choose the input device.
- **Launch at login:** off until you turn it on.

The device lists update when you plug in or remove a device, or when you change a device elsewhere in macOS. The app lives only in the menu bar and has no Dock icon. It needs no special permissions and makes no network requests.

## Requirements

- macOS 14 or later (tested on macOS 27.3, Apple silicon)
- Xcode 26 or later to build

## Install

```bash
git clone https://github.com/akhil-code/mac-utils.git
cd mac-utils
./scripts/install.sh
```

The script builds the Release version, copies it to `/Applications` (replacing any earlier copy) and opens it. Click the switches icon in the menu bar to open the panel.

The app is signed to run locally, so no Apple Developer account is needed.

### Uninstall

Turn off **Launch at login**, click **Quit**, then delete `/Applications/Mac Power Utils.app`.

## Develop

Open `MacPowerUtils.xcodeproj` in Xcode and run the `MacPowerUtils` scheme.

```
MacPowerUtils/
  MacPowerUtilsApp.swift   App entry point and menu bar item
  PanelView.swift          The panel, one section per feature
  Dock/                    Dock auto-hide
  Sound/                   Input and output devices (Core Audio)
  Login/                   Launch at login (ServiceManagement)
MacPowerUtilsTests/        Unit tests and opt-in live tests
scripts/                   Install script and placeholder icon generator
```

Each feature has a **service**, which talks to macOS, and a **model**, which holds the state the panel shows. To add a feature, create a folder with those two parts, add a section to `PanelView`, and create the model in `MacPowerUtilsApp`. Xcode picks up new files in these folders automatically.

### Tests

Unit tests use fake services and change nothing on your Mac:

```bash
xcodebuild test -project MacPowerUtils.xcodeproj -scheme MacPowerUtils -destination 'platform=macOS'
```

Live tests toggle the real Dock setting and switch through every sound device, then restore your settings. They run only when you ask:

```bash
TEST_RUNNER_LIVE_TESTS=1 xcodebuild test -project MacPowerUtils.xcodeproj -scheme MacPowerUtils -destination 'platform=macOS'
```

## Good to know

- macOS has no public API for Dock auto-hide, so the app uses `CoreDockSetAutoHideEnabled`, a private system function. If a future macOS removes it, the switch is disabled and the rest of the app keeps working. This also means the app isn't suitable for the Mac App Store.
- The sound output menu doesn't change the separate "Play sound effects through" setting.
