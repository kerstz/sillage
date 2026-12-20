# Getting started

## What you need

| For | Install |
| --- | --- |
| the window | Quickshell, Python 3, util-linux (`setpriv`) |
| local files | mpv 0.38 or later; Mutagen for tags and covers |
| Apple Music | PySide6 with Qt WebEngine, a browser that ships Widevine |
| media keys | Jeepney, and mpv-mpris for mpv |
| YouTube and SoundCloud | yt-dlp |
| notifications and shop links | `notify-send`, `xdg-open` |

Use your distribution's packages. Sillage installs none of them.

Without Mutagen, local files are listed by their file and folder names, without
tags or covers, and purchases are not imported automatically.

## Install

```sh
git clone https://github.com/kerstz/sillage
cd sillage
./install.sh --dry-run   # read what will be written
./install.sh
```

The interface goes to `~/.config/quickshell/sillage/sillage`, the programs to
`~/.local/share/sillage`.

## Open it

```sh
qs -p ~/.config/quickshell/sillage/sillage
```

Once it runs:

```sh
qs -p ~/.config/quickshell/sillage/sillage ipc call sillage toggle
```

The other commands are `open`, `hide`, `search <words>`, `play <words>`,
`pause`, `next`, `previous` and `state`.

## Inside your own shell

Install into your config with `./install.sh --name <your config>`, then:

```qml
import "sillage"

ShellRoot {
    Sillage {}
}
```

## Sign in to Apple Music

Choose Apple Music in the window and follow the sign-in. It is Apple's page, in
a browser window that Sillage opens with its own profile. A subscription is
needed to play full titles.

## Widevine

Sillage looks for the CDM of Chrome, Chromium, Brave or Vivaldi. To use another
copy, set `SILLAGE_WIDEVINE` to its path. Without it, the window says so and
local files keep working.

## Settings

Set the variables before `qs`, for example `SILLAGE_THEME=light qs -p ...`.

| Setting | Values | Default |
| --- | --- | --- |
| `~/.config/sillage/sources.json` | which sources appear | Apple Music, files, archive.org |
| `SILLAGE_THEME` | `light` | dark |
| `SILLAGE_SCALE` | `0.75` to `2.5` | `1` |
| `SILLAGE_MOTION` | `0` stops the transitions | on |
| `SILLAGE_LANG` | `en`, `fr` | system language |
| `SILLAGE_WIDEVINE` | path to a Widevine CDM | found in your browser |

## Keyboard

The search field has the focus when the window opens.

| Key | What it does |
| --- | --- |
| Up, Down, then Enter | choose a row of the page, then play or open it |
| Tab, then Enter or Space | go through the places, the covers and the buttons |
| Left, Right | move the progress or the volume when it has the focus |
| Space | play or pause, on the now playing page |
| Escape | leave the now playing page, or close the window |

## Remove

```sh
./install.sh --uninstall
```

Your library data, downloads, settings and Apple session stay. To erase them
too, delete `~/.local/share/sillage`, `~/.config/sillage` and
`~/.cache/sillage`.
