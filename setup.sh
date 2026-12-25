#!/usr/bin/env bash
set -euo pipefail

# ──────────────────────────────────────────────────────────────
# Post-install setup script for Arch Linux & macOS
# Detects the OS and uses the appropriate package manager
#   Linux: yay (AUR helper)
#   macOS: Homebrew
# Stows the correct dotfiles per platform while preserving saved settings.
# Omarchy Quattro uses scripts/restore-omarchy for its directory links.
# ──────────────────────────────────────────────────────────────

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OS="$(uname -s)"
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

info()  { echo -e "${GREEN}[INFO]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }
section() { echo -e "\n${BLUE}── $* ──${NC}"; }

# ══════════════════════════════════════════════════════════════
#  Package Manager Setup
# ══════════════════════════════════════════════════════════════

install_yay() {
    if command -v yay &>/dev/null; then
        info "yay is already installed"
        return
    fi
    info "Installing yay..."
    sudo pacman -S --needed --noconfirm base-devel git
    tmpdir=$(mktemp -d)
    git clone https://aur.archlinux.org/yay.git "$tmpdir/yay"
    (cd "$tmpdir/yay" && makepkg -si --noconfirm)
    rm -rf "$tmpdir"
    info "yay installed successfully"
}

install_homebrew() {
    if command -v brew &>/dev/null; then
        info "Homebrew is already installed"
        return
    fi
    info "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    # Add brew to PATH for the rest of this script
    eval "$(/opt/homebrew/bin/brew shellenv)"
    info "Homebrew installed successfully"
}

# ══════════════════════════════════════════════════════════════
#  Package Installation
# ══════════════════════════════════════════════════════════════

install_packages_linux() {
    local packages=(
        # Shell & terminal
        zsh
        kitty
        fzf
        zoxide
        eza
        yazi
        starship
        stow

        # Browsers
        google-chrome
        zen-browser-bin

        # Apps
        slack-desktop

        # Dev
        neovim
        git
        git-lfs
    )

    info "Installing packages via yay..."
    yay -S --needed --noconfirm "${packages[@]}"
    info "Packages installed"
}

install_packages_mac() {
    local formulae=(
        # Shell & terminal
        zsh
        fzf
        zoxide
        eza
        yazi
        starship
        stow
        autojump
        nvm
        neovim
        git
        git-lfs
    )

    local casks=(
        kitty
        alacritty
        ghostty
        google-chrome
        zen-browser
        slack
        nikitabobko/tap/aerospace
    )

    info "Installing formulae via Homebrew..."
    brew install "${formulae[@]}" || true

    info "Installing casks via Homebrew..."
    for cask in "${casks[@]}"; do
        brew install --cask "$cask" 2>/dev/null || brew install "$cask" 2>/dev/null || warn "Could not install $cask, skipping"
    done

    info "Packages installed"
}

# ══════════════════════════════════════════════════════════════
#  Shell Dependencies (cross-platform)
# ══════════════════════════════════════════════════════════════

install_shell_deps() {
    # fzf-tab
    local fzf_tab_dir="$HOME/Documents/fzf-tab"
    if [[ -d "$fzf_tab_dir" ]]; then
        info "fzf-tab already cloned"
    else
        info "Cloning fzf-tab..."
        mkdir -p "$HOME/Documents"
        git clone https://github.com/Aloxaf/fzf-tab "$fzf_tab_dir"
        info "fzf-tab installed to $fzf_tab_dir"
    fi

    # atuin
    if command -v atuin &>/dev/null || [[ -f "$HOME/.atuin/bin/atuin" ]]; then
        info "atuin is already installed"
    else
        info "Installing atuin..."
        curl -sSf https://setup.atuin.sh | bash
        info "atuin installed"
    fi
}

# ══════════════════════════════════════════════════════════════
#  Default Shell
# ══════════════════════════════════════════════════════════════

set_default_shell() {
    if [[ "$SHELL" == *"zsh"* ]]; then
        info "zsh is already the default shell"
        return
    fi
    info "Setting zsh as default shell..."
    chsh -s "$(which zsh)"
    info "Default shell set to zsh (takes effect on next login)"
}

# ══════════════════════════════════════════════════════════════
#  Verify Dependencies for Stow Packages
# ══════════════════════════════════════════════════════════════

# Maps a stow package name to the command it requires.
# Packages not listed here have no binary dependency (e.g. themes-mac, bin).
pkg_to_cmd() {
    case "$1" in
        kitty)       echo "kitty" ;;
        alacritty)   echo "alacritty" ;;
        ghostty)     echo "ghostty" ;;
        git)         echo "git" ;;
        nvim)        echo "nvim" ;;
        starship)    echo "starship" ;;
        eza)         echo "eza" ;;
        yazi)        echo "yazi" ;;
        zsh|zsh-mac) echo "zsh" ;;
        hypr)        echo "Hyprland" ;;
        aerospace)   echo "aerospace" ;;
        sketchybar)  echo "sketchybar" ;;
        *)           echo "" ;;  # no dependency to check
    esac
}

