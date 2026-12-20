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
folder. `demo/capture.sh` rebuilds the screenshots and needs Xvfb and
ImageMagick; `demo/social.sh` then draws the card shown on shared links and
needs rsvg-convert. The look is described in [docs/design.md](docs/design.md).

## Rules

- A change to the look does not change the behaviour.
- New web sources are plugins. The core does not name them. See
  [docs/sources.md](docs/sources.md).
- No telemetry, no bundled proprietary file, no way around DRM.
- Public text is in English. Translations live in `quickshell/sillage/lang/`.
- One subject per commit, written `type: subject`.
- CI actions are pinned by tag; pin by SHA before a release.
