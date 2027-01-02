<div align="center">

<img src="Widgix/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" alt="Widgix icon">

# Widgix

**A desktop photo widget for macOS that shows your whole Photos library, or any albums you choose, not just one.**

[**Download Widgix.dmg**](https://github.com/Fendrar/Widgix/releases/latest/download/Widgix.dmg) · Free and open source · macOS 26 or later

<img src="docs/images/hero.jpg" width="880" alt="The five widget sizes of Widgix side by side, each showing a different photo with its album and date">

</div>

Apple's own Photos widget only lets you pick a single album or "Featured Photos". If your photos are spread across twenty albums, tough luck. Widgix fixes that.

## Features

- Random photos from your entire library, or only from the albums you tick (as many as you like).
- Every desktop widget size: small, medium, large and extra large, plus the tall extra large one on macOS 27. Add as many as you like.
- Smart cropping: each photo is framed to the shape of its widget around faces, people, pets or whatever stands out most, so nobody gets their head cut off. Wide widgets favour landscape photos and tall ones favour portrait photos.
- A caption with the album the photo belongs to and the date it was taken. Photos that aren't in any album just show the date. On macOS 27.3 or later it's the date in the place where the photo was taken, not where your Mac is.
- Photos you delete or hide in the Photos app leave the widget within seconds while Widgix is running.
- Click a photo to open it in the Photos app.
- An optional "next photo" button on the widget.
- Runs quietly in the background, with no menu bar or Dock icon.
- Built for macOS 26 and its Liquid Glass design.

<div align="center">

<img src="docs/images/smart-crop.jpg" width="720" alt="The same portrait photo in a wide widget: a plain center crop cuts off the person's head, Widgix frames their face">

</div>

## Settings

Widgix is built around three settings:

| Setting | What it does | Options |
| --- | --- | --- |
| **Photos in memory** | How many randomly chosen photos Widgix keeps ready for the widget. | 50, 100, 200, 400 or 800 |
| **Change photo every** | How long each photo stays on the widget. | 5 minutes to 1 day |
| **Refresh photos** | When the photos in memory are swapped for a new random selection. | Once all of them have been shown, after 2 or 3 rounds, or never (only when you click *Pick New Photos*) |

The three go together: 100 photos at one every 5 minutes take about 8 hours to go around, so that's when Widgix picks another 100. Change either of the first two and the refresh time adjusts itself, so no photo is swapped out before you've had the chance to see it.

There are also a few options: show or hide the caption, the "next photo" button, skip screenshots, split evenly between albums (album mode only) and open at login.

## Download

**[Download Widgix.dmg](https://github.com/Fendrar/Widgix/releases/latest/download/Widgix.dmg)** · requires macOS 26 Tahoe or later

1. Open **Widgix.dmg** and drag **Widgix** onto the **Applications** folder.
2. Open Widgix from Applications. The first time, macOS says it can't verify the app. Click **Done**.
3. Open **System Settings › Privacy & Security**, scroll down to the message about Widgix and click **Open Anyway**. Confirm with your password or Touch ID.
4. Widgix opens. Allow it to access your photos, and from now on it opens normally.

Why the warning? Apple only skips it for apps from developers who pay for its yearly Developer Program, and Widgix is a free project. The app is signed and its full source code is right here, so you can check exactly what it does or build it yourself.

Widgix used to be called FotoMix. If you have FotoMix installed, delete it from Applications and remove its widgets from the desktop, then install Widgix and add its widgets. You'll need to allow access to your photos and pick your settings again.

## Building from source

You'll need:

- Xcode 27.3 or later (the app itself runs on macOS 26 or later).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- An Apple ID signed in to Xcode. A free account is fine.

Then:

1. Clone the repository, or download it with the green **Code › Download ZIP** button.
2. Open Terminal in the project folder and run:

   ```bash
   ./install.sh
   ```

3. On the first run, the script finds your development certificate and creates `Config/Local.xcconfig` with your Team ID. If it can't find one, it tells you how to create it in Xcode. If you have certificates from more than one team, it lists them so you can pick one.
4. Widgix is installed in Applications and opens.

Prefer Xcode? Copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig`, fill in your Team ID, run `xcodegen generate` and open `Widgix.xcodeproj`.

To build the disk image for a release, run `./make-dmg.sh`; it writes `dist/Widgix.dmg`.

## Adding the widget

Right-click the desktop › **Edit Widgets…** › search for **Widgix** › drag the size you like onto the desktop. You can add several, in different sizes. Then remove Apple's Photos widget if you want.

## Using it

- At the top of the window, choose where photos come from: **Whole Library** or **Albums I Choose**.
- The panel on the right shows a live preview for each widget size that matches the real widget exactly, plus all the settings.
- When you close the window, Widgix keeps running in the background so it can refresh the photos. Open it again from Applications or Spotlight to get the window back, or press ⌘Q with the window open to quit.
- Shortcuts: ⌘N shows the next photo, ⌘R picks new photos.

Widgix is in English and Spanish, and follows the language of your Mac. To use the other one, add Widgix in **System Settings › General › Language & Region › Applications**.

## How it works

A macOS widget can't read the Photos library, can't play video and has very little memory. So the app does the heavy lifting:

1. The app picks photos at random, exports a 1600 px JPEG copy of each one to a folder it shares with the widget (an *App Group*) and analyzes it with Vision to find faces and the main subject. It repeats this when **Refresh photos** says, reusing copies of photos it already had. If you're offline and some photos only live in iCloud, it keeps earlier ones instead.
2. Each widget reads those copies, crops them with `SmartCrop` to its own exact size and prepares about two hours of photos at a time. macOS silently drops widget timelines that are too large, so each batch holds at most 6 pre-compressed photos.
3. Which photo is showing is worked out from the current time, without storing anything. That's why the widget and the preview in the app always agree.

```
Widgix/           The app
  Library/        Photos library access: albums, picking and exporting photos, Vision analysis
  Views/          The window (SwiftUI)
WidgixWidget/     The widget (WidgetKit)
Shared/           Code used by both: models, shared folder, cropping, photo schedule, translations
Config/           Code signing and identifiers
project.yml       XcodeGen project
install.sh        Builds and installs the app
make-dmg.sh       Builds the disk image for a release
```

## Privacy

- Widgix has no servers and never sends your photos anywhere. If a photo only lives in iCloud, the Photos framework downloads it so Widgix can use it.
- The resized copies live in `~/Library/Group Containers/<Team ID>.<prefix>.Widgix/` and are deleted as soon as they leave the selection.
- It only asks for two permissions: reading your Photos library, and opening a photo in the Photos app when you click the widget.

## Limitations

- No videos or moving Live Photos: macOS widgets can't play them.
- macOS decides when widgets refresh, so a photo change can occasionally arrive a little late.
- Photos are only refreshed while Widgix is running (it can be in the background). Turn on *open at login* to keep it running.

## Uninstalling

1. Remove the widget from the desktop.
2. Turn off *Open at login* in Widgix's settings.
3. Quit Widgix (⌘Q with the window open) and delete it from Applications.
4. To also delete the photo copies, remove `~/Library/Group Containers/<Team ID>.<prefix>.Widgix/`.

## Contributing

Issues and pull requests are welcome. If you change anything in the widget, test it on the real desktop: the in-app preview helps, but WidgetKit has its own rules about memory, timeline size and when it reloads.

Translations are welcome too. Open `Shared/Localizable.xcstrings` and `Widgix/InfoPlist.xcstrings` in Xcode, add your language with the **+** button and fill in the texts. The strings in the code are in Spanish, so the English column is there as a guide. If you add a new string to the code, fill in both the Spanish and the English text.

## License

Copyright © 2026 Fernando Novillo Aguirre

Widgix is free software: you can redistribute it and/or modify it under the terms of the
[GNU General Public License](LICENSE) as published by the Free Software Foundation, either
version 3 of the License, or (at your option) any later version.

In short: you can use, study, change and share Widgix freely, but if you distribute it or
a modified version, it must stay under the same license with its source code available, and
the original copyright notice must be kept.