verify_stow_deps() {
    local packages=("$@")
    local missing=()

    for pkg in "${packages[@]}"; do
        local cmd
        cmd=$(pkg_to_cmd "$pkg")
        if [[ -n "$cmd" ]] && ! command -v "$cmd" &>/dev/null; then
            missing+=("$pkg -> $cmd")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        warn "The following stow packages have missing dependencies:"
        for m in "${missing[@]}"; do
            warn "  $m"
        done
        echo ""
        read -rp "Continue stowing anyway? [y/N] " answer
        if [[ ! "$answer" =~ ^[Yy]$ ]]; then
            error "Aborting. Install missing dependencies and re-run."
        fi
    else
        info "All stow package dependencies verified"
    fi
}

# ══════════════════════════════════════════════════════════════
#  Stow Dotfiles
# ══════════════════════════════════════════════════════════════

stow_dotfiles() {
    local stow_packages=()

    # Shared packages (both platforms)
    local shared_packages=(
        kitty
        alacritty
        ghostty
        git
        nvim
        starship
        eza
        yazi
        bash
        bin
    )

    if [[ "$OS" == "Linux" ]]; then
        stow_packages=(
            "${shared_packages[@]}"
            zsh
        )
        if command -v omarchy &>/dev/null && [[ -f /usr/share/omarchy/shell/shell.qml ]]; then
            info "Quattro: Hyprland and shell settings will use restore-omarchy"
        else
            warn "Omarchy Quattro is required to restore the Linux desktop configuration"
        fi
    elif [[ "$OS" == "Darwin" ]]; then
        stow_packages=(
            "${shared_packages[@]}"
            zsh-mac
            aerospace
            sketchybar
            themes-mac
        )
    fi

    # Verify all required tools are installed before stowing
    verify_stow_deps "${stow_packages[@]}"

    cd "$DOTFILES_DIR"

    info "Stowing dotfiles with --adopt..."
    for pkg in "${stow_packages[@]}"; do
        if [[ -d "$DOTFILES_DIR/$pkg" ]]; then
            info "  Stowing: $pkg"
            # Adoption brings fresh install files into the package. Restore
            # the saved working copy afterward, including uncommitted edits,
            # rather than resetting the whole repository to a Git revision.
            local package_snapshot
            package_snapshot=$(mktemp -d)
            cp -a "$DOTFILES_DIR/$pkg/." "$package_snapshot/"
            stow --adopt "$pkg" 2>/dev/null || warn "  Failed to stow $pkg, skipping"
            cp -a "$package_snapshot/." "$DOTFILES_DIR/$pkg/"
            rm -rf "$package_snapshot"
        else
            warn "  Package dir not found: $pkg, skipping"
        fi
    done

    if [[ "$OS" == "Linux" ]] && command -v omarchy &>/dev/null && [[ -f /usr/share/omarchy/shell/shell.qml ]]; then
        info "Restoring Omarchy Quattro settings and plugins..."
        "$DOTFILES_DIR/scripts/restore-omarchy"
    fi

    # ── Post-stow symlinks (platform-agnostic) ────────────
    # eza theme.yml must point to the omarchy current theme.
    # We create this after stow because the target path uses $HOME
    # which differs between macOS (/Users/x) and Linux (/home/x).
    local eza_theme="$HOME/.config/eza/theme.yml"
    local eza_target="$HOME/.config/omarchy/current/eza-theme.yml"
    if [[ "$OS" == "Linux" ]] && [[ -f "$HOME/.local/state/omarchy/current/theme/eza-theme.yml" ]]; then
        eza_target="$HOME/.local/state/omarchy/current/theme/eza-theme.yml"
    fi
    if [[ -f "$eza_target" || -L "$eza_target" ]]; then
        ln -sf "$eza_target" "$eza_theme"
        info "Linked eza theme.yml -> $eza_target"
    else
        warn "eza theme target not found: $eza_target"
    fi
}

