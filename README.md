<p align="center">
  <img src="assets/social.png" width="100%" alt="Sillage, a music window for Quickshell">
</p>

<p align="center">
  <a href="https://github.com/kerstz/sillage/actions/workflows/ci.yml"><img src="https://github.com/kerstz/sillage/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/hero-light.png">
    <img src="assets/hero-dark.png" width="100%" alt="An album page with the sidebar, the track list and the player bar">
  </picture>
</p>

## Your music on one page

Home shows what you played lately, your mixes and the albums to try next.

<img src="assets/home.png" width="100%" alt="The home page, three rows of album covers">

## The song, front and centre

The cover, the progress and the controls, with the rest out of the way.

<img src="assets/now-playing.png" width="100%" alt="The now playing page">

## Your own files

Point Sillage at a folder. It reads the tags, the covers and the `.lrc` lyrics.

<img src="assets/library.png" width="100%" alt="The library page, a grid of albums above a list of songs">

## Apple Music, with your account

You sign in on Apple's own page, and Apple's web player does the playing. Your password is not read or stored by Sillage.

## Sources you choose

Live concerts from archive.org are built in, and can be downloaded. "Buy a copy" watches your download folder to import what you bought ([what it reads and sends](docs/privacy.md)). YouTube and SoundCloud stay off until you [turn them on](docs/sources.md).

## Install

```sh
git clone https://github.com/kerstz/sillage
cd sillage && ./install.sh
qs -p ~/.config/quickshell/sillage/sillage
```

You need [Quickshell](https://quickshell.org), Python 3 with PySide6 (Qt WebEngine), Mutagen, Jeepney and mpv 0.38 or later. Apple titles also need a browser that ships Widevine. Details are in [getting started](docs/getting-started.md).

## Settings

| Setting | Values | Default |
| --- | --- | --- |
| `~/.config/sillage/sources.json` | which sources appear | Apple Music, files, archive.org |
| `SILLAGE_THEME` | `light` | dark |
| `SILLAGE_SCALE` | `0.75` to `2.5` | `1` |
| `SILLAGE_LANG` | `en`, `fr` | system language |
| `SILLAGE_WIDEVINE` | path to a Widevine CDM | found in your browser |

## What it does not do

- It does not remove or get around DRM.
- It does not download Apple Music or play it offline.
- It does not promise lossless audio. Apple titles sound as Apple's web player delivers them.
- It does not download Widevine. It uses the copy your browser already has.

## More

[Getting started](docs/getting-started.md), [sources](docs/sources.md), [architecture](docs/architecture.md), [privacy](docs/privacy.md), [legal](docs/legal.md).

## License

[MIT](LICENSE). See [NOTICE](NOTICE.md).

Sillage is an independent project. Not affiliated with, endorsed or sponsored by Apple Inc. Apple Music is a trademark of Apple Inc.
