# Changelog

All notable changes to **Roblox Watcher** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

### Changed
- **Cropped Icon Log Deduplication & Left-Aligned Active Detection Strip (`WatcherEngine.swift`, `Resources/index.html`)**:
  - Tracked `activeLoggedTargetKeys` in `WatcherManager` so `[Event Icon]`, `[Reconnect]`, and `[Disconnect]` base64 crop entries are logged to `watcher.jsonl` only when a matching target newly appears (or reappears after absence), eliminating per-scan log bloat.
  - Added `LogRecord.contextCropBase64` (`Models.swift`, `StorageService.swift`) and `VisionService.cropBase64(..., scale: 5.0)` so each newly logged target also records a 5x-per-dimension surrounding context crop in `watcher.jsonl` for post-mortem analysis.
  - Prepended active `cycleTargets` ahead of historical `FIFO` targets (`Array((cycleTargets + historical).prefix(20))`), deduplicating only when `isSameTarget` matches `kind`, `label`, and `cropBase64`/coordinates (`< 0.008` normalized delta) so distinct detections shift right as `n-1` history instead of overwriting same-label entries.
  - Highlighted active target cards in `Resources/index.html` with kind-matched accent borders and subtle glow (`border-cyan-500/60`, `border-amber-500/60`, `border-rose-500/60`) while dimming historical `FIFO` cards (`opacity-55`).

### Added
- **GitHub Issue Templates (`.github/ISSUE_TEMPLATE/`)**:
  - Added `bug_report.yml` (YAML Issue Form requiring `app_version`, `macos_version`, `description`, `steps`, `log_file` for `watcher.jsonl`, and mandatory log attachment confirmation).
  - Added `feature_request.yml` (`problem`, `solution`, `alternatives`) and `config.yml` (`blank_issues_enabled: false` with Discord support link).

---

## [1.5.0] - 2026-11-29

### Added
- **Macro Recorder & Size-Locked Replayer (`MacroService.swift`, `MacroOverlayWindow.swift`, `Models.swift`, `StorageService.swift`, `WindowService.swift`)**:
  - Added `MacroStep`, `MacroStepType`, and `MacroProfile` (`enabled`, `recordedWidth`, `recordedHeight`, `steps`) persisted to `macro.json` via `StorageService.loadMacro()` / `saveMacro(_:)`.
  - Implemented `MacroService.shared` using `CGEvent.tapCreate` (`.cghidEventTap`, `.listenOnly`) capturing clicks, keystrokes, and `30ms`-throttled `mouseMoved`/`leftMouseDragged` normalized to `recordedBounds`, with automatic stop on cursor exit or `ESC` (`keyCode == 53`).
  - Added floating click-through `NSPanel` HUD (`MacroOverlayWindow`) rendering a `3 → 2 → 1` countdown (`1.5s/step`) and `● REC` status over the Roblox window.
  - Added `WindowService.resizeRobloxWindow(width:height:)` via Accessibility (`kAXSizeAttribute`) executed exclusively during `MacroService.replay`, wired into `WatcherEngine.runPostReconnectActions` after `GameService.teleportToEventArea` when `autoTeleportToEvent` is ON or directly after reconnect when OFF.
- **Consolidated 5-Card Ribbon & Live Recognition Context Strip (`Resources/index.html`, `AppDelegate.swift`, `DashboardBridge.swift`)**:
  - Consolidated `Watcher Status`, `Restarts`, `Uptime` (`sessionStartTimestamp` $\rightarrow$ `uptimeSeconds` formatted `HH:MM:SS`), and pulse indicator into Card 1 (`#watcherCard`) with `border-t-2` top accent borders across all 5 cards.
  - Added header `Test Jump` (`DashboardAction.testJump`), `Next Scan` inline stepper (`DashboardAction.setScanInterval`), `Smart Click` inline toggle (`DashboardAction.setAutoTeleport`) with fixed-width `w-6` `ON/OFF` labels, `Macro` controls (`recordMacro`, `stopMacroRecord`, `playMacro`, `clearMacro`, `setMacroEnabled`), and footer Discord link (`https://discord.gg/ce5yGvTf9`).
  - Repurposed Row 2 (`#contextTargetsStrip`) into a FIFO gallery (`max 6`, `RecognizedTargetInfo`) rendering target-centered crops with crosshair dots and inline `⚡ Test Click` exclusively on active `event` tiles.
- **Multi-Language Reconnect Labels (`Classifier.swift`, `Tests/WatcherTests.swift`)**:
  - Updated `WatcherClassifier.findReconnectButton` to split comma-separated `reconnectButtonText` entries (e.g. `Reconnect, Połącz ponownie`).
