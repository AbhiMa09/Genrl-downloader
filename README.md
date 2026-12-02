<p align="center">
  <img src="logo.png" alt="Genrl Downloader Logo" width="140" height="140" />
</p>

<h1 align="center">Genrl Downloader</h1>

<p align="center">
  A local-first desktop app for tracking and downloading anime, movies, and series via qBittorrent.
</p>

---

## Overview

Genrl Downloader syncs your MyAnimeList watchlist (plus optional TMDB movies and series), searches Nyaa or Prowlarr/Torznab indexers, sends torrents to qBittorrent, and organizes finished files into a clean Jellyfin/Plex-ready library using hardlinks when both folders are on the same drive.

It is split into two parts:
- **`core/` (Rust):** `genrl-core` and the `genrl` CLI. Handles SQLite state (WAL mode), rate limiting and circuit breakers for external APIs, MAL OAuth2 PKCE + OS keyring storage, torrent matching, and qBittorrent RPC.
- **`app/` (Flutter Desktop):** Windows and Linux desktop UI with Dashboard, Action Inbox, Queue, Anime Library, Movies, Dramas, Search, Activity, Rules, and Settings.

## Main Features

- **Anime, Movies, and Dramas:** Syncs MAL lists (OAuth2 PKCE or public profile via Jikan) and supports TMDB v3 + Torznab/Prowlarr for movies and live-action series.
- **Rate Limits & Circuit Breakers:** Throttles Nyaa and Jikan requests, caches responses with `ETag`, and pauses jobs in a `blocked` state if an upstream service is down.
- **Action Inbox:** Instead of guessing on low-seeder or ambiguous releases, Genrl pauses the job and asks you in the Inbox (with an option to save a rule for future episodes).
- **Disk Check & qBittorrent Control:** Checks if an episode already exists on disk before queuing, and stops/pauses torrents in qBittorrent once they finish downloading and are filed.
- **Zero-Copy Filing:** Uses hardlinks (or reflinks where supported) when your download and library folders share the same filesystem, falling back to copying if they are on different drives.
- **In-App Update Check:** Checks GitHub Releases on startup (and via **Settings → About**) for newer Windows/Linux builds.

## Platform Support

| Platform | Status | Notes |
| :--- | :--- | :--- |
| **Windows (10/11)** | Supported | Desktop app, NTFS hardlinks, Windows Credential Manager, CLI (`genrl.exe`). |
| **Linux (X11 / Wayland)** | Supported | Desktop app, `libsecret` keyring, GNOME/KDE folder icons, CLI (`genrl`). |
| **macOS** | Planned | Not built in CI yet. |

Prebuilt binaries for Windows and Linux are available on [GitHub Releases](https://github.com/AbhiMa09/Genrl-downloader/releases/latest).

## Building from Source

### Prerequisites
- **Rust:** `1.85+`
- **Flutter:** `3.27+`
- **qBittorrent:** `4.x` or `5.x` with WebUI enabled
- **Linux extra packages:** `clang`, `cmake`, `ninja-build`, `pkg-config`, `libgtk-3-dev`, `libsecret-1-dev`
- **Windows extra tools:** Visual Studio 2022 with the "Desktop development with C++" workload

### Linux
```bash
git clone https://github.com/AbhiMa09/Genrl-downloader.git
cd Genrl-downloader

cd core
cargo test --workspace
cargo install --path crates/genrl-cli --force

cd ../app
flutter config --enable-linux-desktop
flutter test --exclude-tags golden
flutter run -d linux
```

### Windows (PowerShell)
```powershell
git clone https://github.com/AbhiMa09/Genrl-downloader.git
cd Genrl-downloader

cd core
cargo test --workspace
cargo install --path crates\genrl-cli --force

cd ..\app
flutter config --enable-windows-desktop
flutter test --exclude-tags golden
flutter run -d windows
```

## CLI Usage

The `genrl` binary can also be used directly from a terminal:

```bash
# Check setup, DB, breakers, and settings
genrl doctor
genrl status

# View queue, events, and pending Inbox questions
genrl queue --json
genrl events --limit 25
genrl inbox
genrl answer 101 keep --always

# Search Nyaa and sync MAL
genrl search "Sousou no Frieren 1080p"
genrl mal sync

# Rules and library scan
genrl rules get
genrl rules set min_seeders 10
genrl library rescan
```

## Movies & Dramas Setup (Optional)

If you only use anime, Nyaa and MAL/Jikan work out of the box. To enable **Movies** and **Dramas**:

1. **TMDB v3 API Key:** Create a free account on [themoviedb.org](https://www.themoviedb.org) and generate a **v3 API Key** (do not use the v4 Read Access Token). *This product uses the TMDB API but is not endorsed or certified by TMDB.*
2. **Prowlarr / Torznab:** Install [Prowlarr](https://prowlarr.com), add your indexers, and copy each Torznab feed URL (`http://localhost:9696/<id>/api`) and API key into **Settings**.

API keys can be entered in the app **Settings** page or passed via `stdin` / `--key-env` (passing `--apikey` as a CLI flag is rejected so keys do not end up in shell history):

```bash
echo "$TMDB_KEY" | genrl settings set-tmdb-key
genrl settings test-tmdb

echo "$PROWLARR_API_KEY" | genrl indexers add prowlarr-1337x "1337x" "http://localhost:9696/1/api" --kinds movie,series
genrl indexers test prowlarr-1337x

genrl media search "Dune" --kind movie --year 2024
genrl media add 693134 --kind movie
```

### Library Folder Layout
- **Anime:** `<library>/<Anime Title>/...`
- **Movies:** `<library>/Movies/<Title> (<Year>)/<Title> (<Year>) [1080p].<ext>`
- **Series / Dramas:** `<library>/Series/<Title> (<Year>)/Season <NN>/<Title> - S<NN>E<NN> [1080p].<ext>`

## Privacy & License

- No analytics or telemetry; the app only talks to the endpoints you configure (MAL, Jikan, Nyaa, TMDB, Prowlarr, qBittorrent, and GitHub Releases for update checks).
- Tokens and API keys are stored in the OS keyring (`libsecret` on Linux, Credential Manager on Windows) with a `0600` file fallback.
- Licensed under the **GPL-3.0 License**. Users are responsible for complying with local laws when using torrent indexers.
