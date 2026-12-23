# ios-live-photo-maker

iOS app that turns videos into Live Photos for moving Lock Screen wallpapers.

## Features

- **MAKE**: pick a video, choose start, length (1.5 / 2 / 3 s) and shape (SCREEN 886x1920, 9:16, KEEP), saved straight to Photos.
- **IMPORT PAIR**: saves a matching `.HEIC`/`.JPG` + `.MOV` pair (same name) as one Live Photo.

## What the Lock Screen needs

- 8-bit HEVC, long side <= 1920 px, 3 s or less, 30 fps, no frame reordering
- live-photo-info timed metadata track, one camera record per frame
- still-image-time + still-image-transform sample at the cover frame, timescale 600, not before 0.5 s
- cover photo of the same frame, MakerApple key 17 = movie content identifier
- calm motion passes more reliably

## tools/live_photo.py

Same pairs from Linux with ffmpeg (libx265). Strips source metadata first.

    python tools/live_photo.py video.mp4 -s 1.44 -l 3 --heic --fps 30 --silent-audio --fill 886x1920 -o out -n IMG_0001

`--heic` needs `pillow` + `pillow-heif`. The on-device MAKE tab is the more reliable path.

## Build

GitHub Actions builds an unsigned `ios-live-photo-maker.ipa` on every push (`Kit/build.sh`, no Xcode project). After a successful build on `main`, the older `.ipa` files are deleted. It uses the newest Xcode on the `macos-26-intel` runner; the app runs on iOS 16 and later.

    gh workflow run build.yml -f runner=xcode-27
    gh run watch
    gh run download -n ios-live-photo-maker-ipa

Locally on macOS with Xcode, output in `build/`:

    git clone --recurse-submodules https://github.com/x8hq/ios-live-photo-maker
    cd ios-live-photo-maker
    sh Kit/build.sh

## Install

Sideload with iloader (Import IPA) or SideStore. Free Apple ID: 3 apps, 7 day signing.

## Layout

    Sources/app/        app start, icons, video picker
    Sources/views/      the screen
    Sources/maker/      Live Photo writer
    tools/              Linux helper (live_photo.py)
    Kit/                shared theme, UI parts, fonts, build script and workflow (submodule, x8hq/ios-app-kit)
    Assets.xcassets/    app icon (light, dark, tinted)
    Info.plist          app manifest
    .github/workflows/  build

## Credits

- Live Photo metadata layout and camera reference values: LivePaper (Yuyang Zeng, MIT) as written down by Glitter Live (Buddha Nag, MIT).
- Fonts: Space Mono (SIL OFL 1.1), Font Awesome 6 Free Solid (SIL OFL 1.1).

## License

MIT, see [LICENSE](LICENSE). Bundled fonts keep their own license (SIL OFL 1.1, see [OFL.txt](https://github.com/x8hq/ios-app-kit/blob/main/Fonts/OFL.txt)).
