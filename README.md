# Dotfiles

Personal Linux and macOS settings.

After a fresh Omarchy install, open an agent in this folder and ask it to set up the machine; it follows [AGENTS.md](AGENTS.md).

For the current Omarchy Quattro desktop, see [restore instructions](OMARCHY-QUATTRO.md). Run `./setup.sh --omarchy-only` to restore just the saved desktop configuration.

On CachyOS with Hyprland and Noctalia, use `./scripts/setup-cachyos`. See [CachyOS desktop](CACHYOS.md).

The full `./setup.sh` installs platform dependencies, links shared dotfiles and offers machine-specific setup. macOS uses the separate `themes-mac` and SketchyBar packages.

On Linux, `./setup.sh --clip-bridge-only` sets up copy and paste with an iPhone
via Back Tap over Tailscale. See [iPhone clipboard bridge](IPHONE-CLIPBOARD.md).

## Window manager alternatives

Yabai is the Mac window manager. The monitor menu's **Yabai** section has
**Restart**, which rediscovers every window (use it when an app looks floating
but won't tile, or its bar icon is missing) and starts yabai after a quit, and
**Quit**, which stops yabai and skhd and leaves apps open. AeroSpace's config is
kept; `./wm.sh use aerospace` still switches to it from a terminal.

Both SketchyBar profiles show CPU temperature beside CPU usage with a thermometer
icon and a history trace matching the CPU widget's layout and color bands.
The reader reuses `/Applications/Stats.app/Contents/Resources/smc` from the
installed Stats app. It samples the CPU die-average sensor (`TCMb`, verified on
the M4 Pro) every five seconds, displays rounded Celsius, and shows `—` when a
reading is unavailable. No separate temperature Homebrew package is needed.
