# Roblox Watcher (macOS)

Roblox Watcher is a native macOS automation and monitoring suite designed to maintain 24/7 uptime for Roblox games (such as Pet Simulator 99). It detects disconnections, automatically reconnects or relaunches the client, navigates back to active event areas, and prevents idle kick timeouts.

---

## Architecture & Project Structure

- **Single Source of Truth for Versioning**:
  - `VERSION`: Root plain-text file holding the semver string (e.g. `1.3.0`).
  - Stamped into `Resources/Info.plist`, CLI banner, and build output filenames.
  - Local builds append a timestamp-based build number (`VERSION+YYYY-MM-DD HH:mm:ss`) in the GUI app footer badge; pipeline builds (GitHub Actions) use only the clean semver `VERSION`.
- **Components**:
  - `Sources/Core/`: Shared business logic, models, services, and utilities:
    - `Models.swift`: `Config`, `Stats`, `DetectedText`, and `RobloxWindowInfo`.
    - `Classifier.swift`: OCR text filtering (`WatcherClassifier`) and `WatcherUtils`.
    - `WindowService.swift`: Window discovery, placeId parsing, and activation.
    - `VisionService.swift`: Screen capture and on-device Apple Vision OCR.
    - `MenuGridService.swift`: Generic 2D left-sidebar menu icon grid inference and multi-edge/color cell extraction.
    - `IconTracerService.swift`: Grid-snapped and bounded tinted-stroke (`UIStroke`) icon tracing with row/column gap isolation.
    - `InputService.swift`: Synthetic mouse events, hardware warping, and Anti-AFK engine.
    - `MacroService.swift`: Global `CGEvent` macro recorder (30ms throttled mouse moves, cursor-exit auto-stop) and size-locked replayer.
    - `GameService.swift`: Game relaunching and event area navigation workflows.
    - `StorageService.swift`: Deterministic JSON persistence, structured JSONL log persistence with base64 event crop embedding, and version resolution.
    - `LockManager.swift`: POSIX advisory kernel lock (`flock`) engine.
    - `PowerService.swift`: IOKit `IOPMAssertion` display sleep and auto-lock prevention engine.
    - `UpdateService.swift`: Asynchronous GitHub Releases API update checker and semver engine.
    - `WebServerService.swift`: Zero-dependency `Network.framework` HTTP & SSE server with LAN IP resolution.
  - `Sources/CLI/main.swift`: Headless CLI daemon (~170 lines) polling loop.
  - `Sources/App/`: Modular Native Cocoa GUI application:
    - `AppEntry.swift`: `@main` bootstrap and single-instance validation.
    - `AppDelegate.swift`: NSWindow lifecycle, menu bar status item, dock reopen handler.
    - `WatcherEngine.swift`: State coordination, background timers, and telemetry.
    - `DashboardBridge.swift`: Typed WebKit script message handlers (`DashboardAction`).
    - `MacroOverlayWindow.swift`: Floating click-through 3-2-1 countdown & recording HUD panel over the Roblox window.
  - `Tests/WatcherTests.swift`: Self-contained unit test suite covering OCR text classification, Voice Chat notification filtering, config serialization, placeId parsing, Anti-AFK math, and kernel file locks.
  - `test.sh`: Standalone fast test runner compiling and running the test suite in <5ms.
  - `Resources/index.html`: Responsive dark-mode dashboard UI communicating via native WebKit script message handlers.
  - `Resources/`: App icons (`app_icon.png`), crisp menu bar indicators (`menubar_active.png`, `menubar_inactive.png`), and `Info.plist`.
  - `Package.swift`: Swift Package Manager manifest defining `RobloxWatcherCore`, CLI, App, and test targets.
  - `build.sh`: Cleans previous build artifacts (supports `./build.sh clean`), runs `./test.sh`, builds Universal binaries (`arm64` + `x86_64`) targeting macOS 14.0+, automatically applies persistent local code signing (`RobloxWatcherDev`) or ad-hoc signing (`-`), and packages `Roblox-Watcher-v<version>.zip` via Apple native `ditto`.
  - `bump.sh`: Automated semver bumper (`patch`, `minor`, `major`, or custom version) that updates `VERSION`, synchronizes `CHANGELOG.md` and `RELEASE_NOTES.md` headers, and runs `build.sh`.
  - `.github/workflows/build.yml`: GitHub Actions pipeline configured for `runs-on: self-hosted`, executing `./test.sh`, generating CI artifacts, extracting release notes from `RELEASE_NOTES.md` (with `CHANGELOG.md` fallback), and publishing hybrid GitHub releases when `v*` tags are pushed.

