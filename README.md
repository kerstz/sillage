<br>

<p align="center">
  <img src="assets/icon.svg" width="112" alt="">
</p>

<h1 align="center">Sillage</h1>

<p align="center">A music window for your Linux desktop, made with Quickshell.</p>

<p align="center">
  <a href="https://github.com/kerstz/sillage/actions/workflows/ci.yml"><img src="https://github.com/kerstz/sillage/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

<br>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/hero-light.png">
    <img src="assets/hero-dark.png" width="100%" alt="An album page: a large cover, the title, the track list and the player">
  </picture>
</p>

<br><br>

<h2 align="center">All your music in one window</h2>

<p align="center">Apple Music with your own account, the files on your disk and live concerts from archive.org share one sidebar and one search.</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/home-light.png">
    <img src="assets/home-dark.png" width="100%" alt="The home page, with rows of album covers">
  </picture>
</p>

<br><br>

<h2 align="center">The cover sets the colour</h2>

<p align="center">Open the song that plays, and the whole page takes its colours from the album.</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/playing-light.png">
    <img src="assets/playing-dark.png" width="100%" alt="The now playing page, with the cover in the middle of a blurred ground of the same colours">
  </picture>
</p>

<br><br>

<h2 align="center">Words that follow the song</h2>

<p align="center">When a song has timed lyrics, the line being sung lights up. Click another line to go there.</p>

<p align="center">
  <img src="assets/lyrics.png" width="100%" alt="The now playing page with the lyrics beside the cover, one line lit">
</p>

<br><br>

<h2 align="center">A library you can browse</h2>

<p align="center">Your Apple Music library and the folder of music on your disk, laid out by their covers.</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/library-light.png">
    <img src="assets/library-dark.png" width="100%" alt="The library page, a grid of albums above a list of songs">
  </picture>
</p>

<br><br>

<h2 align="center">Light or dark</h2>

<p align="center">Pick the theme and the size of the text when you start it. <a href="docs/getting-started.md#settings">See the settings</a>.</p>

<p align="center">
  <img src="assets/themes.png" width="100%" alt="The home page, its left half in the light theme and its right half in the dark one">
</p>

<br><br>

<h2 align="center">Install Sillage</h2>

```sh
git clone https://github.com/kerstz/sillage
cd sillage && ./install.sh
qs -p ~/.config/quickshell/sillage/sillage
```

<p align="center">You need Quickshell, Python 3 and a few packages of your distribution. <a href="docs/getting-started.md">Getting started</a> lists them.</p>

<br><br>

## What it does not do

- It does not remove or get around DRM.
- It does not download Apple Music or play it offline.
- It does not promise lossless audio. Apple titles sound as Apple's web player delivers them.
- It does not download Widevine. It uses the copy your browser already has.
- It does not read or store your Apple password. You sign in on Apple's own page.
- It does not turn on YouTube or SoundCloud by itself. [You choose](docs/sources.md).

## Read more

[Getting started](docs/getting-started.md), [sources](docs/sources.md), [design](docs/design.md), [architecture](docs/architecture.md), [privacy](docs/privacy.md), [legal](docs/legal.md).

The pictures on this page come from the demo: the covers are drawn by a script, and the artists do not exist.

## License

[MIT](LICENSE). See [NOTICE](NOTICE.md).

Sillage is an independent project. Not affiliated with, endorsed or sponsored by Apple Inc. Apple Music is a trademark of Apple Inc.
