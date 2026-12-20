# Notice

## Trademarks

Sillage is an independent project. Not affiliated with, endorsed or sponsored
by Apple Inc. Apple Music is a trademark of Apple Inc.

YouTube is a trademark of Google LLC. SoundCloud, Qobuz and Bandcamp are
trademarks of their owners. None of them is affiliated with this project.

## Software used at run time

Sillage does not include these. You install them yourself.

| Software | Licence |
| --- | --- |
| Quickshell | LGPL-3.0 |
| Qt, PySide6 and Qt WebEngine | LGPL-3.0 |
| mpv | GPL-2.0-or-later or LGPL-2.1-or-later |
| mpv-mpris (optional) | MIT |
| yt-dlp (optional) | Unlicense |
| python-jeepney | MIT |
| Mutagen | GPL-2.0-or-later |
| Widevine CDM | proprietary, by Google, shipped with your browser |

Sillage's own code is under the MIT licence. `scripts/library.py` and
`scripts/archive.py` import Mutagen, which is GPL-2.0-or-later: when they run
with Mutagen, or if you distribute them together with it, the combination is
subject to the terms of the GPL. Both scripts also run without it, with fewer
features.

## Design

The interface follows the general look of current music applications. No code,
image, icon or font from Apple or from Cider is included. The only values taken
from Cider's public style are colours and corner radii.

The demo covers are drawn by `demo/covers.py`. The artists and albums in the
screenshots are invented.
