# Contributing

## Run the checks

```sh
python3 -m pytest
ruff check .
ruff format --check .
```

The tests need `pytest`, `ffmpeg`, `mutagen`, `jeepney` and `PySide6`. They use no account
and no network.

## Try the interface

```sh
demo/run.sh
```

The demo runs with a fake engine and generated covers in a throwaway home
folder. `scripts/regenerer-visuels.sh` rebuilds every picture: it needs
rsvg-convert for the icon and the card shown on shared links, and Xvfb and
ImageMagick for the screenshots. The look is described in
[docs/design.md](docs/design.md).

## Rules

- A change to the look does not change the behaviour.
- New web sources are plugins. The core does not name them. See
  [docs/sources.md](docs/sources.md).
- No telemetry, no bundled proprietary file, no way around DRM.
- Public text is in English. Translations live in `quickshell/sillage/lang/`.
- One subject per commit, written `type: subject`.
- CI actions are pinned by tag; pin by SHA before a release.
