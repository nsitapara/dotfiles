#!/usr/bin/env python3
"""Event-driven SketchyBar media bridge backed by `media-control stream`.

On macOS 15.4+, SketchyBar's built-in `media_change` event and `nowplaying-cli`
no longer receive Now Playing updates from MediaRemote. `media-control stream`
blocks until playback changes (0% idle CPU) and emits JSON lines.
"""

from __future__ import annotations

import atexit
import base64
import hashlib
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time

# SbarLua puts a 60-second alarm on exec children. This is a persistent provider.
signal.alarm(0)

ALLOWED_BUNDLES = {
    "com.jpochyla.psst",
    "com.spotify.client",
    "com.apple.Music",
}

EVENT_NAME = "media_control_change"
CACHE_DIR = os.path.join(tempfile.gettempdir(), "sketchybar-media-artwork")
PID_FILE = os.path.join(tempfile.gettempdir(), "sketchybar-media-stream.pid")


def claim_single_instance() -> None:
    try:
        with open(PID_FILE, "r") as f:
            old_pid = int(f.read().strip())
        if old_pid > 1 and old_pid != os.getpid():
            os.kill(old_pid, signal.SIGTERM)
    except Exception:
        pass
    with open(PID_FILE, "w") as f:
        f.write(str(os.getpid()))


def find_bin(name: str) -> str | None:
    for prefix in ("/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"):
        candidate = os.path.join(prefix, name)
        if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return shutil.which(name)


def save_artwork(b64_data: str, last_hash: str | None, last_path: str | None) -> tuple[str | None, str | None]:
    if not b64_data:
        return None, last_path
    digest = hashlib.sha1(b64_data.encode("ascii", "ignore")).hexdigest()[:12]
    if digest == last_hash and last_path and os.path.exists(last_path):
        return digest, last_path

    os.makedirs(CACHE_DIR, exist_ok=True)
    raw_path = os.path.join(CACHE_DIR, f"raw-{digest}.img")
    out_path = os.path.join(CACHE_DIR, f"cover-{digest}.jpg")
    try:
        with open(raw_path, "wb") as f:
            f.write(base64.b64decode(b64_data))
        subprocess.run(
            ["/usr/bin/sips", "-s", "format", "jpeg", "-z", "56", "56", raw_path, "--out", out_path],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=True,
        )
    except Exception:
        return last_hash, last_path
    finally:
        try:
            os.remove(raw_path)
        except OSError:
            pass

    if last_path and last_path != out_path:
        try:
            os.remove(last_path)
        except OSError:
            pass
    return digest, out_path


def trigger(sketchybar: str, playing: bool, artist: str, title: str, artwork: str, bundle: str) -> None:
    subprocess.run(
        [
            sketchybar,
            "--trigger",
            EVENT_NAME,
            f"PLAYING={'true' if playing else 'false'}",
            f"ARTIST={artist}",
            f"TITLE={title}",
            f"ARTWORK={artwork}",
            f"BUNDLE={bundle}",
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def main() -> int:
    claim_single_instance()
    media_control = find_bin("media-control")
    sketchybar = find_bin("sketchybar")
    if not media_control or not sketchybar:
        return 0

    proc: subprocess.Popen[str] | None = None
    stopping = False

    def cleanup(*_args: object) -> None:
        nonlocal stopping
        stopping = True
        if proc is not None and proc.poll() is None:
            try:
                proc.terminate()
                proc.wait(timeout=1.5)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass

    atexit.register(cleanup)
    signal.signal(signal.SIGTERM, lambda *a: (cleanup(), sys.exit(0)))
    signal.signal(signal.SIGINT, lambda *a: (cleanup(), sys.exit(0)))

    last_state: tuple[bool, str, str, str, str] | None = None
    last_art_hash: str | None = None
    last_art_path: str | None = None

    while not stopping:
        proc = subprocess.Popen(
            [media_control, "stream", "--no-diff"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
        )

        assert proc.stdout is not None
        for line in proc.stdout:
            if stopping:
                break
            line = line.strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
            except json.JSONDecodeError:
                continue

            payload = msg.get("payload")
            if not isinstance(payload, dict) or not payload:
                state = (False, "", "", "", "")
                if state != last_state:
                    last_state = state
                    trigger(sketchybar, False, "", "", "", "")
                continue

            bundle = str(payload.get("bundleIdentifier") or "")
            if bundle not in ALLOWED_BUNDLES:
                if last_state and last_state[0]:
                    last_state = (False, "", "", "", "")
                    trigger(sketchybar, False, "", "", "", "")
                continue

            playing = bool(payload.get("playing"))
            artist = str(payload.get("artist") or "")
            title = str(payload.get("title") or "")
            art_b64 = payload.get("artworkData")
            if isinstance(art_b64, str) and art_b64:
                last_art_hash, last_art_path = save_artwork(art_b64, last_art_hash, last_art_path)
            artwork = last_art_path or ""

            state = (playing, artist, title, artwork, bundle)
            if state == last_state:
                continue
            last_state = state
            trigger(sketchybar, playing, artist, title, artwork, bundle)

        try:
            proc.wait(timeout=1.0)
        except Exception:
            pass
        if not stopping:
            time.sleep(2.0)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
