# Release Notes

User-facing release notes for **Roblox Watcher (macOS)**.

---

## [Unreleased]

---

## [1.5.0] - 2026-11-29

### Added
- **Macro Recorder & Size-Locked Replay**: Record custom clicks, keystrokes, and mouse movements with a floating `3 → 2 → 1` countdown overlay over your Roblox window (automatically stops when your cursor leaves the window or when pressing `ESC`). During replay, your Roblox window is automatically resized back to its exact recorded dimensions so clicks land accurately—running after event teleport when Smart Click is enabled, or immediately after reconnecting when disabled.
- **Redesigned Control Ribbon & Live Recognition Strip**: Combined watcher status, live session uptime (`HH:MM:SS`), and restart count into a cleaner 5-card ribbon with fixed `ON/OFF` toggles, inline scan interval steppers, a header `Test Jump` button, and a Discord community link in the footer. A new live recognition strip below the ribbon shows up to 6 recent detected screen targets centered on the click point, with an inline `Test Click` button on active event icons.
- **Multi-Language Reconnect Support**: Enter multiple comma-separated reconnect button labels (such as `Reconnect, Połącz ponownie`) to automatically match localized Roblox dialogs.
- **Complete Activity & Settings Audit Log**: Logs the app version and your active settings on startup and on every change, records cropped thumbnails for disconnect and reconnect detections, and highlights your manual dashboard actions in cyan in the live log stream.

### Fixed
- **Cleaner Event Icon Cropping & Detection**: Improved sidebar menu grid detection so event icon clicks and saved thumbnails stay tightly framed on the target icon without spilling into neighboring buttons.
- **More Reliable Background Anti-AFK Jumps**: Improved window activation so scheduled Anti-AFK jumps register reliably on macOS Sonoma and Sequoia before returning focus and cursor position to your previous app.
- **Faster, More Responsive Start/Stop Controls**: Made starting and stopping the watcher feel instant without freezing the dashboard UI.

---

## [1.4.0] - 2026-11-22

### Added
- **Universal Event Centering & Outline Tracing**: Clicks automatically resolve the visual center of any event icon graphic by tracing the game's cartoon outline in real time (working seamlessly for both single-line and stacked two-line labels) across all window sizes.
- **Whole-Phrase Event Keyword Matching**: Keywords entered without commas (such as `turkey hunt`) are evaluated as a single required phrase, preventing partial world announcements from triggering accidental clicks.
- **Resilient Font & OCR Tolerance**: Automatically recognizes stylized in-game fonts despite common OCR misreadings.
- **Smart Button Separation on Wide Screens**: Separates event buttons from adjacent menu buttons on wide or full-screen displays.
- **Event Icon Image Logging**: Automatically saves recognized event icon pictures to your session log file.
- **Test Click Screenshot Logging**: Clicking "Test Click" logs the recognized event icon picture alongside the click action.

### Fixed
- **Clean Activity Logs**: Prevented automated test runs from injecting placeholder records into live activity log files.