# ══════════════════════════════════════════════════════════════
#  Linux Machine Tweaks (chassis-aware, idempotent)
# ══════════════════════════════════════════════════════════════
#
# Writes Hyprland extras into ~/.local/state/omarchy/toggles/hypr/
# which Omarchy's stock hyprland.lua already requires (Lua files only,
# as of Omarchy 4 "Quattro"), so no stowed config file is touched.
# System-level tweaks are applied via sudo with grep-guards and
# timestamped backups.
#
# Non-interactive overrides (set before running):
#   CHASSIS=laptop|desktop
#   WANT_CHROME_AUTOSTART=1|0
# ──────────────────────────────────────────────────────────────

TOGGLES_DIR="$HOME/.local/state/omarchy/toggles/hypr"

prompt_chassis() {
    if [[ -n "${CHASSIS:-}" ]]; then
        info "Chassis (from env): $CHASSIS"
        return
    fi
    echo ""
    echo "What kind of machine is this?"
    select choice in "laptop" "desktop"; do
        case "$choice" in
            laptop|desktop) CHASSIS=$choice; break ;;
            *)              echo "Pick 1 or 2." ;;
        esac
    done
    info "Chassis: $CHASSIS"
}

prompt_chrome_autostart() {
    if [[ -n "${WANT_CHROME_AUTOSTART:-}" ]]; then
        info "Chrome autostart (from env): $WANT_CHROME_AUTOSTART"
        return
    fi
    echo ""
    read -rp "Autostart Google Chrome at login? [y/N] " ans
    if [[ "$ans" =~ ^[Yy]$ ]]; then
        WANT_CHROME_AUTOSTART=1
    else
        WANT_CHROME_AUTOSTART=0
    fi
}