- **Full Audit & Recognition Logging (`Models.swift`, `WatcherEngine.swift`, `DashboardBridge.swift`)**:
  - Added `Config.summaryLine` logged alongside `StorageService.getAppVersion()` on engine start and every config/bridge mutation; logged `eventCropBase64` thumbnails for `[Reconnect]` and `[Disconnect]` matches; tagged UI mutations with `[User Action]` highlighted in cyan (`text-cyan-300 bg-cyan-950/40 border-l-2 border-cyan-400`) in `logsConsole`.

### Fixed
- **Left-Menu 2D Grid Extraction & Dynamic Cropping (`MenuGridService.swift`, `IconTracerService.swift`, `VisionService.swift`)**:
  - Added `MenuGridService.extractLeftMenuIcons` (8-connected `lum < 55` anchor BFS + median geometry inference + 2D edge/color cell validation) and snapped `IconTracerService.traceIconBounds` to the isolated grid cell above the label (with `2.8x` bounded ROI + row/column gap fallback), eliminating upward basket spillover.
  - Updated `VisionService.cropBase64` to crop dynamically to `wholeIconBox` with 6% padding instead of hardcoded `120x120`.
- **Reliable Background Anti-AFK Activation (`WindowService.swift`, `InputService.swift`)**:
  - Updated `WindowService.activateRoblox()` and `InputService.clickRobloxCenterInBackground` to use AppleScript `System Events` (`set frontmost of process "RobloxPlayer" to true`) with frontmost verification and PID restore, bypassing macOS Sequoia/Sonoma background focus-stealing restrictions.
- **Async Start/Stop & UI Sync (`AppDelegate.swift`, `WatcherEngine.swift`, `Resources/index.html`)**:
  - Offloaded `syncUIState()` (`pgrep`, thumbnail JPEG encoding, `JSONSerialization`) to `com.robloxwatcher.uisync`, moved `start()`/`stop()` I/O off the Main Thread with `onStateChanged`, and added `applyRunningVisualState` optimistic toggle with `350ms` debounce.

---

## [1.4.0] - 2026-11-22

### Added
- **Universal Event Centering & Outline Tracing**: Clicks now automatically resolve the visual center of any event icon graphic by tracing the game's cartoon outline in real time (working seamlessly for both single-line labels like "Turkey Hunt" and stacked two-line labels like "Pumpkin Tycoon") across all window sizes, framing activity log thumbnails cleanly around the entire icon.
- **Whole-Phrase Event Keyword Matching**: Keywords entered without commas (such as example "turkey hunt") are now evaluated as a single complete phrase, ensuring world announcements and banner messages containing partial words (like "The Turkey") are ignored, while multi-line event buttons continue to be matched seamlessly.
- **Resilient Font & OCR Tolerance**: Added fuzzy matching to automatically recognize stylized in-game fonts despite common reading errors (such as "Turkcy" or "Hung" for Turkey Hunt), ensuring any event button is reliably detected even on blurry or low-resolution screens.
- **Smart Button Separation on Wide Screens**: Correctly separates event buttons from adjacent menu buttons (such as Leagues) when game icons sit side-by-side on wide or full-screen displays.
- **Event Icon Image Logging**: Automatically saves the picture of every recognized event icon into your session activity log file whenever detected, noting in the activity stream that the icon image was logged.
- **Test Click Screenshot Logging**: Clicking "Test Click" now automatically logs the recognized event icon picture to your session activity log alongside the click action.
- **Timestamp Build Number for Local Builds**: Local builds now display a human-readable formatted timestamp build number in the application footer (e.g. `v1.3.0+2026-11-21 16:17:09`), while official GitHub pipeline releases continue to show only the release version.

### Fixed
- **Clean Activity Logs**: Prevented automated test runs from injecting placeholder records into your live activity log files.

---

## [1.3.0] - 2026-11-20

### Added
- **Remote Web Dashboard**: Monitor and control Roblox Watcher from any browser on your phone, tablet, or another computer on your local network. Includes an enable/disable toggle in Settings, live activity updates, remote controls, and a dynamic browser tab icon matching watcher status.
- **Bigger Event Card & Quick Keywords**: Made the detected event icon preview 90% larger and added an inline keyword editor right on the card so you can update target event words without opening Settings.
- **Jump-Based Anti-AFK**: Replaced mouse clicks with an in-game character jump to prevent 20-minute idle disconnects without disturbing your mouse cursor or clicking UI elements. Includes direct interval adjustment buttons on the dashboard.
- **Event Screenshot Logging**: Saved event area pictures are now included alongside activity logs, with an export button to download the complete session log and an in-memory clear button.
- **Small Window Detection**: High-definition scanning on the left panel guarantees small event buttons are recognized even on low-resolution displays or resized game windows.

