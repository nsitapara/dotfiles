# CachyOS desktop

The Omarchy keys, look and workspaces on CachyOS's Hyprland, with Noctalia as the shell.

- `hypr-cachyos/.config/hypr`: Hyprland settings. `monitors.lua` and `input.lua` are links to the
  Omarchy versions in `hypr/`, so a change there applies to both systems.
- `noctalia/.config/noctalia`: the bar. Changes made in Noctalia's settings window are saved in
  `~/.local/state/noctalia/settings.toml` instead and win over this file.
- `extensions/packages-cachyos.txt`: apps.

```sh
git clone https://github.com/nsitapara/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./scripts/setup-cachyos --check       # change nothing, show what's missing
./scripts/setup-cachyos               # link settings; old ones go to ~/.local/state/dotfiles-backups/cachyos
./scripts/setup-cachyos --packages    # install apps, lists AUR ones for review
hyprctl reload && noctalia msg config-reload
```

Super+K lists every key. A key for an app that isn't installed shows a notification.

## Omarchy keys without an equivalent here

Screen recording, OCR, dictation, reminders, sharing, transcoding, agents, the Quake console,
minimize to dock, monitor scaling, per-window transparency and the numbered bar panels.
Omacast (Super+Space) is Noctalia's launcher and Fathom (Ctrl+Tab) its window switcher.