write_hypr_extras() {
    mkdir -p "$TOGGLES_DIR"

    # Omarchy 4 (Quattro) switched Hyprland config to Lua. Its toggles loader
    # requires *.lua only, so *.conf files here are silently ignored. Drop any
    # left over from a pre-Quattro run of this script.
    rm -f "$TOGGLES_DIR/10-bootstrap-chrome.conf" "$TOGGLES_DIR/20-bootstrap-laptop.conf"

    local chrome_lua="$TOGGLES_DIR/10-bootstrap-chrome.lua"
    if [[ "$WANT_CHROME_AUTOSTART" == "1" ]]; then
        cat > "$chrome_lua" <<'EOF'
-- Generated by ~/.dotfiles/setup.sh — Chrome autostart at login.
-- Delete this file (or re-run setup.sh and answer no) to disable.
o.launch_on_start("google-chrome-stable")
EOF
        info "Wrote $chrome_lua"
    elif [[ -f "$chrome_lua" ]]; then
        rm -f "$chrome_lua"
        info "Removed $chrome_lua (autostart disabled)"
    fi

    # Omarchy's default/hypr/nvidia.lua gates these behind o.shell_succeeds(),
    # which does not fire during Hyprland's config parse, so NVIDIA VA-API
    # decode silently breaks. Set them explicitly; values match what Omarchy
    # would set on a GSP-capable card.
    local nvidia_lua="$TOGGLES_DIR/30-nvidia-env.lua"
    if command -v omarchy-hw-nvidia >/dev/null 2>&1 && omarchy-hw-nvidia >/dev/null 2>&1; then
        cat > "$nvidia_lua" <<'EOF'
-- Generated by ~/.dotfiles/setup.sh — NVIDIA environment.
-- Explicit because Omarchy's default/hypr/nvidia.lua gates these behind
-- o.shell_succeeds(), which does not fire during Hyprland's config parse.
-- Harmless if Omarchy's detection starts working: identical values.
hl.env("NVD_BACKEND", "direct")
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
EOF
        info "Wrote $nvidia_lua"
    elif [[ -f "$nvidia_lua" ]]; then
        rm -f "$nvidia_lua"
        info "Removed $nvidia_lua (no NVIDIA GPU)"
    fi

    local laptop_lua="$TOGGLES_DIR/20-bootstrap-laptop.lua"
    if [[ "$CHASSIS" == "laptop" ]]; then
        cat > "$laptop_lua" <<'EOF'
-- Generated by ~/.dotfiles/setup.sh — laptop-only Hyprland overrides.
-- Delete this file (or re-run setup.sh as desktop) to disable.

-- Disable internal display when lid closes; re-enable on open.
-- NOTE: Omarchy 4 ships its own lid handling (omarchy-system-lid-close /
-- omarchy-hyprland-monitor-clamshell). These unbinds replace it; drop this
-- block if you'd rather use Omarchy's clamshell behaviour.
hl.unbind("switch:on:Lid Switch")
hl.unbind("switch:off:Lid Switch")
o.bind("switch:on:Lid Switch", nil, 'hyprctl keyword monitor "eDP-1, disable"', { locked = true })
o.bind("switch:off:Lid Switch", nil, 'hyprctl keyword monitor "eDP-1, preferred, auto, 1"', { locked = true })

-- Power button => shutdown (instead of the Omarchy power menu).
hl.unbind("XF86PowerOff")
o.bind("XF86PowerOff", "Shutdown", "omarchy-system-shutdown", { locked = true })
EOF
        info "Wrote $laptop_lua"
    elif [[ -f "$laptop_lua" ]]; then
        rm -f "$laptop_lua"
        info "Removed $laptop_lua (desktop chassis)"
    fi
}

disable_sddm_autologin() {
    local sddm=/etc/sddm.conf.d/autologin.conf
    if [[ ! -f "$sddm" ]]; then
        info "$sddm not present — skipping"
        return
    fi
    if ! sudo grep -qE '^(User|Session)=' "$sddm" 2>/dev/null; then
        info "SDDM autologin already disabled — skipping"
        return
    fi
    local bak="$sddm.bak.$(date +%Y%m%d-%H%M%S)"
    sudo cp "$sddm" "$bak"
    sudo sed -i -E 's/^(User=|Session=)/#\1/' "$sddm"
    info "Disabled SDDM autologin in $sddm (backup: $bak)"
}

enroll_tpm_luks() {
    local luks_dev
    luks_dev=$(lsblk -o NAME,FSTYPE -nr 2>/dev/null | awk '$2=="crypto_LUKS"{print "/dev/"$1; exit}')
    if [[ -z "$luks_dev" ]]; then
        info "No LUKS device detected — skipping TPM enroll"
        return
    fi
    if ! command -v systemd-cryptenroll &>/dev/null; then
        warn "systemd-cryptenroll not available — skipping TPM enroll"
        return
    fi
    if sudo systemd-cryptenroll "$luks_dev" 2>/dev/null | grep -q tpm2; then
        info "TPM2 already enrolled on $luks_dev — skipping"
        return
    fi
    echo ""
    read -rp "Enroll TPM2 auto-unlock on $luks_dev? (skips LUKS password at boot) [y/N] " ans
    if [[ "$ans" =~ ^[Yy]$ ]]; then
        sudo systemd-cryptenroll --tpm2-device=auto "$luks_dev"
        info "TPM2 enrolled on $luks_dev"
    else
        info "Skipped TPM enroll"
    fi
}

apply_machine_tweaks() {
    prompt_chassis
    prompt_chrome_autostart
    write_hypr_extras
    disable_sddm_autologin
    enroll_tpm_luks
}

