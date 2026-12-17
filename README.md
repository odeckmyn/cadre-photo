# Cadre Photo

*[Version française](README.fr.md)*

Turn an iPad into a photo frame. Every day, Cadre Photo picks photos at random from a folder, keeps them on the iPad and shows them all day long, even offline.

It was made for an old 64 GB iPad that cannot hold a 100,000-photo iCloud library: the iPad never needs iCloud Photos.

**Website:** [odeckmyn.github.io/cadre-photo](https://odeckmyn.github.io/cadre-photo/)

![Cadre Photo on an iPad](docs/img/shot-1.jpg)

## Features

- **Smart framing**: a photo fills the screen when it suits it, centred on the faces. Otherwise it is shown whole, on a blurred copy of itself.
- **Pairs**: two portrait photos side by side on a landscape iPad, and two landscape photos stacked on a portrait one.
- **Captions**: place and date, discreetly.
- **Transitions**: fade, zooming fade or slide, plus an optional slow zoom.
- **Night mode**: a black screen between two times, with the photos back by themselves in the morning; or the iPad is allowed to lock for the night.
- **No account, no ads, no data collected.**
- **English and French**, following the iPad's language.

## Two ways to feed it

1. **A plain folder** of photos (JPEG, HEIC, PNG), on the iPad or in iCloud Drive. Each day the app picks 50 at random, scales them down to screen size and finds the faces itself.
2. **A Mac that prepares a set every night** (`mac-sync/`). It draws 50 photos of one person from your Photos library, avoiding recent repeats, and writes them to an iCloud Drive folder. It adds the place and the faces' position that Photos already knows. The app always shows the latest set.

## iPad app

Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
cd ipad-app && xcodegen generate && open CadrePhoto.xcodeproj
```

To build it yourself, set your own team (`DEVELOPMENT_TEAM`) and bundle identifier in `ipad-app/project.yml`. Plug in the iPad and press ▶︎. On first launch, pick the photo folder in the settings.

For a dedicated frame, keep the iPad plugged in, turn on Guided Access (Settings › Accessibility) and leave the app in front.

Night hours are 23:00 to 07:00 by default, and can be changed in the app. Two modes:

- **Black screen** (default): brightness at its minimum, and the photos come back by themselves in the morning. A tap shows them for 15 minutes.
- **Lock the iPad**: the app lets the iPad lock according to its Auto-Lock setting, so that iOS can run its maintenance and iCloud backup. An app cannot turn the screen back on, so someone has to wake the iPad in the morning.

## Mac companion (optional)

On a Mac where the Photos library lives, `mac-sync/` runs every night:

- `sync_album.py` reads the Photos database, read-only, to find the photos of a recognised person. It then adds the new ones to a regular album, since Apple does not let scripts read People albums. You can also add photos to that album by hand.
- `export_daily.py` draws 50 photos from that album and exports them from Photos. It scales them to 2160 px and writes them, with a `manifest.json`, to `iCloud Drive/CadrePhoto/<date>/`. The manifest holds each photo's date, place, size and face centre.

```bash
cp mac-sync/config.example.sh mac-sync/config.sh   # then set the person and album
python3 mac-sync/sync_album.py --person "Léa" --album "Cadre Léa" --dry-run
python3 mac-sync/export_daily.py --album "Cadre Léa" --person "Léa" --count 5
mac-sync/install_launchd.sh 23 30                  # every night at 23:30
tail ~/Library/Logs/CadrePhoto/sync.log
mac-sync/install_launchd.sh --uninstall
```

- The nightly job runs through a tiny AppleScript app, `~/Applications/CadrePhotoSync.app`, because macOS does not let a bare `python3` started by launchd read the Photos library. That app alone is granted full access to the library and control of Photos.
- The Mac must be on, with the user logged in (the screen may be locked).
- The script only adds photos: it never removes one from the album.

On the iPad, pick **iCloud Drive › CadrePhoto** as the folder.

## App Store

`appstore/` holds the App Store listing (French and English), the screenshots and the submission checklist. The website, privacy policy included, is in `docs/` and served by GitHub Pages.

## Privacy

The app collects nothing. Photos are read from the folder you pick and copied into the app's storage on the iPad. They go nowhere else. Face detection runs on the device. See the [privacy policy](https://odeckmyn.github.io/cadre-photo/privacy.html).

## Licence

[MIT](LICENSE)
