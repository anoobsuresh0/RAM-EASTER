# RAM Eater

A menu bar app for macOS that shows how much memory is in use and which apps are using it.

<img src="screenshot.png" width="340" alt="The RAM Eater panel: a memory bar split into Apps, System and Compressed, then a list of the apps using the most memory">

## What it shows

- **In the menu bar:** the share of memory in use, updated every 5 seconds. The number turns orange when macOS reports memory pressure and red when pressure is critical.
- **In the panel:** total memory used, split into Apps, System and Compressed, the same breakdown as Activity Monitor, plus memory pressure and swap.
- **Apps:** every app using over 600 MB, largest first. Helper processes are counted with the app they belong to, so a browser and all its tabs are one row. If fewer than three apps are over 600 MB, the three largest are shown.

The menu also has **Open Activity Monitor**, **Start at Login** and **Quit RAM Eater**.

Processes owned by the system cannot be measured without admin rights, so they are not listed.

## Install

Needs macOS 13 or later. Runs on Apple silicon and Intel Macs.

1. Download `RAM-Eater-1.0.1.dmg` from the [latest release](https://github.com/anoobsuresh0/RAM-EASTER/releases/latest) and open it.
2. Drag **RAM Eater** onto the **Applications** folder.

### First launch

The app is not notarized by Apple, so macOS blocks it the first time. Do one of these once:

- Open the app, then go to **System Settings > Privacy & Security** and click **Open Anyway**.
- Or run this in Terminal:

  ```
  xattr -dr com.apple.quarantine "/Applications/RAM Eater.app"
  ```

## Build from source

Needs only the Xcode Command Line Tools (`xcode-select --install`).

| Command | Result |
| --- | --- |
| `./build.sh` | `build/RAM Eater.app` |
| `./dmg.sh` | `build/RAM Eater.dmg`, the installer disk image |
| `./make-icon.sh` | `AppIcon.icns`, redrawn from `make-icon.swift` |

`./dmg.sh` uses Finder to lay out the installer window, so macOS may ask once to let your terminal control Finder.

The built app can also print its measurements instead of showing a menu:

```
"build/RAM Eater.app/Contents/MacOS/RAMEater" --dump
"build/RAM Eater.app/Contents/MacOS/RAMEater" --snapshot panel.png --dark
```
