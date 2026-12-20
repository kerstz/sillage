# Examples

`install.sh` never applies these. Read them, then copy what you want.

| File | What it does |
| --- | --- |
| `hyprland.conf` | floats and centres the window, binds a key |
| `pipewire-rates.conf` | allows 44.1 to 96 kHz without resampling |
| `sillage.service` | opens Sillage when your session starts |
| `desktop/` | adds Sillage to your applications menu, with its icon |

For the menu entry, after `install.sh`:

```sh
mkdir -p ~/.local/share/applications ~/.local/share/icons
cp contrib/desktop/sillage.desktop ~/.local/share/applications/
cp -r contrib/desktop/icons/hicolor ~/.local/share/icons/
```

`install.sh --uninstall` does not remove these files: delete
`sillage.desktop`, and the files named `sillage.*` and `sillage-symbolic.svg`
under `~/.local/share/icons/hicolor`.
