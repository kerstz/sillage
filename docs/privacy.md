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

| When | Who |
| --- | --- |
| you use Apple Music | Apple. The page runs as it would in a browser, including what Apple itself collects |
| you open live concerts | archive.org, with the words you search |
| you turn on YouTube or SoundCloud and use it | that site, through yt-dlp and mpv, and its image hosts |
| you press "Buy a copy" | Qobuz or Bandcamp, in your own browser |

Local files send no request.

## Buy a copy

The button opens a shop search and then watches your download folder for up to
two hours. An audio file or archive that arrives there and whose tags match the
album is copied to `~/Music/Sillage`. The original stays where it is.

## Erase

Delete the folders in the first table. Signing out on Apple's page ends the
session on Apple's side.
