# gUn — DJ Console for YouTube Music

[![Download](https://img.shields.io/badge/Download-Windows%20%7C%20Linux-e52d3b?style=for-the-badge&logo=github&logoColor=white)](https://github.com/vitoryeso/gUn/releases/latest)
[![Site](https://img.shields.io/badge/Site-gun.vitoryeso.com-1b1b1f?style=for-the-badge&logo=firefox&logoColor=white)](https://gun.vitoryeso.com)
[![License: MIT](https://img.shields.io/badge/License-MIT-c7c7cc?style=for-the-badge)](LICENSE)

gUn is an open-source two-deck DJ console for YouTube Music written in [Ship](https://ship-lang.dev/), with a native Windows desktop app (WebView2 + Python backend) and Linux packages (`.deb`, `.rpm`, AppImage, Flatpak). The full Portuguese documentation is in [README.md](README.md); this is a short English overview.

## Features

- Two decks with rotating platter, hot cues C1–C8, time loops and beat loops (¼–32 beats), Beat Jump (½–16 beats), tempo fader with ±8/16/50% range.
- Real 3-band waveform, local BPM/beat-grid analysis in a Web Worker (IndexedDB cache), and **SYNC/MASTER** beat matching with phase alignment.
- 3-band per-deck EQ + 5-band master EQ, RMS meters, equal-power crossfader, master/output visualizer (HEAT/FFT/SCOPE).
- Independent **MASTER** and **FONE/PFL** outputs (Chrome/Edge `setSinkId`), split cue, PFL delay compensation, routing guide.
- YouTube Music library: songs, artists, albums, EPs, playlists, recents and favorites; rich artist/album/playlist pages; queue (`A SEGUIR`) and local sets.
- Google OAuth 2.0 login (desktop) to list account playlists through YouTube Data API v3.
- PT/EN UI toggle, keyboard shortcuts, accessibility labels, light update check (`GET /api/update`) and optional LAN mode (`--lan` with token auth).

## Run from source

Requirements: Linux x86-64 (glibc ≥ 2.34) with the Ship nightly toolchain on `PATH` (https://ship-lang.dev/download/), recent `yt-dlp`, and network access to YouTube Music/Google hosts.

```sh
ship exec apps/gUn@live      # http://127.0.0.1:8787
ship check apps/gUn@live
```

## Website and downloads

Official landing page: [gun.vitoryeso.com](https://gun.vitoryeso.com) (source in `site/`).

Get the latest installers on the [Releases page](https://github.com/vitoryeso/gUn/releases):

- **Windows 10/11 x64**: `gUnSetup-*.exe` (Inno Setup, per-user) or `gUn-*.msi` (WiX).
- **Linux**: `.deb` (Ubuntu/Debian/Mint/Pop!), `.rpm` (Fedora/RHEL/openSUSE), portable `*.AppImage`, local `*.flatpak` bundle.

See [desktop/README.md](desktop/README.md) for Windows development, code signing (`GUN_CERT_PFX` / `GUN_CERT_PASSWORD`) and SmartScreen notes.

## Versioning and checks

`VERSION` is the single source of truth:

```sh
python tools/bump_version.py --check
python tools/bump_version.py --set 1.4.0
python -m compileall -q desktop tools tests
python -m pytest tests -q
python tools/sync_page.py     # requires ship; skips with a warning otherwise
```

CI runs on Ubuntu and Windows (tests, `bump_version.py --check`, shellcheck, Page.html sync). The release workflow builds `gUn.exe`, Inno/MSI, `.deb`, `.rpm`, AppImage and Flatpak on tags `vX.Y.Z` and attaches them to the GitHub release.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Vitor Yeso.
