# CachyOS desktop

The Omarchy keys, look and workspaces on CachyOS's Hyprland, with Noctalia as the shell.

- `hypr-cachyos/.config/hypr`: Hyprland settings. `monitors.lua` and `input.lua` are links to the
  Omarchy versions in `hypr/`, so a change there applies to both systems.
- `noctalia/.config/noctalia`: the bar. Changes made in Noctalia's settings window are saved in
  `~/.local/state/noctalia/settings.toml` instead and win over this file.
- `noctalia/.config/kitty/themes/cachyos.conf`: terminal transparency and cursor trail.
- `zsh`, `kitty`, `nvim`, `starship`, `yazi` and `git`: shared with Omarchy.
- `extensions/packages-cachyos.txt`: apps.

```sh
git clone https://github.com/nsitapara/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./scripts/setup-cachyos --check       # change nothing, show what's missing
./scripts/setup-cachyos               # link settings; old ones go to ~/.local/state/dotfiles-backups/cachyos
./scripts/setup-cachyos --packages    # install apps, lists AUR ones for review
hyprctl reload && noctalia msg config-reload
```

Then, by hand:

```sh
sudo ./scripts/setup-cachyos-drives                      # mount the two data drives at boot
noctalia msg plugins enable felipeartur/ai-usagebar      # AI usage in the bar
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user flathub com.stremio.Stremio
# Let LocalSend receive files, from the local network only (use your own range):
sudo ufw allow from 192.168.1.0/24 to any port 53317 proto tcp comment LocalSend
sudo ufw allow from 192.168.1.0/24 to any port 53317 proto udp comment LocalSend
# DLSS Updater isn't on Flathub: download the .flatpak from
# https://github.com/Recol/DLSS-Updater/releases and `flatpak install --user` it.
```

To unlock the keyring at login, so apps don't ask for its password, add the two
`pam_gnome_keyring` lines to `/etc/pam.d/greetd` (back it up first). The leading `-` and
`optional` mean a missing keyring can't block the login:

```
auth       include      system-local-login
-auth      optional     pam_gnome_keyring.so
account    include      system-local-login
session    include      system-local-login
-session   optional     pam_gnome_keyring.so auto_start
```

If it still asks, tick "Automatically unlock this keyring whenever I'm logged in" once.

Wallpapers go in `~/Pictures/Wallpapers`, and Super+Ctrl+W picks one. The theme's own are in
`backgrounds/` of the `catppuccin-dark` repository in `extensions/themes.txt`.

Super+K lists every key. A key for an app that isn't installed shows a notification.

## Omarchy keys without an equivalent here

Left out as unused: Typora, PyCharm, Obsidian, cliamp and 1Password.

Screen recording, OCR, dictation, reminders, sharing, transcoding, agents, the Quake console,
minimize to dock, monitor scaling, per-window transparency and the numbered bar panels.
Omacast (Super+Space) is Noctalia's launcher and Fathom (Ctrl+Tab) its window switcher.
