# CachyOS desktop

The Omarchy keys, look and workspaces on CachyOS's Hyprland, with Noctalia as the shell.

- `hypr-cachyos/.config/hypr`: Hyprland settings. `monitors.lua` and `input.lua` are links to the
  Omarchy versions in `hypr/`, so a change there applies to both systems.
- `noctalia/.config/noctalia`: the bar. Changes made in Noctalia's settings window are saved in
  `~/.local/state/noctalia/settings.toml` instead and win over this file.
- `noctalia/.config/kitty/themes/cachyos.conf`: terminal transparency and cursor trail.
- `zsh`, `kitty`, `nvim`, `starship`, `yazi` and `git`: shared with Omarchy.
- `cachyos`: the default browser and terminal, and LocalSend at login.
- `extensions/packages-cachyos.txt`: apps.

Start from CachyOS installed with its Hyprland and Noctalia desktop.

```sh
git clone https://github.com/nsitapara/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./scripts/setup-cachyos --check       # change nothing, show what's missing
./scripts/setup-cachyos --packages    # install apps, lists AUR ones to review and install by hand
./scripts/setup-cachyos               # link settings; old ones go to ~/.local/state/dotfiles-backups/cachyos
./scripts/setup-cachyos-system --check
sudo ./scripts/setup-cachyos-system   # login, keyring, firewall and login shell
hyprctl reload && noctalia msg config-reload
```

`setup-cachyos` also sets up fzf-tab, Gopeed in Zen, the wallpapers, the AI usage plugin and VS Code.
Run it from the desktop, and again after installing VS Code. `setup-cachyos-system` turns on login
without a password; add `--no-autologin` on a laptop or a shared machine.

Then, by hand:

```sh
sudo ./scripts/setup-cachyos-drives    # mount the two data drives at boot, only for this desktop
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user flathub com.stremio.Stremio
# DLSS Updater isn't on Flathub: download the .flatpak from
# https://github.com/Recol/DLSS-Updater/releases and `flatpak install --user` it.
```

A password login unlocks the keyring, so apps don't ask for its password. If it still asks, tick
"Automatically unlock this keyring whenever I'm logged in" once.

For downloads in Gopeed, add its extension to Zen, open Gopeed once and restart Zen. Leave the
extension's remote download off. `setup-cachyos` links the file that connects the two.

Wallpapers go in `~/Pictures/Wallpapers`, and Super+Ctrl+W picks one.

Not saved here, as this repository is public: SSH and GPG keys, `~/.ssh/config` (the `ssh_USB` alias
needs its `USB` host), keyrings, browser profiles and sign-ins. The Antigravity CLI (`agy`) has its
own installer. Monitors (DP-1 and DP-2) and the NVIDIA settings are for this desktop's hardware.

Super+K lists every key. A key for an app that isn't installed shows a notification.

## Omarchy keys without an equivalent here

Left out as unused: Typora, PyCharm, Obsidian, cliamp and 1Password.

Screen recording, OCR, dictation, reminders, sharing, transcoding, agents, the Quake console,
minimize to dock, monitor scaling, per-window transparency and the numbered bar panels.
Omacast (Super+Space) is Noctalia's launcher and Fathom (Ctrl+Tab) its window switcher.