# ══════════════════════════════════════════════════════════════
#  iPhone Clipboard Bridge (Linux)
# ══════════════════════════════════════════════════════════════
#
# A tiny HTTP endpoint that iPhone Back Tap Shortcuts talk to:
#   POST /clip  -> sets the Wayland clipboard (text or image)
#   GET  /clip  -> returns the Wayland clipboard as text
# Every request needs the bearer token in ~/.config/clip-bridge/token.
# Runs as a systemd user service; ufw only lets it in over Tailscale.
#
# Non-interactive override (set before running):
#   WANT_CLIP_BRIDGE=1|0
# ──────────────────────────────────────────────────────────────

CLIP_BRIDGE_PORT=7655

prompt_clip_bridge() {
    if [[ -n "${WANT_CLIP_BRIDGE:-}" ]]; then
        info "Clipboard bridge (from env): $WANT_CLIP_BRIDGE"
        return
    fi
    echo ""
    read -rp "Set up the iPhone clipboard bridge (Back Tap Shortcuts over Tailscale)? [y/N] " ans
    if [[ "$ans" =~ ^[Yy]$ ]]; then
        WANT_CLIP_BRIDGE=1
    else
        WANT_CLIP_BRIDGE=0
    fi
}

setup_clip_bridge() {
    prompt_clip_bridge
    local bin="$HOME/.local/bin/clip-bridge"
    local unit="$HOME/.config/systemd/user/clip-bridge.service"
    local token_file="$HOME/.config/clip-bridge/token"

    if [[ "$WANT_CLIP_BRIDGE" != "1" ]]; then
        if [[ -f "$unit" ]]; then
            systemctl --user disable --now clip-bridge.service 2>/dev/null || true
            rm -f "$unit" "$bin"
            systemctl --user daemon-reload
            info "Removed clipboard bridge (token kept at $token_file)"
        fi
        return
    fi

    yay -S --needed --noconfirm wl-clipboard libnotify

    mkdir -p "$(dirname "$bin")" "$(dirname "$unit")" "$(dirname "$token_file")"
    if [[ ! -s "$token_file" ]]; then
        (umask 077 && head -c 32 /dev/urandom | base64 | tr -d '/+=' > "$token_file")
        info "Generated token at $token_file"
    fi

    cat > "$bin" <<'EOF'
#!/usr/bin/env python3
# Generated by ~/.dotfiles/setup.sh — clipboard bridge for iPhone Back Tap Shortcuts.
# POST /clip sets the Wayland clipboard; GET /clip returns it as text.
import hmac
import os
import subprocess
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

with open(os.path.expanduser("~/.config/clip-bridge/token")) as f:
    EXPECTED = f"Bearer {f.read().strip()}".encode()
PORT = int(os.environ.get("CLIP_BRIDGE_PORT", "7655"))
MAX_BYTES = 20 * 1024 * 1024


def notify(body):
    try:
        subprocess.run(["notify-send", "-a", "Clipboard", "Copied from iPhone", body], check=False)
    except FileNotFoundError:
        pass


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, body=b""):
        self.send_response(code)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def allowed(self):
        if self.path != "/clip":
            self.reply(404)
            return False
        if not hmac.compare_digest(self.headers.get("Authorization", "").encode(), EXPECTED):
            self.reply(401)
            return False
        return True

    def do_POST(self):
        if not self.allowed():
            return
        length = int(self.headers.get("Content-Length") or 0)
        if not 0 < length <= MAX_BYTES:
            return self.reply(413 if length else 400)
        data = self.rfile.read(length)
        mime = self.headers.get("Content-Type", "").split(";")[0].strip()
        if mime.startswith("image/"):
            subprocess.run(["wl-copy", "--type", mime], input=data, check=True)
            notify("Image")
        else:
            subprocess.run(["wl-copy"], input=data, check=True)
            notify(data.decode("utf-8", "replace")[:120])
        self.reply(204)

    def do_GET(self):
        if not self.allowed():
            return
        out = subprocess.run(["wl-paste", "--no-newline", "--type", "text"], capture_output=True)
        self.reply(200, out.stdout if out.returncode == 0 else b"")


ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
EOF
    chmod +x "$bin"
    info "Wrote $bin"

    cat > "$unit" <<EOF
