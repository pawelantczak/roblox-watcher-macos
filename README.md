# Roblox Watcher (macOS)

A high-performance native macOS utility designed to monitor Roblox, detect disconnections via on-device Apple Vision OCR, automatically reconnect, and navigate back to event areas (e.g. Pet Simulator 99 events).

Available as both a **Native macOS App with Menu Bar controls** and a lightweight **Headless CLI**.

<p align="center">
  <img src="Resources/screenshot.png" alt="Roblox Watcher macOS Dashboard" width="800" />
</p>

---

## Features

- **Apple Vision OCR**: 100% local, on-device text recognition scanning only the Roblox window (never your desktop) with automatic Dock unminimize.
- **Auto-Reconnect & Multi-Language Fallback**: Detects disconnect dialogs (`277`, `279`, `267`, etc.), clicks comma-separated reconnect labels (e.g. `Reconnect, Połącz ponownie`), or relaunches via Place ID / VIP link.
- **Universal Event Auto-Navigation**: Infers the 2D left-sidebar menu grid and traces icon outlines (`UIStroke`) to click the exact visual center of any configured event (e.g. `turkey hunt`, `pumpkin tycoon`).
- **Seamless Anti-AFK**: Periodically focuses Roblox, sends a Spacebar jump (`1m–19m` interval), and restores your previous app and cursor position.
- **Macro Recorder & Size-Locked Replay**: Records clicks, keystrokes, and `30ms`-throttled mouse moves with a `3 → 2 → 1` countdown overlay (stops on cursor exit or `ESC`), restores the recorded window size on replay, and runs after event teleport (if Smart Click is ON) or directly after reconnect.
- **macOS Menu Bar & Background Mode**: Status icon in the top menu bar (white = idle, cyan = watching); closing the main window keeps the watcher running.
- **Native Dashboard & LAN View**: 5-card control ribbon, live FIFO recognition crop strip, audit logs, and a built-in LAN web dashboard (`http://<mac-ip>:8765`).

---

## Installation & Gatekeeper (First Launch)

1. Download `Roblox-Watcher-v<version>.zip` from the [Latest Release](https://github.com/pawel-antczak/roblox-watcher/releases/latest).
2. Double-click to extract **Roblox Watcher.app** and move it into `/Applications`.
3. If macOS blocks launch because the open-source developer cannot be verified, clear the browser quarantine attribute via Terminal:
   ```bash
   xattr -cr "/Applications/Roblox Watcher.app"
   ```
   *(Alternatively, go to **System Settings > Privacy & Security**, scroll down to the Security section, and click **Open Anyway**)*.

---

## Permissions

Roblox Watcher requires macOS accessibility and recording permissions to inspect the window and dispatch clicks:
1. **Screen Recording**: `System Settings > Privacy & Security > Screen & System Audio Recording` -> Enable **Roblox Watcher**.
2. **Accessibility**: `System Settings > Privacy & Security > Accessibility` -> Enable **Roblox Watcher**.

---

## Operating Modes

### 1. Native GUI App (`Roblox Watcher.app`)
The primary desktop experience:
- Launch from `/Applications` or double-click `Roblox Watcher.app`.
- Start/stop monitoring using the in-app controls or the menu bar menu.
- Configure check intervals, target Place ID, VIP server links, and OCR keywords directly in the UI.

### 2. Headless CLI (`roblox-watcher`)
Designed for background automation, remote rigs, or terminal workflows:
- Run directly in your shell:
  ```bash
  ./roblox-watcher
  ```
- Reads settings from `config.json` (auto-generated on first run) and logs scan metrics and actions to `stdout`.

---

## How It Works

1. **Process Tracking**: Polls `NSWorkspace` for active `RobloxPlayer` processes and extracts active Place IDs.
2. **Window Capture**: Uses `CGWindowListCopyWindowInfo` and CoreGraphics to capture only the active Roblox window.
3. **On-Device OCR**: Runs `VNRecognizeTextRequest` with `.accurate` recognition.
4. **Action Dispatch**:
   - Matches disconnect phrases (`"Disconnected"`, `"Server was shut down"`, `"Error Code"`).
   - Simulates window activation and mouse clicks using `CGEventCreateMouseEvent`.
   - Re-teleports to event hubs using your configured event keywords (e.g. `"turkey hunt"`, `"pumpkin tycoon"`). Dynamically traces the icon graphic's cartoon border to click its visual center.

---

## Configuring Event Navigation

Roblox Watcher adapts dynamically to any game event without needing an app update:
- **Whole-Phrase Matching (Recommended)**: Enter the event name without commas (e.g. `turkey hunt`). The watcher requires all words to match, preventing false-positive clicks on world announcement banners (like *"The Turkey"*).
- **Multiple Keywords**: If an event has distinct alternative names, separate them with commas (e.g. `turkey, hunt`).
- **Automatic Shape & Border Tracing**: Works with both single-line labels (e.g. *Turkey Hunt*) and stacked two-line labels (e.g. *Pumpkin* / *Tycoon*). Real-time computer vision traces the cartoon outline above the text to click the exact visual center across any screen resolution.
- **Quick Dashboard Editing**: Change target event keywords directly from the dashboard card or Settings modal at any time.

---

## Building Locally

### Prerequisites
- macOS 14.0 (Sonoma) or newer.
- Apple Silicon (M1/M2/M3/M4) or Intel Mac.
- Xcode Command Line Tools:
  ```bash
  xcode-select --install
  ```

### Build Command
Run the unified build script:
```bash
./build.sh
```

### Build Artifacts
`./build.sh` produces three targets:
- `roblox-watcher-v<version>`: Standalone Universal CLI binary (symlinked as `roblox-watcher`).
- `Roblox Watcher.app`: Native macOS application bundle.
- `Roblox-Watcher-v<version>.zip`: Distributable native ZIP archive for 1-click extraction (bypasses Chrome Safe Browsing DMG blocks).

---

## Testing

Run the automated unit test suite:
```bash
./test.sh
```
Executes 146 assertions validating OCR classification, Voice Chat filtering, Anti-AFK math, placeId parsing, config serialization, power assertions, macro persistence, and POSIX kernel locks. Automatically runs during `./build.sh` and CI.

---

## Release Process & Version Bumping

The single source of truth for the project version is the root `VERSION` file.

To bump the version and publish a release:
1. Run the bump script (`patch`, `minor`, or `major`):
   ```bash
   ./bump.sh patch
   ```
2. Commit and tag:
   ```bash
   git commit -am "chore: release v$(cat VERSION)"
   git tag "v$(cat VERSION)"
   git push origin main --tags
   ```
3. GitHub Actions (`.github/workflows/build.yml`) automatically builds the Universal binaries, packages `Roblox-Watcher-v<version>.zip`, extracts release notes from `RELEASE_NOTES.md` (with `CHANGELOG.md` fallback), and attaches the assets to the GitHub Release.

---

## Configuration (`config.json`)

The app automatically generates `config.json` on first run if not present:

```json
{
  "checkIntervalSeconds": 5.0,
  "reconnectCooldownSeconds": 30.0,
  "placeId": "8737899170",
  "vipServerUrl": "",
  "autoClickReconnect": true,
  "autoRelaunchOnKick": true,
  "autoTeleportToEvent": true,
  "reconnectButtonText": "Reconnect",
  "disconnectKeywords": [
    "disconnected",
    "please reconnect",
    "connection lost",
    "server was shut down",
    "error code: 277"
  ],
  "eventTargetKeywords": [
    "turkey hunt"
  ]
}
```

---

## License

MIT License. See [LICENSE](LICENSE) for details.