### Changed
- **Precise Event Icon Clicks**: Clicks now land directly on the event button icon above the label instead of on the text itself.

### Fixed
- **Roblox Focus Without App Prompts**: Clicking "Test Click" or reconnecting activates the Roblox game window immediately without macOS asking you to choose an application.
- **Misclick Prevention**: Verifies that the event icon is actively visible on screen before clicking, preventing accidental clicks when you are already inside an event area or after resizing the window.

---

## [1.2.0] - 2026-11-18

### Added
- **Native ZIP Distribution (Chrome Safe Browsing Fix)**: Replaced DMG packaging with native ZIP archives created via `ditto -c -k --sequesterRsrc --keepParent`, preserving Mach-O permissions and code signatures while eliminating Google Chrome browser false-positive download warnings.
- **Changelog-to-Release Notes Automation**: Added automated parsing in `.github/workflows/build.yml` to extract version-specific release notes directly from `CHANGELOG.md` into GitHub Releases with hybrid fallback and commit log appendix, supported by automatic header stamping in `bump.sh`.
- **Permissions Wizard & Banner (Gap 2)**: Added reactive dashboard banner that alerts users when macOS Screen Recording or Accessibility permissions are ungranted, providing a one-click "Grant Permissions ↗" action that opens the respective macOS System Settings panes.
- **GitHub Release & Update Checker (`UpdateService`) (Gap 5)**: Background asynchronous update checker against GitHub Releases API with robust semver parsing, displaying an interactive header pill (`✨ Update vX.Y.Z`) when newer releases are published.
- **Foreign Mac Gatekeeper Hardening (Gap 1)**: Automated ad-hoc (`-`) code signing detection in `build.sh` for CI/GHA and `--release` flags to prevent "Damaged app" Gatekeeper blocks on foreign Macs, alongside `xattr -cr` onboarding documentation in `README.md`.
- **Minimized Window Recovery (Gap 4)**: Added `unminimizeRobloxIfNeeded()` in `WindowService.swift` using AppleScript to automatically restore Roblox windows minimized to the Dock.
- **macOS Display Sleep & Auto-Lock Prevention (`PowerService`)**: Implemented native `IOPMAssertion` (`kIOPMAssertionTypePreventUserIdleDisplaySleep`) that engages automatically when monitoring starts and releases when stopped or terminated, preventing macOS screensaver and auto-lock from blinding Vision OCR.
- **Thumbnail Compression Caching**: Cached base64 JPEG thumbnail by file modification date in `AppDelegate.swift`, reducing idle CPU consumption and WebKit bridge overhead by ~70%.
- **Humanized Anti-AFK Jitter**: Added randomized spatial jitter (`±8px`) and interval variance in `InputService.swift` to prevent heuristic detection by Roblox client analytics.
- **Swift Package Manager Support**: Added standard root `Package.swift` manifest defining `RobloxWatcherCore`, CLI, App, and test targets for native Xcode and SPM workflows.
- **Modular Architecture & Layered Decomposition**: Refactored monolithic Swift files into modular services with strict <250 LOC limits (`Sources/Core/`, `Sources/CLI/`, and `Sources/App/`), eliminating cross-layer domain duplication.
- **Typed WebKit Bridge**: Introduced `DashboardAction` typed enum for WebKit script message communication, replacing untyped string dictionary lookups.
- **Automated Unit Test Suite**: Introduced `test.sh` and `Tests/WatcherTests.swift` executing 70 assertions across 10 test suites in <10ms, covering OCR classification, non-fatal Voice Chat ignore filtering, placeId regex parsing, Anti-AFK calculations, POSIX kernel locking, display power assertions, and semver comparison.
- **CI Test Automation**: Added automated test execution to GitHub Actions (`.github/workflows/build.yml`) and `build.sh` prior to binary compilation.

### Fixed
- **Desktop Privacy Protection (Gap 4)**: Eliminated fallback to capturing the user's primary display when Roblox is off-screen or hidden, ensuring screen capture never scans the user's personal desktop.
- **macOS CrashReporter Dismissal (Gap 3)**: Automatically terminates lingering modal `Problem Reporter` dialogs during game force-relaunch to prevent macOS crash dialogs from trapping window focus.
- **Event Bar Visibility**: Hide the entire Event Teleport debug bar and "Test Click" action when "Teleport to Event" is disabled in settings, relocating the "Refresh" action directly to the Roblox Window Capture card header so it remains accessible.

---

## [1.1.3] - 2026-11-17

