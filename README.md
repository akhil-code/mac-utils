# SudoBar

A small macOS menu bar app for settings that usually take a trip to System Settings.

<img src="docs/screenshot.png" alt="The SudoBar panel open below its menu bar icon, with switches, sound devices, storage, system stats and a scratch pad" width="320">

**Mac only:** this app runs only on macOS. It does not support Windows, Linux, iPhone or iPad.

> The icon is a placeholder and will change. This is a personal project, so there are no prebuilt downloads. Build it from source with the steps below.

## Features

| Feature | Description |
| --- | --- |
| **Auto-hide Dock** | Turn Dock auto-hide on or off instantly. |
| **Keep screen awake** | Stop the display and the Mac from sleeping when idle, like `caffeinate -d`, for 1, 3 or 6 hours or with no limit. The time options appear while it is on. Off each time the app starts, and ends when you quit. |
| **Sound output** | Choose the output device. |
| **Sound input** | Choose the input device and check its live input level directly below the picker. Enable the meter once to grant microphone access. It measures peak levels in dBFS while the panel is open. |
| **Storage** | Percentage of the startup disk in use, with free and total size. Free space includes what macOS can clear when needed, as in Finder. |
| **System** | CPU, memory and GPU use, and current download and upload speed. Updates every 2 seconds while the panel is open. |
| **Launch at login** | Off until you turn it on. |
| **Scratch pad** | Jot down text or code. It is saved on this Mac as you type, and quotes and dashes stay exactly as typed. |

The device lists update when you plug in or remove a device, or when you change a device elsewhere in macOS. The app lives only in the menu bar and has no Dock icon. The meter processes levels locally and never saves audio. The app makes no network requests.

## Requirements

- macOS 14 or later (tested on macOS 27.3, Apple silicon)
- Xcode 26 or later to build

## Install

```bash
git clone https://github.com/akhil-code/sudobar.git
cd sudobar
./scripts/install.sh
```

The script builds the Release version, copies it to `/Applications` (replacing any earlier copy) and opens it. Click the switches icon in the menu bar to open the panel.

The app is signed to run locally, so no Apple Developer account is needed.

### Uninstall

Turn off **Launch at login**, click **Quit**, then delete `/Applications/SudoBar.app`.

## Develop

Open `SudoBar.xcodeproj` in Xcode and run the `SudoBar` scheme.

```
SudoBar/
  SudoBarApp.swift         App entry point and menu bar item
  PanelView.swift          The panel, one section per feature
  Dock/                    Dock auto-hide
  Awake/                   Keep screen awake (IOKit power assertion)
  Sound/                   Input and output devices (Core Audio)
  Storage/                 Startup disk space
  Stats/                   CPU, memory, GPU and network speed
  Login/                   Launch at login (ServiceManagement)
  Scratchpad/              Scratch pad text and its editor
SudoBarTests/              Unit tests and opt-in live tests
scripts/                   Install script, README screenshot and placeholder icon generator
docs/                      README screenshot
```

Each feature has a **service**, which talks to macOS, and a **model**, which holds the state the panel shows. To add a feature, create a folder with those two parts, add a section to `PanelView`, and create the model in `SudoBarApp`. Xcode picks up new files in these folders automatically.

After any change to the UI, run `./scripts/screenshot.sh` to redraw the screenshot at the top of this page. It shows the real panel with sample data, so nothing from your Mac appears in it. If the panel gets a new model, add sample data for it in `SudoBarTests/ScreenshotTests.swift`.
