# Setting up this machine

Personal dotfiles for Omarchy (Arch Linux, Hyprland) and macOS. When asked to set up, restore or
check an Omarchy machine, follow this file. For macOS, use `README.md` and `./setup.sh`.
For CachyOS, use `CACHYOS.md`.

This repository is public. Never commit keys, tokens, passwords, browser data or private hostnames.

## 1. Check first

These change nothing. If both report everything in place, say so and stop.

```sh
cd ~/.dotfiles
git status -sb
./scripts/restore-omarchy --dry-run
./scripts/setup-extensions --check
```

`Already linked` and `Keeping installed plugin` mean done. `Link:`, `Restore plugin:`,
`Restore selected theme:` and `Missing:` mean work to do. If the clone isn't at `~/.dotfiles`, move it.

## 2. Ask before restoring

- **Was the old system possibly compromised?** If so, follow "After a suspected compromise" first.
- **Which apps?** Show `extensions/packages.txt` and remove anything the user no longer wants.
- **Is this the same hardware?** `hypr/.config/hypr/monitors.lua` and the workspaces expect monitors
  on DP-1 and DP-2, and `30-nvidia-env.lua` expects an NVIDIA GPU. Adjust them for other hardware.

## 3. Restore

Restore only what this repository lists: the Omarchy settings, the pinned plugins, and the apps in
`extensions/packages.txt`. Install apps from the Arch and Omarchy repositories. Don't add other
software, and don't reinstall the commented-out apps unless the user asks.

Run from the desktop session, in this order:

```sh
./scripts/setup-extensions    # apps, extra themes, VS Code extensions and settings
./scripts/restore-omarchy     # links settings, installs pinned shell plugins, sets the theme
```

Then link the rest, one package at a time: `git nvim starship eza yazi bash bin`. Preview with
`stow -n -v <package>`. If a fresh default is in the way, move it to a backup, then run
`stow <package>`. Don't use `--adopt`: it replaces the saved file with the fresh one.

- `.zshrc` expects fzf-tab: `git clone https://github.com/Aloxaf/fzf-tab ~/Documents/fzf-tab`.
- Set zsh as the login shell with `chsh -s "$(command -v zsh)"`.
- `setup-extensions` only reports AUR packages. Show the PKGBUILD, then install once approved.
- Super+Shift+N and `upgrade_nuvio` need Nuvio, which isn't installed by these scripts.

`./setup.sh` does most of this in one run, plus login and disk-unlock changes. It prompts, runs
atuin's installer from the network, and uses `--adopt`, so prefer the steps above.

## 4. Things only the user can do

- Sign in to GitHub (`gh auth login`), GitLab (`glab auth login`), browsers, Tailscale and apps.
- Create a new SSH key and add it to GitHub and GitLab.
- Browser extensions: compare with `extensions/browsers.md`.
- Optional: `./setup.sh --clip-bridge-only` ([IPHONE-CLIPBOARD.md](IPHONE-CLIPBOARD.md)) and
  password-free startup ([OMARCHY-PASSWORDLESS.md](OMARCHY-PASSWORDLESS.md)).

## 5. Verify

Repeat step 1, then run `hyprctl configerrors` and `omarchy plugin list`. Report anything still
missing or failing, and don't call the setup complete until both checks are clean.

## After a suspected compromise

- Clone from GitHub onto the new install. Don't copy `~/.dotfiles` or a home folder from the old one.
- Before running any script here, show the user recent commits (`git log --stat`) and explain
  anything that runs commands: `scripts/`, `setup.sh`, shell files, Hyprland `autostart.lua` and
  `bindings.lua`, and Omarchy hooks and plugins.
- Shell plugins and VS Code extensions run with the user's full access. List them and ask which to
  keep. Drop a plugin from `plugins.lock.json` and `shell.json`, and an extension from `extensions/vscode.txt`.
- Restore only documents and media. Don't run programs, scripts, AppImages, installers, Wine prefixes
  or VMs from the old disks, and don't reuse SSH or GPG keys, cloud credentials, tokens, keyrings,
  browser profiles or the `~/.claude`, `~/.codex` and similar folders.
- Revoke old credentials and change passwords from a device known to be clean.

## Saving later changes

```sh
./scripts/restore-omarchy --snapshot     # shell plugin revisions and theme
./scripts/setup-extensions --snapshot    # VS Code extensions and settings
git status --short                       # review, then commit and push
```

Add a new package to `extensions/packages.txt`, or a theme to `extensions/themes.txt`
(`name url commit`). A plugin written here needs an exception in `.gitignore`.
