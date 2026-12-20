# Sources

A source is a place music comes from. Three are built in. The others are
plugins.

## Turn sources on and off

Write `~/.config/sillage/sources.json`, then restart Sillage.

```json
{
  "apple": true,
  "files": true,
  "archive": true,
  "youtube": false,
  "soundcloud": false
}
```

These are the defaults. A missing key keeps its default. A file that cannot be
read gives all the defaults. A plugin that is off is not loaded: none of its
code runs and it makes no request.

## YouTube and SoundCloud

Set `youtube` or `soundcloud` to `true` and install yt-dlp and mpv.

Searching runs yt-dlp once. Playing keeps one mpv while the queue has titles.
Your yt-dlp and mpv configuration files are ignored.

No cookie is sent. To use your own, export a `cookies.txt` yourself and name it
in `~/.config/sillage/web.json`:

```json
{ "cookies_file": "/path/to/cookies.txt" }
```

Sillage never reads cookies from a browser. The terms of each site apply to
you, and some of them restrict this kind of access.

## Write a plugin

A plugin is a folder with a manifest and a QML component. It goes in the
installed plugins folder, `~/.local/share/sillage/plugins/<name>/`
(`$XDG_DATA_HOME/sillage/plugins` if set), or in `plugins/` in a checkout.

```json
{
  "api": 1,
  "sources": [
    { "id": "example", "name": "Example", "component": "Example.qml", "properties": {} }
  ]
}
```

The `id` must not be `apple`, `files` or `archive`. The component is a `.qml`
file in the plugin's own folder. It is created when `sources.json` sets that
`id` to `true`, with `sourceId`, `name`, `runDir` and your `properties`.

The component is a `QtObject`. `plugins/web/WebSource.qml` is a complete
example.

| Properties | Meaning |
| --- | --- |
| `results`, `error` | last search; `results` is `null` while it runs |
| `queue`, `pos`, `now` | the titles queued and the current one |
| `alive`, `playing`, `paused` | player state |
| `time`, `length`, `volume`, `quality` | what the player bar shows |

Functions: `search(text)`, `playFirst(text)`, `play(list, index)`, `add(list)`,
`pause()`, `resume()`, `toggle()`, `next()`, `previous()`, `seek(seconds)`,
`jump(index)`, `setVolume(value)`, `stop()`.

A title is `{ "id", "title", "sub", "art", "dur" }`: address, title, artist,
https image and duration in seconds.

A plugin runs with your rights. Read it before you add it.
