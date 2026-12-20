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

Command and option names of the protocol are in French. Each request is
`{"cmd": "...", "rid": 1, ...arguments}`. The answer is
`{"id": 1, "ok": true, "data": ...}` or `{"id": 1, "ok": false, "erreur": "..."}`.
`rid` is the request number; `id` in a request is an argument.

| Command | Arguments | Does |
| --- | --- | --- |
| `ping` | | says whether the page is ready (`pret`) |
| `abonner` | | subscribes this client to events |
| `desabonner` | | stops the events |
| `presence` | `ouvert` | tells whether the window is shown |
| `connexion` | | opens Apple's sign-in window |
| `reveil` | | wakes the page after a sleep |
| `recharger` | | reloads the page |
| `quitter` | | stops the engine |
| `etat` | | player state |
| `accueil` | | rows of the home page |
| `rechercher` | `q`, `types`, `limit` | searches the catalogue |
| `contenu` | `kind`, `id` | an album, playlist or artist |
| `bibliotheque` | `type`, `offset`, `limit` | your library |
| `listes` | `offset` | your playlists |
| `jouer` | `kind`, `ids`, `index`, `melange`, `attente`, `pos` | plays a list |
| `ajouter` | `kind`, `id`, `ou` (`suite` or `fin`) | adds to the queue |
| `file` | | the queue |
| `aller_a` | `i` | jumps to a place in the queue |
| `pause`, `reprendre`, `basculer`, `arreter` | | pause, resume, toggle, stop |
| `suivant`, `precedent` | | next, previous |
| `aller` | `s` | seeks to a second |
| `volume` | `v` from 0 to 1 | volume |
| `aleatoire` | `v` 0 or 1 | shuffle |
| `repetition` | `v` 0, 1 or 2 | repeat off, one, all |
| `paroles` | `id` | lyrics |
| `note` | `id` | whether a song is liked |
| `aimer` | `id`, `v` 0 or 1 | likes or unlikes a song |

Events carry `event`: `pret` (page ready), `etat` (state), `position`,
`connexion` (sign-in window), `reseau` (Apple reachable or not),
`erreur_lecture` (a title was refused), `recharge` (page reloading), `fin` (the
engine stops by itself).

Options of `engine.py` are listed by `engine.py --help`. `--profile`, `--mute`
and `--country` also answer to `--profil`, `--muet` and `--pays`.

## Local files

`scripts/library.py` indexes your music folder and answers the window. mpv does
the playing.

## Sources

`scripts/sources.py` reads the settings and the plugin manifests.
`services/Sources.qml` creates the plugins that are on. See
[sources](sources.md).
