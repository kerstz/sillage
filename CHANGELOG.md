# Changelog

## Unreleased

### Design

- A new mark: a moving source of sound and the waves it leaves behind. With it
  come an icon, a name in letters drawn for it, a banner and a card for shared
  links.
- `contrib/desktop` has a menu entry and icons from 16 to 512 pixels.
- One accent, `#fa2d48`, on a `#121212` ground; radii of 10 and 16; 150 ms.
- `scripts/regenerer-visuels.sh` rebuilds every picture.
- New window: light sidebar in groups, large album header, quiet track lists,
  player above the foot of the page.
- The now playing page covers the window and takes its colours from the cover.
- Lyrics: the line being sung stays in place, a click on a line goes there.
- Empty pages offer one thing to do, and loading shows a small spinner.
- The focus is visible everywhere, and more of the window works from the keyboard.
- `SILLAGE_MOTION=0` stops the transitions.
- New pictures, at twice the size, and a shorter README.

## 0.1.0 - 2026-12-19

First public version.

- Music window for Quickshell: home, library, playlists, queue, now playing.
- Apple Music through Apple's web player, with your own account.
- Local files with tags, covers and lyrics.
- Live concert recordings from archive.org.
- YouTube and SoundCloud as optional sources, off by default.
- Installer for the current user, with dry run and uninstall.
