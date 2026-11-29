# Release Notes

User-facing release notes for **Roblox Watcher (macOS)**.

---

## [Unreleased]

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