---

## Core Capabilities

1. **Vision OCR Detection**:
   - Uses Apple's native Vision framework (`VNRecognizeTextRequest`) directly on screen captures of the Roblox window (`screencapture -l <windowId>`).
   - Detects disconnect dialogs, error codes (`277`, `279`, `267`, `271`, `268`, `273`), and server shutdown notices without window focus.
   - Filters out non-fatal notification toasts (such as "You've disconnected from Voice Chat") using configurable `ignorePhrases`.
2. **Reconnection & Teleport**:
   - Dispatches synthesized mouse events via dual-layer window activation (`NSRunningApplication.activate` by bundle ID `com.roblox.RobloxPlayer` + AppleScript fallback).
   - Infers the exact 2D left-sidebar menu grid (`MenuGridService`) from clean dark-outlined anchor icons and snaps `IconTracerService` to the isolated grid cell directly above the recognized label (with bounded tinted-stroke + row/column gap fallback), preventing upward spillover into adjacent icons (e.g. Shopping Basket) and cropping event log thumbnails to the true icon bounding box (`VisionService.cropBase64`).
   - Utilizes focused 4x super-sampled scanning on the left 20% sidebar and fuzzy token matching with Levenshtein edit distance to tolerate stylized font OCR misreadings (e.g. "Turkcy" or "Hung"), guaranteeing button detection on low-resolution windows.
   - Scans and verifies user-configured target event keywords (e.g. `turkey hunt`, `pumpkin tycoon`) on the left UI panel before clicking; evaluates keywords without commas as unified phrases across single-line or vertically clustered multi-line buttons to eliminate banner false-positives (e.g. "The Turkey"), clears cached event coordinates when absent inside the event, and never falls back to unverified coordinates or arbitrary hardcoded pixels.
3. **Seamless Anti-AFK Keep-Alive**:
   - Delivers a focus click followed by a native Spacebar key event (`kVK_Space`, character jump) with randomized spatial jitter (`±8px`) to the Roblox window every 10 minutes (configurable 1m–19m via live dashboard input) using a Focus-Click-Space-Restore sequence.
   - Momentarily focuses Roblox via dual-layer `NSRunningApplication` and AppleScript `System Events` activation (bypassing macOS Sequoia/Sonoma background focus-stealing restrictions) so `UserInputService` accepts the jump input to reset the 20-minute idle kick timer without accidental clicks on viewport UI elements or pets, then instantly restores previous application focus via PID and returns the hardware cursor to its original position.
4. **Dock & Menu Bar Integration**:
   - Running application icon in the Dock restores the main window when clicked (`applicationShouldHandleReopen`).
   - Menu bar status item displays live watcher state and provides start/stop and window display controls.
5. **Single-Instance Enforcement**:
   - Enforces a single running instance via POSIX non-blocking kernel lock (`flock`).
   - Launching a second instance of `Roblox Watcher.app` activates the existing window and terminates immediately without creating duplicate processes.
6. **macOS Display Sleep & Auto-Lock Prevention**:
   - Manages native `IOPMAssertion` (`kIOPMAssertionTypePreventUserIdleDisplaySleep`) while the watcher is running.
   - Prevents the macOS screensaver, display dimming, and screen lock from triggering, ensuring uninterrupted Vision OCR analysis and mouse dispatch without disrupting the system when stopped.
7. **First-Run Permissions Audit & Guided Setup**:
   - Proactively audits macOS Screen Recording (`CGPreflightScreenCaptureAccess`) and Accessibility (`AXIsProcessTrusted`).
   - Surfaces a reactive warning banner with a 1-click gateway to the appropriate macOS System Settings privacy panes.
8. **Automated GitHub Release & Update Checker**:
   - Asynchronously queries GitHub Releases API (`UpdateService`) on startup and compares semver versions without blocking the UI.
   - Surfaces an animated update pill in the header (`✨ Update vX.Y.Z`) linking directly to the latest GitHub release assets.
9. **Desktop Privacy Guard & Minimized Window Recovery**:
   - Automatically restores minimized Roblox windows from the Dock via AppleScript (`unminimizeRobloxIfNeeded`).
   - Eliminates fallback to capturing the primary display, ensuring personal desktops are never scanned or leaked if Roblox is hidden.
10. **CrashReporter Auto-Dismissal**:
    - Automatically terminates lingering modal macOS `Problem Reporter` dialogs during force-relaunch to ensure uninterrupted game focus and input delivery.
