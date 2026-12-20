# Architecture

```
quickshell/sillage   the window (QML)
  services/          one service per source, and Sources
engine/              Apple's web player in a browser engine without a page on screen
scripts/             local library, archive.org, source settings
plugins/web/         optional YouTube and SoundCloud source
```

## The window

No item is built while the window is shut. Services hold the state and start
programs. Views only read that state.

## The engine

`engine/engine.py` opens music.apple.com in Qt WebEngine and drives the
MusicKit player that the page already has. It shows a window when you sign in.
It talks to the interface over a Unix socket in `$XDG_RUNTIME_DIR/sillage`, one
JSON object per line, and offers MPRIS for media keys. `engine/ctl.py` sends a
request by hand:

```sh
python3 engine/ctl.py '{"cmd":"etat"}'
```

Some command and option names are in French.

## Local files

`scripts/library.py` indexes your music folder and answers the window. mpv does
the playing.

## Sources

`scripts/sources.py` reads the settings and the plugin manifests.
`services/Sources.qml` creates the plugins that are on. See
[sources](sources.md).
