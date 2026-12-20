# Notice

## Trademarks

Sillage is an independent project. It is not affiliated with, endorsed or
sponsored by Apple Inc. or the Cider team. Apple Music is a trademark of
Apple Inc. Cider belongs to its authors.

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

The visual identity takes [Cider](https://cider.sh) as its reference, for style
only: the dark ground, the accent colour, the corner radii and the duration of
motion are values matched to it. No code, image, icon or font of Cider or of
Apple is included.

The mark, the icon and the letters of the name are drawn for Sillage. The line
on the card for shared links is set in [Inter](https://rsms.me/inter/) (SIL Open
Font License 1.1) and saved as shapes; the font itself is not included.

The demo covers are drawn by `demo/covers.py`. The artists and albums in the
screenshots are invented.

## Acknowledgements

Thank you to the Cider team and its contributors for their work and for the
visual identity that served as a reference.

Thank you to the authors of the software in the table above, and of Python,
pytest, Ruff, FFmpeg, ImageMagick, librsvg and Xvfb, which the tests and the
pictures use; and to the bands and tapers who share their concerts on
archive.org.