### Fixed
- **Anti-AFK Focus Synchronization**: Replaced fixed 60ms delay with active focus confirmation (`robloxApp.isActive`) and a two-click sequence (1st click confirms active AppKit window, 2nd click registers in `UserInputService` with 100ms frame dwell), preventing window activation from eating the keep-alive input.

---

## [1.1.2] - 2026-11-17

### Fixed
- **Self-Signed Identity Detection**: Removed the `-v` filter in `build.sh` so `security find-identity` detects self-signed development certificates (`RobloxWatcherDev`), enabling persistent code signing and preserving macOS permissions across rebuilds.

---

## [1.1.1] - 2026-11-17

### Added
- **Single-Instance Enforcement**: Utilizes kernel-level file locks (`flock`) to restrict execution to a single app instance. Re-opening `Roblox Watcher.app` activates and focuses the running window instead of creating duplicate processes.
- **Log Stream Colour Coding & Smart Scroll**: Highlighted logs by category (permissions/errors: red, reconnects: yellow, anti-afk: green). Pauses auto-scroll when user scrolls up to inspect history, with a "Resume live" button to re-engage live streaming.
- **Anti-AFK Metric Card**: Added a 5th top-row dashboard card displaying live Anti-AFK state (`ENABLED`, `DISABLED`, `PAUSED`) and real-time countdown, positioned directly after Watcher Status.
- **Persistent Self-Signed Identity Detection**: Configured `build.sh` to automatically sign with a free local self-signed certificate (`RobloxWatcherDev`) when present, preserving macOS Accessibility and Screen Recording permissions across new builds.

### Fixed
- **Voice Chat Disconnect Filtering**: Excluded non-fatal notification toasts such as "You've disconnected from Voice Chat" via configurable `ignorePhrases` (`voice chat`, `voice`) to prevent false-positive reconnects and restarts.
- **Reliable Anti-AFK Execution**: Upgraded background keep-alive to a 50ms Focus-Click-Restore sequence so Roblox's `UserInputService` registers the click and resets the 20-minute idle timer.

---

## [1.1.0] - 2026-11-17

### Added
- **Seamless Anti-AFK Keep-Alive**: Background keep-alive engine with 5-minute interval to maintain active Roblox sessions.
- **Anti-AFK Settings Toggle**: Added setting control in the configuration modal to enable/disable background keep-alive clicks.
- **Agent Guidelines (`GEMINI.md`)**: Added repository documentation and explicit constraints prohibiting automated tagging and mandating changelog updates.

---

## [1.0.1] - 2026-11-17

### Added
- **Universal 2 Binaries**: Compiles native code for both Apple Silicon (`arm64`) and Intel (`x86_64`) targeting macOS 14.0+.
- **Ad-Hoc Code Signing**: Added bundle code signing in `build.sh` to prevent Gatekeeper "version not supported" blocks on downloaded DMGs.
- **Versioned CLI Release Binaries**: Standalone CLI artifacts are now named `roblox-watcher-v<version>`.
- **Dock Reopen Handler**: Clicking the running app icon in the macOS Dock now restores and focuses the hidden window.
- **Startup Permission Prompts**: Proactively verifies and prompts for macOS Accessibility and Screen Recording permissions on launch and before test clicks.
- **Dynamic Event Keyword Display**: UI scanning labels now bind dynamically to the configured event keywords (`Searching left panel for [keywords] icon...`).

### Fixed
- **Instant Test Click**: Replaced 12-second delayed OCR loop with an immediate one-shot scan; removed hardcoded pixel fallbacks so clicks only dispatch when the target is verified by OCR.
- **Window Activation Reliability**: Upgraded `activateRoblox()` to use dual-layer activation via AppleScript and `NSRunningApplication.activate`.
- **Menu Bar Icon Framing**: Removed extra squircle borders and outer rings, leaving only the clean eye graphic with hollow Roblox pupil.
- **CI Runner Image**: Switched GitHub Actions runner from deprecated `macos-14` tag to `macos-latest`.

---

## [1.0.0] - 2026-11-17

### Added
- Initial release of Roblox Watcher macOS suite.
- Native macOS App (`Roblox Watcher.app`) with dark theme dashboard and embedded WebKit UI.
- Standalone Headless CLI (`roblox-watcher`).
- Real-time on-device OCR using Apple's Vision framework (`VNRecognizeTextRequest`).
- Automated reconnect button detection and synthetic click dispatch.
- Event auto-navigation and teleport clicks for Pet Simulator 99 events.
- Top Menu Bar status item with active/inactive state indicators.
- Automated DMG packaging and GitHub Actions CI workflow.
