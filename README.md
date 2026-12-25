# Rook

A clipboard history app for the Mac menu bar. It keeps the last 128 things you copied, lets you search and pin them, and deletes anything that looks like an API key after ten minutes.

[Website](https://haffels.github.io/Rook/) | [Download for Apple silicon](https://github.com/Haffels/Rook/releases/latest/download/Rook-macOS-arm64.dmg)

## Why

macOS Tahoe added clipboard history to Spotlight. It is off until you turn it on, it keeps items for seven days at most, and you cannot pin anything. I wanted somewhere to keep the things I reuse, a way to paste several items in order, and more care taken with keys.

## Features

- Holds up to 128 pieces of text and images. Copying something again moves it back to the top.
- Colour-codes the tabs for text, code, links, images, colours, keys and files. Images show a preview and hex colours show a swatch.
- Files your items like cards in a drawer. Hover to pull one up.
- Follows your Mac’s light or dark mode.
- Can open at login, from the gear menu.
- Shows which app each item came from. Search by app name to find it. This isn’t saved with pins.
- Search starts as soon as the panel opens.
- Lets you change both keyboard shortcuts, and undo a delete.
- Pinned items get a thumbtack, stay at the top and are never pushed out by new ones.
- Drag an item into another app, or onto the bar at the bottom to delete it.
- A paste queue for filling in forms and moving several things at once.
- Skips anything a password manager marks as concealed or temporary.

## Requirements

- macOS 13 or later
- Apple’s Command Line Tools with Swift 5.9 or newer, if you build it yourself

## Install

On a Mac with Apple silicon you can [download the DMG](https://github.com/Haffels/Rook/releases/latest/download/Rook-macOS-arm64.dmg) and copy Rook to your Applications folder. Rook isn’t notarised by Apple, so macOS blocks it the first time. Try to open it, then go to System Settings > Privacy & Security and click Open Anyway.

To build it yourself:

```sh
git clone https://github.com/Haffels/Rook.git
cd Rook
./build.sh
open Rook.app
```

There is no Dock icon or main window. Look for the rook icon in the menu bar. To keep the app, move it to your Applications folder. To start it at login, turn on Open at login in the gear menu.

You can also open Package.swift in Xcode and press Run.

## Using it

| To do this | Do this |
| --- | --- |
| Open or close the panel | Control-Shift-V, or click the menu bar icon |
| Close it | Escape, or click anywhere else |
| Copy an item | Click it |
| Move through the cards | Up and Down arrows |
| Copy the selected card, or the top one | Return |
| Pin or unpin | Hover and click the pin, or right-click |
| Delete | Hover and click the bin, right-click, or drag to the bottom bar |
| Undo a delete | Click Undo or press Command-Z within 4 seconds |
| Paste the next queued item | Control-Option-V |

To change either shortcut, choose Change shortcuts in the gear menu, click it and press the new keys. Each needs Command, Control or Option. Escape cancels. The shortcuts listed here are the defaults.

The gear menu also turns sounds on and off, turns on pasting straight after you click, clears everything unpinned (with the same 4-second undo), and quits.

### Paste queue

Click the list button at the top. Copy what you need, in the order you want it, then press Control-Option-V once for each item. The queue turns itself off after the last one.

### API keys

If you copy a single token that starts like a common key (sk-, sk_, ghp_, github_pat_, xoxa-, xoxb-, xoxp-, AKIA, AIza or eyJ), it is shown masked with a countdown. After ten minutes it is deleted, and cleared from the system clipboard if it is still there. Pin it if you want to keep it.

This is simple pattern matching. It will not spot passwords or keys in other formats.

## Permissions

Keeping history needs no setup. If macOS asks whether the app can read the clipboard, allow it, or the list will stay empty.

Pasting for you (the paste queue, and paste after click) needs Accessibility access, under System Settings > Privacy & Security > Accessibility. The build script signs the app locally, so macOS may forget this after you rebuild. Remove the app from that list and add it again.

## Privacy

- The app makes no network requests.
- History is held in memory and goes when you quit, apart from pins.
- Pinned text, and the locations of pinned files, are saved unencrypted in the app preferences so they survive a restart. Pinned images and detected keys are not saved.
- Images, and text over 32 KB, are written to a temporary folder. It is wiped when you quit and emptied again at the next launch.
- Deleting is best effort. Other apps may have their own copy, and an SSD does not guarantee that old data is overwritten. If Spotlight clipboard history is on, it keeps a separate copy that this app cannot touch.

## Limitations

- Keeps text, images and files. Rich text and HTML formatting is kept until you quit, but not saved with pins. Other app-specific formats are dropped.
- A file item points to the original, so moving or deleting the file breaks it. Dragging an item with several files takes only the first.
- The clipboard is checked ten times a second, so two copies made within about a tenth of a second can be missed.

## Code

| File | What is in it |
| --- | --- |
| Sources/AppDelegate.swift | Menu bar icon, panel, shortcuts and pasting |
| Sources/ClipboardMonitor.swift | Watching the clipboard, sorting by type, history and deletion |
| Sources/DeckView.swift | The panel, search, delete bar and animation |
| Sources/CardView.swift | A single card and the colours |
| Sources/Shortcuts.swift | Saving and recording keyboard shortcuts |
| build.sh | Builds and signs the .app |

## Versions

The version number is set in `Info.plist`. A major release adds 1 (2.0.00), a major bug fix adds 0.1 (1.1.00) and a minor tweak adds 0.01 (1.0.02).

## Licence

MIT. See [LICENSE](LICENSE).