11. **Embedded Remote Web Dashboard**:
    - Built-in zero-dependency `Network.framework` HTTP & SSE server (`WebServerService`) serving the dashboard to any mobile or desktop browser over LAN/WAN at `http://<mac-ip>:8765` while maintaining local AppKit WKWebView IPC.

---

## Strict Rules for LLMs & AI Agents

> [!IMPORTANT]
> Any AI agent, LLM, or automated assistant working on this repository must strictly adhere to the following rules:

1. **NEVER TAG CODE**:
   - Do **NOT** create, move, delete, or push Git tags (never run `git tag`, `git tag -f`, `git push origin <tag>`, or `git push --tags`).
   - Tagging is strictly reserved for the human user.
2. **ALWAYS UPDATE CHANGELOG.md (TECHNICAL)**:
   - Every code, UI, config, or CI/build feature, fix, or breaking change must be documented under `## [Unreleased]` in [CHANGELOG.md](file:///Users/krr/Sources/roblox-watcher/CHANGELOG.md) adhering to the [Keep a Changelog](https://keepachangelog.com/en/1.0.0/) format.
   - Documentation-only edits (`README.md`, `docs/`, `GEMINI.md`) do **not** require `CHANGELOG.md` entries and must never be placed under `### Added`.
   - **Fully Technical**: Write `CHANGELOG.md` entries for engineers and maintainers — include affected modules, Swift/JS symbols, IPC `DashboardAction` cases, `Config` fields, CSS/DOM details, and implementation specifics.
3. **ALWAYS UPDATE GEMINI.md & README.md**:
   - Any architectural change, new script, configuration field, or rule modification must be recorded in this file ([GEMINI.md](file:///Users/krr/Sources/roblox-watcher/GEMINI.md)).
   - Keep [README.md](file:///Users/krr/Sources/roblox-watcher/README.md) up to date with user-facing features, test counts, and build/release flows by default — keep text condensed and on point, never overblown.
4. **NO AUTOMATIC VERSION BUMPING & RELEASE_NOTES.md**:
   - **NEVER** bump the version automatically.
   - Always keep new technical additions and fixes under `## [Unreleased]` in [CHANGELOG.md](file:///Users/krr/Sources/roblox-watcher/CHANGELOG.md) and wait for explicit instruction from the user before bumping `VERSION` or running `./bump.sh`.
   - [RELEASE_NOTES.md](file:///Users/krr/Sources/roblox-watcher/RELEASE_NOTES.md) is **bound strictly to explicit "bump version" prompts** — do **NOT** edit `RELEASE_NOTES.md` during normal feature/fix tasks.
   - **End-User Friendly Only (`RELEASE_NOTES.md`)**: Write `RELEASE_NOTES.md` strictly from the end-user's perspective focusing on functional behavior and user benefits (never include low-level technical jargon, internal code identifiers, framework names, or internal file names).
   - When the user explicitly requests a version bump:
     - Determine the semver increment strictly from the `[Unreleased]` entries in [CHANGELOG.md](file:///Users/krr/Sources/roblox-watcher/CHANGELOG.md):
       - Only fixes (`### Fixed`) → **patch** (`x.y.Z`).
       - Any new application/build features or capabilities (`### Added`) → **minor** (`x.Y.0`). Documentation-only changes never drive a version bump.
       - Breaking architectural changes → **major** (`X.0.0`).
     - Synthesize/update the end-user friendly entries under `## [Unreleased]` in [RELEASE_NOTES.md](file:///Users/krr/Sources/roblox-watcher/RELEASE_NOTES.md) from `CHANGELOG.md`, then run `./bump.sh` to stamp the new version across `VERSION`, `Resources/Info.plist`, `CHANGELOG.md`, and `RELEASE_NOTES.md`.
5. **MODULAR ARCHITECTURE & FILE BUDGET**:
   - Keep individual Swift files under 250 lines of code. Split files whenever responsibilities diverge.
   - All shared domain services, game automation, OCR, window finding, input simulation, and persistence must reside exclusively in `Sources/Core/`. Never duplicate domain logic across `Sources/App/` or `Sources/CLI/`.
   - Adhere strictly to naming conventions:
     - Core services: `<Domain>Service.swift` (e.g. `WindowService.swift`, `VisionService.swift`).
     - Models: `Models.swift`.
     - UI Controllers: `<Component>Delegate.swift` or `<Component>Bridge.swift`.
6. **NO AUTOMATIC COMMITS**:
   - Do **NOT** run `git commit` automatically.
   - Always propose a copyable `git commit` command with a descriptive commit message considering all uncommitted changes for the user to review and run.