# Generated by ~/.dotfiles/setup.sh — iPhone clipboard bridge.
[Unit]
Description=Clipboard bridge for iPhone Back Tap Shortcuts
After=graphical-session.target
PartOf=graphical-session.target

[Service]
Environment=CLIP_BRIDGE_PORT=$CLIP_BRIDGE_PORT
ExecStart=%h/.local/bin/clip-bridge
Restart=on-failure

[Install]
WantedBy=graphical-session.target
EOF
    info "Wrote $unit"

    systemctl --user daemon-reload
    systemctl --user enable clip-bridge.service
    systemctl --user restart clip-bridge.service
    info "clip-bridge.service enabled and running"

    if command -v ufw &>/dev/null; then
        sudo ufw allow in on tailscale0 to any port "$CLIP_BRIDGE_PORT" proto tcp \
            || warn "Could not add ufw rule for port $CLIP_BRIDGE_PORT on tailscale0"
    fi

    local host
    host=$(tailscale status --json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))' 2>/dev/null || true)
    info "Shortcut URL:   http://${host:-<tailscale-name>}:$CLIP_BRIDGE_PORT/clip"
    info "Shortcut token: Authorization: Bearer $(cat "$token_file")"
}

# ══════════════════════════════════════════════════════════════
#  macOS Extras
# ══════════════════════════════════════════════════════════════

setup_mac_extras() {
    # Set up NVM directory
    if [[ ! -d "$HOME/.nvm" ]]; then
        mkdir -p "$HOME/.nvm"
        info "Created ~/.nvm directory"
    fi

    # Offer display switcher setup
    if [[ -f "$DOTFILES_DIR/setup-display-switcher.sh" ]]; then
        info "Display switcher available. Run separately if needed:"
        info "  $DOTFILES_DIR/setup-display-switcher.sh --auto"
    fi
}

# ══════════════════════════════════════════════════════════════
#  Main
# ══════════════════════════════════════════════════════════════

main() {
    if [[ ${1:-} == "--omarchy-only" ]]; then
        shift
        "$DOTFILES_DIR/scripts/restore-omarchy" "$@"
        return
    fi
    if [[ ${1:-} == "--clip-bridge-only" ]]; then
        WANT_CLIP_BRIDGE=1
        setup_clip_bridge
        return
    fi
    info "Starting post-install setup from $DOTFILES_DIR"
    info "Detected OS: $OS"

    # ── Package manager ───────────────────────────────────────
    section "Package Manager"
    if [[ "$OS" == "Linux" ]]; then
        install_yay
    elif [[ "$OS" == "Darwin" ]]; then
        install_homebrew
    else
        error "Unsupported OS: $OS"
    fi

    # ── Packages ──────────────────────────────────────────────
    section "Packages"
    if [[ "$OS" == "Linux" ]]; then
        install_packages_linux
    elif [[ "$OS" == "Darwin" ]]; then
        install_packages_mac
    fi

    # ── Shell deps (fzf-tab, atuin) ──────────────────────────
    section "Shell Dependencies"
    install_shell_deps

    # ── Default shell ─────────────────────────────────────────
    section "Default Shell"
    set_default_shell

    # ── Stow ──────────────────────────────────────────────────
    section "Stow Dotfiles"
    stow_dotfiles

    # ── Platform extras ───────────────────────────────────────
    if [[ "$OS" == "Darwin" ]]; then
        section "macOS Extras"
        setup_mac_extras
    elif [[ "$OS" == "Linux" ]]; then
        if command -v omarchy &>/dev/null; then
            section "Extensions, Themes and VS Code"
            "$DOTFILES_DIR/scripts/setup-extensions" || warn "Some extensions failed; rerun scripts/setup-extensions"
        fi

        section "Linux Machine Tweaks"
        apply_machine_tweaks

        section "iPhone Clipboard Bridge"
        setup_clip_bridge
    fi

    echo ""
    info "Setup complete! Restart your terminal or run: exec zsh"
}

main "$@"
