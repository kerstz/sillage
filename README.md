<br>

<p align="center">
  <img src="assets/icon.svg" width="128" alt="">
</p>

<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/wordmark-light.svg">
    <img src="assets/wordmark-dark.svg" height="56" alt="Sillage">
  </picture>
</h1>

<p align="center">A music window for your Linux desktop, made with Quickshell.</p>

<p align="center">
  <a href="https://github.com/kerstz/sillage/actions/workflows/ci.yml"><img src="https://github.com/kerstz/sillage/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-fa2d48" alt="MIT license"></a>
</p>

<br>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/hero-light.png">
    <img src="assets/hero-dark.png" width="100%" alt="An album page: a large cover, the title, the track list and the player">
  </picture>
</p>

## Overview

Sillage puts Apple Music, the music files on your disk and live concert
recordings from archive.org in one window, with one sidebar and one search. You
use your own Apple account and subscription, on Apple's own web player.

It is an early version. The Apple Music side has not been tried with a real
account yet: it is tested against a stand-in engine. The pictures on this page
come from the demo, where the covers are drawn by a script and the artists do
not exist.

Sillage is independent. It is not affiliated with Apple or with Cider.

## What it does

### Home

What you played lately, then the rows Apple Music suggests.

<picture>
  <source media="(prefers-color-scheme: light)" srcset="assets/home-light.png">
  <img src="assets/home-dark.png" width="100%" alt="The home page, with rows of album covers">
</picture>

### Now playing

Open the song that plays and the whole page takes its colours from the cover.

<picture>
  <source media="(prefers-color-scheme: light)" srcset="assets/playing-light.png">
  <img src="assets/playing-dark.png" width="100%" alt="The now playing page, with the cover in the middle of a blurred ground of the same colours">
</picture>

### Lyrics

When a song has timed lyrics, the line being sung lights up. Click another line
to go there.

<img src="assets/lyrics.png" width="100%" alt="The now playing page with the lyrics beside the cover, one line lit">

### Library

Your Apple Music library and your music folder, laid out by their covers.

<picture>
  <source media="(prefers-color-scheme: light)" srcset="assets/library-light.png">
  <img src="assets/library-dark.png" width="100%" alt="The library page, a grid of albums above a list of songs">
</picture>

### Light and dark

Pick the theme and the size of the text when you start it
([settings](docs/getting-started.md#settings)).

<img src="assets/themes.png" width="100%" alt="The home page, its left half in the light theme and its right half in the dark one">

### Also

- A queue, your playlists, shuffle and repeat.
- Media keys, through MPRIS.
- Concerts from archive.org, to play or to download.
- A shop search on Qobuz or Bandcamp. The files you buy there are imported.
- YouTube and SoundCloud as optional sources, [off by default](docs/sources.md).
- Commands for your key bindings ([list](docs/getting-started.md#open-it)).

### What it does not do

- It does not remove or get around DRM.
- It does not download Apple Music or play it offline.
- It does not download Widevine. It uses the copy your browser already has.
- It does not read or store your Apple password. You sign in on Apple's page.

## Lossless

| Source | What you hear |
| --- | --- |
| your FLAC, ALAC, WAV and AIFF files | the file, played by mpv; the window shows its format, bit depth and sample rate |
| archive.org concerts | FLAC when the recording has it |
| Apple Music | AAC from Apple's web player, not lossless |

For Apple's lossless tier, use Apple's own apps. PipeWire may resample your
files to 48 kHz; [`contrib/pipewire-rates.conf`](contrib/pipewire-rates.conf)
lets it follow the file.

## Mood

This version has no mood suggestions. The home page shows what you played lately
and what Apple Music suggests.

## Privacy

Sillage has no server, no account of its own and no telemetry.

- With Apple Music on, which is the default, opening the window loads
  music.apple.com. Apple collects what it would collect in a browser.
- A search goes to every source that is on, unless you select one.
- Your Apple session stays in `~/.local/share/sillage/profile`, readable by
  your user only.

[Privacy](docs/privacy.md) lists what is stored and who is contacted.

## Install

```sh
git clone https://github.com/kerstz/sillage
cd sillage && ./install.sh
qs -p ~/.config/quickshell/sillage/sillage
```

You need Quickshell, Python 3 and a few packages of your distribution.
[Getting started](docs/getting-started.md) lists them.

## Compatibility

| | |
| --- | --- |
| System | Linux, with Quickshell |
| Window | an ordinary window; [`contrib`](contrib) has a Hyprland example |
| Local files | mpv 0.38 or later |
| Apple Music | PySide6 with Qt WebEngine, and the Widevine CDM of Chrome, Chromium, Brave or Vivaldi |
| Tried | automated tests on Ubuntu; the window on a virtual X screen |
| Not tried yet | a Wayland session on real hardware, a real Apple account |

## Contributing

Read [CONTRIBUTING](CONTRIBUTING.md). `demo/run.sh` opens the window without an
account, and `scripts/regenerer-visuels.sh` rebuilds the pictures. How the
project is made: [architecture](docs/architecture.md), [design](docs/design.md),
[sources](docs/sources.md), [legal](docs/legal.md). Report security problems as
[SECURITY](SECURITY.md) says.

## License

[MIT](LICENSE). See [NOTICE](NOTICE.md).

Sillage is an independent project. It is not affiliated with, endorsed or
sponsored by Apple Inc. or the Cider team. Apple Music is a trademark of
Apple Inc.

## Acknowledgements

Thank you to the [Cider](https://cider.sh) team and its contributors for their
work, and for the visual identity that Sillage takes as its reference. The
inspiration is one of style only: the dark ground, the accent colour, the corner
radii and the pace of motion. No code, image, icon or font of Cider is included.

Thank you to the people who make the free software Sillage relies on:

- [Quickshell](https://quickshell.org), which draws the window.
- [Qt, Qt WebEngine and PySide6](https://www.qt.io), for the window and for
  Apple's web player.
- [mpv](https://mpv.io) and [mpv-mpris](https://github.com/hoyon/mpv-mpris),
  for playback and media keys.
- [Mutagen](https://github.com/quodlibet/mutagen), for tags and covers.
- [Jeepney](https://gitlab.com/takluyver/jeepney), for the engine's media keys.
- [yt-dlp](https://github.com/yt-dlp/yt-dlp), for the optional web sources.
- [Python](https://www.python.org).
- [pytest](https://pytest.org), [Ruff](https://docs.astral.sh/ruff/),
  [FFmpeg](https://ffmpeg.org), [ImageMagick](https://imagemagick.org),
  [librsvg](https://gitlab.gnome.org/GNOME/librsvg) and Xvfb, for the tests and
  the pictures.
- [Inter](https://rsms.me/inter/), the typeface of the logo.

And to the bands and tapers who share their concerts on
[archive.org](https://archive.org/details/etree).
