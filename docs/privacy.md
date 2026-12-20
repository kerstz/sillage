# Privacy

Sillage has no server, no account and no telemetry.

## What is stored

| Where | What |
| --- | --- |
| `~/.local/share/sillage/profile` | the engine's browser profile, with your Apple session |
| `~/.local/share/sillage` | library settings, listening history (200 titles), volume, resume point, download state |
| `~/.cache/sillage` | the index of your files and their covers |
| `~/Music/Sillage` | concerts you download and purchases it imports |
| `~/.config/sillage` | your settings, written by you |

The data folders are readable by your user only. The engine accepts cookies
from Apple's hosts only, and keeps them between sessions.

## Who is contacted

| When | Who | What is sent |
| --- | --- | --- |
| you open the window, Apple Music on (the default) | Apple | the engine starts and loads music.apple.com for your country, with or without an account. It runs as it would in a browser, including what Apple itself collects. Charts and images are loaded |
| you search with the "All" filter (the default) | every source that is on: Apple, archive.org, YouTube and SoundCloud if you turned them on | the words you search |
| you search with one source selected | that source only | the words you search |
| you use live concerts (popular list, search, concert, download) | archive.org | the words you search, the concerts you open and download, image requests |
| you play from YouTube or SoundCloud | that site, through yt-dlp and mpv, and its image hosts | the titles you play |
| you press "Buy a copy" | Qobuz or Bandcamp, in your own browser | the artist and album |

Changing the filter while a search is on screen runs the search again. A
download that is still running goes on after the window is shut.

To keep a source silent, turn it off in `~/.config/sillage/sources.json` (see
[sources](sources.md)). With `"apple": false` the engine is never started and
Sillage sends no request to Apple. With `"archive": false` searches are not sent to
archive.org.

Playing a local file sends no request. Searching with the "All" filter still
sends the words to the other sources that are on: select your files to keep a
search on this computer.

## Buy a copy

The button opens a shop search and then watches your download folder for up to
two hours. An audio file or archive that arrives there and whose tags match the
album is copied to `~/Music/Sillage`. The original stays where it is.

Downloads and imports are refused when less than 10 GB are free on the
destination disk.

## Erase

Delete the folders in the first table. Signing out on Apple's page ends the
session on Apple's side.
