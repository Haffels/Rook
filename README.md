![Rook. Your clipboard, filed.](docs/banner.svg)

[![Licence](https://img.shields.io/github/license/Haffels/Rook)](LICENSE) [![Release](https://img.shields.io/github/v/release/Haffels/Rook?display_name=release)](https://github.com/Haffels/Rook/releases/latest) ![Apple Silicon](https://img.shields.io/badge/architecture-Apple%20Silicon-black) ![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white) [![Stars](https://img.shields.io/github/stars/Haffels/Rook?style=social)](https://github.com/Haffels/Rook/stargazers)



A clipboard history app for the Mac menu bar. It keeps your last 128 copies and deletes anything that looks like an API key after ten minutes.

[Download for Apple silicon](https://github.com/Haffels/Rook/releases/latest/download/Rook-macOS-arm64.dmg) | [Website](https://haffels.github.io/Rook/)

## Contents

- [What it does](#what-it-does)
- [Shortcuts](#shortcuts)
- [Install](#install)
- [Privacy](#privacy)
- [Limitations](#limitations)
- [Versions](#versions)
- [Licence](#licence)

## What it does

- Keeps text, images and files as cards with coloured tabs
- Searches by content, or by the app something came from
- Pins the things you reuse
- Pastes in order: click the list button, copy a few things, then press Control-Option-V for each
- Masks common API keys and deletes them after ten minutes unless you pin them
- Gives you four seconds to undo a delete
- Skips anything a password manager marks as concealed

## Shortcuts

| Action | Keys |
| --- | --- |
| Open or close | Control-Shift-V |
| Move between cards | Up and Down |
| Copy | Return |
| Paste next in queue | Control-Option-V |
| Pin or unpin the selected card | P |
| Delete the selected card | Delete |
| Undo delete | Command-Z |

The open and paste queue shortcuts can be changed from the gear menu. You can also drag a card into another app, or onto the bottom bar to delete it.

## Install

Download the DMG and copy Rook to Applications. It isn’t notarised, so the first time you’ll need to allow it under System Settings > Privacy & Security.

Or build it yourself with macOS 13 or later and Swift 5.9 (Command Line Tools):

```sh
git clone https://github.com/Haffels/Rook.git
cd Rook
./build.sh
open Rook.app
```

Rook has no Dock icon, so look in the menu bar. The paste queue and paste after click need Accessibility access. If they stop working after an update, remove Rook from the Accessibility list and add it again.

## Privacy

- Rook makes no network requests
- Pins and temporary files are encrypted. The key for pins is kept in your Keychain, and macOS may ask for your password after an update
- Everything else is cleared when you quit
- Deleting is best effort. Other apps, including Spotlight’s clipboard history, may keep their own copy

## Limitations

- Rich text formatting isn’t saved with pins
- A file card points to the original, so moving the file breaks it
- Key detection is simple pattern matching

## Versions

Set in `Info.plist`. Major release +1, major bug fix +0.1, minor tweak +0.01.

## Licence

[MIT](LICENSE)
