import Foundation
import CoreGraphics

// MARK: - Minimal Lightweight Test Harness

var testCount = 0
var failureCount = 0

func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String = "", file: String = #file, line: Int = #line) {
    testCount += 1
    if actual != expected {
        failureCount += 1
        print("❌ Assertion Failed at \(file):\(line): expected [\(expected)], got [\(actual)]. \(message)")
    }
}

func assertTrue(_ condition: Bool, _ message: String = "", file: String = #file, line: Int = #line) {
    testCount += 1
    if !condition {
        failureCount += 1
        print("❌ Assertion Failed at \(file):\(line): condition is false. \(message)")
    }
}

func assertFalse(_ condition: Bool, _ message: String = "", file: String = #file, line: Int = #line) {
    testCount += 1
    if condition {
        failureCount += 1
        print("❌ Assertion Failed at \(file):\(line): condition is true (expected false). \(message)")
    }
}

// MARK: - Test Cases

func testConfigDefaultsAndSerialization() {
    print("▶ Running: testConfigDefaultsAndSerialization")
    let cfg = Config()
    assertEqual(cfg.checkIntervalSeconds, 5.0)
    assertEqual(cfg.reconnectCooldownSeconds, 30.0)
    assertTrue(cfg.autoClickReconnect)
    assertTrue(cfg.autoRelaunchOnKick)
    assertTrue(cfg.autoTeleportToEvent)
    assertTrue(cfg.antiAfkEnabled)
    assertEqual(cfg.antiAfkIntervalSeconds, 600.0)
    assertFalse(cfg.webServerEnabled)
    assertEqual(cfg.webServerPort, 8765)
    assertTrue(cfg.ignorePhrases.contains("voice chat"))
    assertTrue(cfg.ignorePhrases.contains("voice"))
    
    // Partial JSON decode test (legacy config without new fields)
    let json = """
    {
        "checkIntervalSeconds": 10.0,
        "placeId": "12345"
    }
    """.data(using: .utf8)!
    
    guard let decoded = try? JSONDecoder().decode(Config.self, from: json) else {
        failureCount += 1
        print("❌ Failed to decode partial JSON")
        return
    }
    assertEqual(decoded.checkIntervalSeconds, 10.0)
    assertEqual(decoded.placeId, "12345")
    assertEqual(decoded.antiAfkIntervalSeconds, 600.0) // Uses default
    assertTrue(decoded.autoTeleportToEvent) // Uses default
    assertTrue(decoded.ignorePhrases.contains("voice"))
}

func testFatalDisconnectDetection() {
    print("▶ Running: testFatalDisconnectDetection")
    let cfg = Config()
    
    let fatalPhrases = [
        "Disconnected from server",
        "Lost connection to the game",
        "Error Code: 277",
        "Error Code: 279",
        "error code: 267",
        "The server was shut down.",
        "Server has closed",
        "Please reconnect"
    ]
    
    for phrase in fatalPhrases {
        assertTrue(
            WatcherClassifier.isFatalDisconnect(text: phrase, disconnectKeywords: cfg.disconnectKeywords, ignorePhrases: cfg.ignorePhrases),
            "Expected '\(phrase)' to be recognized as fatal disconnect"
        )
    }
    
    // Innocent chat/normal messages should not trigger
    let innocentPhrases = [
        "Hello everyone!",
        "Trading pets in the plaza",
        "Huge cat obtained!",
        "Level 99 reached"
    ]
    
    for phrase in innocentPhrases {
        assertFalse(
            WatcherClassifier.isFatalDisconnect(text: phrase, disconnectKeywords: cfg.disconnectKeywords, ignorePhrases: cfg.ignorePhrases),
            "Expected '\(phrase)' to NOT trigger disconnect"
        )
    }
}

func testVoiceChatNonFatalIgnoreFilter() {
    print("▶ Running: testVoiceChatNonFatalIgnoreFilter")
    let cfg = Config()
    
    // Non-fatal voice chat disconnects MUST NOT trigger game reconnect
    let voiceChatToasts = [
        "You've disconnected from Voice Chat",
        "Disconnected from Voice Chat (Error 277)",
        "Voice chat connection lost",
        "Voice Chat is currently unavailable"
    ]
    
    for toast in voiceChatToasts {
        assertTrue(
            WatcherClassifier.isIgnored(text: toast, ignorePhrases: cfg.ignorePhrases),
            "Expected '\(toast)' to be ignored"
        )
        assertFalse(
            WatcherClassifier.isFatalDisconnect(text: toast, disconnectKeywords: cfg.disconnectKeywords, ignorePhrases: cfg.ignorePhrases),
            "Expected '\(toast)' to NOT be classified as fatal disconnect"
        )
    }
}

func testReconnectButtonDetection() {
    print("▶ Running: testReconnectButtonDetection")
    let cfg = Config()
    
    let items = [
        DetectedText(text: "Something Else", boundingBox: CGRect(x: 0.1, y: 0.2, width: 0.1, height: 0.05)),
        DetectedText(text: "You've disconnected from Voice Chat", boundingBox: CGRect(x: 0.5, y: 0.9, width: 0.3, height: 0.05)),
        DetectedText(text: "Reconnect", boundingBox: CGRect(x: 0.45, y: 0.4, width: 0.1, height: 0.05)),
        DetectedText(text: "Leave", boundingBox: CGRect(x: 0.6, y: 0.4, width: 0.1, height: 0.05))
    ]
    
    let btn = WatcherClassifier.findReconnectButton(in: items, buttonText: cfg.reconnectButtonText, ignorePhrases: cfg.ignorePhrases)
    assertTrue(btn != nil, "Expected to find Reconnect button")
    assertEqual(btn?.text, "Reconnect")
    assertEqual(btn?.boundingBox.origin.x, 0.45)

    // Multi-language reconnect label support
    let polishItems = [DetectedText(text: "Połącz ponownie", boundingBox: CGRect(x: 0.48, y: 0.35, width: 0.14, height: 0.05))]
    let polishBtn = WatcherClassifier.findReconnectButton(in: polishItems, buttonText: "Reconnect, Połącz ponownie", ignorePhrases: cfg.ignorePhrases)
    assertTrue(polishBtn != nil, "Expected to find localized Reconnect button")
    assertEqual(polishBtn?.text, "Połącz ponownie")

    // MacroProfile serialization round-trip
    let macro = MacroProfile(
        enabled: true,
        recordedWidth: 1280,
        recordedHeight: 720,
        steps: [
            MacroStep(type: .mouseMoved, normX: 0.5, normY: 0.5, delayMs: 30),
            MacroStep(type: .leftDown, normX: 0.5, normY: 0.5, delayMs: 20),
            MacroStep(type: .keyDown, keyCode: 49, delayMs: 100)
        ]
    )
    if let data = try? JSONEncoder().encode(macro),
       let decoded = try? JSONDecoder().decode(MacroProfile.self, from: data) {
        assertEqual(decoded, macro)
    } else {
        assertTrue(false, "MacroProfile round-trip serialization failed")
    }
}

func testEventTargetDetectionBoundingBox() {
    print("▶ Running: testEventTargetDetectionBoundingBox")
    let cfg = Config()
    
    // Single-line detection (origin.x < 0.35)
    let leftPanelEvent = DetectedText(text: "Pumpkin Event", boundingBox: CGRect(x: 0.05, y: 0.5, width: 0.1, height: 0.08))
    let rightPanelEvent = DetectedText(text: "Tycoon Boost", boundingBox: CGRect(x: 0.75, y: 0.5, width: 0.1, height: 0.08))
    let leftNonEvent = DetectedText(text: "Settings", boundingBox: CGRect(x: 0.05, y: 0.8, width: 0.1, height: 0.05))
    
    let detectedLeft = WatcherClassifier.findEventTarget(in: [leftPanelEvent, rightPanelEvent, leftNonEvent], keywords: ["pumpkin event"])
    assertTrue(detectedLeft != nil, "Expected to find left panel event icon")
    assertEqual(detectedLeft?.text, "Pumpkin Event")
    assertEqual(detectedLeft?.boundingBox.midX, 0.10)
    assertEqual(detectedLeft?.boundingBox.midY, 0.54)
    assertEqual(detectedLeft?.clickPoint.x, 0.10)
    // Icon graphic center is directly above text (maxY: 0.58 + 1.25 * height: 0.08 = 0.68)
    assertEqual(Double(round(detectedLeft!.clickPoint.y * 100) / 100), 0.68)
    assertTrue(detectedLeft?.wholeIconBox != nil, "Expected whole icon bounding box")
    assertEqual(Double(round(detectedLeft!.wholeIconBox!.minY * 100) / 100), 0.50)
    assertEqual(Double(round(detectedLeft!.wholeIconBox!.maxY * 100) / 100), 0.78)
    
    // Multi-line detection: target center of icon graphic above first line
    let line1 = DetectedText(text: "Pumpkin", boundingBox: CGRect(x: 0.05, y: 0.52, width: 0.08, height: 0.04)) // maxY: 0.56, h: 0.04
    let line2 = DetectedText(text: "Tycoon", boundingBox: CGRect(x: 0.06, y: 0.46, width: 0.06, height: 0.04))  // minY: 0.46
    let multiDetected = WatcherClassifier.findEventTarget(in: [line1, line2], keywords: ["pumpkin tycoon"])
    assertTrue(multiDetected != nil, "Expected multi-line event target to be detected")
    assertEqual(multiDetected?.text, "Pumpkin Tycoon")
    assertEqual(multiDetected?.clickPoint.x, 0.09) // MidX of first line
    // Icon center: line1.maxY (0.56) + 1.0 * totalHeight (0.10) = 0.66
    assertEqual(Double(round(multiDetected!.clickPoint.y * 100) / 100), 0.66)
    
    // Single-line Turkey Hunt detection with dynamic icon centering using default config keywords
    let turkeySingle = DetectedText(text: "Turkey Hunt", boundingBox: CGRect(x: 0.06, y: 0.38, width: 0.06, height: 0.02)) // maxY: 0.40, h: 0.02
    let turkeyDetected = WatcherClassifier.findEventTarget(in: [turkeySingle], keywords: cfg.eventTargetKeywords)
    assertTrue(turkeyDetected != nil, "Expected Turkey Hunt to be detected using default config keywords")
    assertEqual(turkeyDetected?.clickPoint.x, 0.09)
    // Icon center: maxY (0.40) + 1.25 * h (0.02) = 0.425
    assertEqual(Double(round(turkeyDetected!.clickPoint.y * 1000) / 1000), 0.425)
    
    // Substring separation test: adjacent 'Leagues' label on same horizontal line
    let wordTurkey = DetectedWord(word: "Turkey", boundingBox: CGRect(x: 0.01, y: 0.38, width: 0.03, height: 0.02))
    let wordHung = DetectedWord(word: "Hung", boundingBox: CGRect(x: 0.045, y: 0.38, width: 0.025, height: 0.02))
    let wordLeagues = DetectedWord(word: "Leagues", boundingBox: CGRect(x: 0.08, y: 0.38, width: 0.04, height: 0.02))
    let combinedLine = DetectedText(
        text: "Turkey Hung Leagues",
        boundingBox: CGRect(x: 0.01, y: 0.38, width: 0.11, height: 0.02),
        wordBoxes: [wordTurkey, wordHung, wordLeagues]
    )
    let isolatedTarget = WatcherClassifier.findEventTarget(in: [combinedLine], keywords: ["turkey hunt"])
    assertTrue(isolatedTarget != nil, "Expected token-based match for 'turkey hunt' in 'Turkey Hung Leagues'")
    assertEqual(isolatedTarget?.text, "Turkey Hung")
    // Click X should center on the isolated keyword words (0.01..0.07 -> 0.04), NOT on combined with Leagues (0.065)
    assertEqual(Double(round(isolatedTarget!.clickPoint.x * 100) / 100), 0.04)
    
    // Fuzzy OCR matching with stylized font misreadings from live game screen ("Turkcy Hung Loagues")
    let wordTurkcy = DetectedWord(word: "Turkcy", boundingBox: CGRect(x: 0.01, y: 0.38, width: 0.03, height: 0.02))
    let wordLoagues = DetectedWord(word: "Loagues", boundingBox: CGRect(x: 0.08, y: 0.38, width: 0.04, height: 0.02))
    let liveOcrLine = DetectedText(
        text: "Turkcy Hung Loagues",
        boundingBox: CGRect(x: 0.01, y: 0.38, width: 0.11, height: 0.02),
        wordBoxes: [wordTurkcy, wordHung, wordLoagues]
    )
    let fuzzyTarget = WatcherClassifier.findEventTarget(in: [liveOcrLine], keywords: ["turkey hunt"])
    assertTrue(fuzzyTarget != nil, "Expected fuzzy match for 'turkey hunt' in live OCR line 'Turkcy Hung Loagues'")
    assertEqual(fuzzyTarget?.text, "Turkcy Hung")
    assertEqual(Double(round(fuzzyTarget!.clickPoint.x * 100) / 100), 0.04)
    
    // If only right-side target exists, it should be ignored
    let detectedRight = WatcherClassifier.findEventTarget(in: [rightPanelEvent, leftNonEvent], keywords: ["tycoon boost"])
    assertTrue(detectedRight == nil, "Right-side target should be ignored (not in event panel)")
    
    // Whole-string vs comma test:
    // Without comma ("turkey hunt"), isolated word "The Turkey" must be rejected
    let bannerItem = DetectedText(
        text: "The Turkey",
        boundingBox: CGRect(x: 0.05, y: 0.85, width: 0.08, height: 0.03),
        wordBoxes: [
            DetectedWord(word: "The", boundingBox: CGRect(x: 0.05, y: 0.85, width: 0.02, height: 0.03)),
            DetectedWord(word: "Turkey", boundingBox: CGRect(x: 0.075, y: 0.85, width: 0.05, height: 0.03))
        ]
    )
    let rejectedBanner = WatcherClassifier.findEventTarget(in: [bannerItem], keywords: ["turkey hunt"])
    assertTrue(rejectedBanner == nil, "Isolated 'The Turkey' banner must be rejected when keyword has no comma ('turkey hunt')")
    
    // With comma ("turkey, hunt"), "The Turkey" is allowed
    let acceptedWithComma = WatcherClassifier.findEventTarget(in: [bannerItem], keywords: ["turkey, hunt"])
    assertTrue(acceptedWithComma != nil, "'The Turkey' banner must be accepted when keywords contain comma ('turkey, hunt')")
    
    // Isolated "Hunt" alone must be rejected when keyword is "turkey hunt"
    let huntAloneItem = DetectedText(
        text: "Hunt",
        boundingBox: CGRect(x: 0.05, y: 0.50, width: 0.04, height: 0.03),
        wordBoxes: [DetectedWord(word: "Hunt", boundingBox: CGRect(x: 0.05, y: 0.50, width: 0.04, height: 0.03))]
    )
    let rejectedHuntAlone = WatcherClassifier.findEventTarget(in: [huntAloneItem], keywords: ["turkey hunt"])
    assertTrue(rejectedHuntAlone == nil, "Isolated 'Hunt' must be rejected when keyword is 'turkey hunt'")
    
    // Multi-line button matching whole phrase without comma ("pumpkin tycoon")
    let multiPhraseDetected = WatcherClassifier.findEventTarget(in: [line1, line2], keywords: ["pumpkin tycoon"])
    assertTrue(multiPhraseDetected != nil, "Multi-line button must match phrase 'pumpkin tycoon'")
    assertEqual(multiPhraseDetected?.text, "Pumpkin Tycoon")
}

func testPlaceIdParsing() {
    print("▶ Running: testPlaceIdParsing")
    let cmdLine1 = "/Applications/Roblox.app/Contents/MacOS/RobloxPlayer -placeId=8737899170 -launchtime=12345"
    assertEqual(WatcherUtils.parsePlaceId(from: cmdLine1), "8737899170")
    
    let cmdLine2 = "RobloxPlayer -ticket xyz -placeId=999888777"
    assertEqual(WatcherUtils.parsePlaceId(from: cmdLine2), "999888777")
    
    let cmdLineNoId = "RobloxPlayer -nothingHere"
    assertEqual(WatcherUtils.parsePlaceId(from: cmdLineNoId), nil)
}

func testAntiAfkCountdownFormatting() {
    print("▶ Running: testAntiAfkCountdownFormatting")
    assertEqual(WatcherUtils.formatCountdown(seconds: 300), "in 5m 00s")
    assertEqual(WatcherUtils.formatCountdown(seconds: 299), "in 4m 59s")
    assertEqual(WatcherUtils.formatCountdown(seconds: 65), "in 1m 05s")
    assertEqual(WatcherUtils.formatCountdown(seconds: 45), "in 45s")
    assertEqual(WatcherUtils.formatCountdown(seconds: 0), "Clicking...")
    assertEqual(WatcherUtils.formatCountdown(seconds: -1), "Clicking...")
}

func testSingleInstanceKernelLock() {
    print("▶ Running: testSingleInstanceKernelLock")
    let testLockPath = NSTemporaryDirectory() + "test_roblox_watcher_\(UUID().uuidString).lock"
    defer { unlink(testLockPath) }
    
    // First lock acquisition should succeed
    guard let fd1 = WatcherUtils.acquireKernelLock(lockFilePath: testLockPath) else {
        failureCount += 1
        print("❌ Failed to acquire primary lock on \(testLockPath)")
        return
    }
    assertTrue(fd1 >= 0)
    
    // Second lock acquisition while first is held MUST fail
    let fd2 = WatcherUtils.acquireKernelLock(lockFilePath: testLockPath)
    assertTrue(fd2 == nil, "Second lock acquisition should fail with nil while first lock is held")
    
    // Closing primary lock releases it
    close(fd1)
    
    // Third acquisition should now succeed
    if let fd3 = WatcherUtils.acquireKernelLock(lockFilePath: testLockPath) {
        assertTrue(fd3 >= 0, "Third acquisition should succeed after release")
        close(fd3)
    } else {
        failureCount += 1
        print("❌ Failed to acquire lock after release")
    }
}

func testPowerServiceSleepPrevention() {
    print("▶ Running: testPowerServiceSleepPrevention")
    let power = PowerService.shared
    
    // Initial state
    assertFalse(power.isHoldingAssertion, "PowerService should not hold assertion initially")
    
    // Enable
    let acquired = power.enableSleepPrevention(reason: "Unit Test Assertion")
    assertTrue(acquired, "enableSleepPrevention should return true")
    assertTrue(power.isHoldingAssertion, "isHoldingAssertion should be true after enable")
    
    // Redundant enable should succeed gracefully
    let redundantAcquired = power.enableSleepPrevention(reason: "Unit Test Redundant")
    assertTrue(redundantAcquired, "Redundant enable should return true")
    assertTrue(power.isHoldingAssertion)
    
    // Disable
    let released = power.disableSleepPrevention()
    assertTrue(released, "disableSleepPrevention should return true")
    assertFalse(power.isHoldingAssertion, "isHoldingAssertion should be false after disable")
    
    // Redundant disable should succeed gracefully
    let redundantReleased = power.disableSleepPrevention()
    assertTrue(redundantReleased, "Redundant disable should return true")
    assertFalse(power.isHoldingAssertion)
}

func testUpdateServiceSemverComparison() {
    print("▶ Running: testUpdateServiceSemverComparison")
    assertTrue(UpdateService.isNewerVersion(remote: "1.2.0", current: "1.1.0"))
    assertTrue(UpdateService.isNewerVersion(remote: "v1.2.0", current: "1.1.0"))
    assertTrue(UpdateService.isNewerVersion(remote: "2.0.0", current: "1.9.9"))
    assertTrue(UpdateService.isNewerVersion(remote: "1.1.1", current: "1.1.0"))
    assertFalse(UpdateService.isNewerVersion(remote: "1.1.0", current: "1.1.0"))
    assertFalse(UpdateService.isNewerVersion(remote: "v1.1.0", current: "1.1.0"))
    assertFalse(UpdateService.isNewerVersion(remote: "1.0.9", current: "1.1.0"))
    assertFalse(UpdateService.isNewerVersion(remote: "0.9.0", current: "1.0.0"))
    assertFalse(UpdateService.isNewerVersion(remote: "invalid", current: "1.0.0"))
    
    // Build metadata (+build) comparison tests (including human-readable formatted timestamps)
    assertFalse(UpdateService.isNewerVersion(remote: "1.3.0", current: "1.3.0+2026-11-21 16:17:09"))
    assertTrue(UpdateService.isNewerVersion(remote: "1.3.1", current: "1.3.0+2026-11-21 16:17:09"))
    assertFalse(UpdateService.isNewerVersion(remote: "1.2.9", current: "1.3.0+2026-11-21 16:17:09"))
    assertFalse(UpdateService.isNewerVersion(remote: "1.3.0+2026-11-21 18:00:00", current: "1.3.0+2026-11-21 16:17:09"))
}

func testLogPersistence() {
    print("▶ Running: testLogPersistence")
    let tempLogURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("test_log_\(UUID().uuidString).jsonl")
    StorageService.customLogFileURL = tempLogURL
    defer {
        StorageService.customLogFileURL = nil
        try? FileManager.default.removeItem(at: tempLogURL)
    }
    
    let logUrl = StorageService.getLogFileURL()
    assertTrue(logUrl.path.hasSuffix(".jsonl"))
    
    let testLine = "[Test] Persistent log verification \(UUID().uuidString)"
    let testBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
    let testContextBase64 = "context_\(testBase64)"
    StorageService.appendLogToFile(testLine, eventCropBase64: testBase64, contextCropBase64: testContextBase64)
    Thread.sleep(forTimeInterval: 0.15)
    
    let content = (try? String(contentsOf: logUrl, encoding: .utf8)) ?? ""
    assertTrue(content.contains(testLine), "Expected test log to contain written log line")
    assertTrue(content.contains(testBase64), "Expected test log to contain event crop base64")
    assertTrue(content.contains(testContextBase64), "Expected test log to contain context crop base64")
    
    // Verify JSON parsing of the logged line
    let matchingLine = content.components(separatedBy: "\n").filter { $0.contains(testLine) }.last ?? ""
    let record = try? JSONDecoder().decode(LogRecord.self, from: Data(matchingLine.utf8))
    assertTrue(record != nil, "Expected matching line in test log to parse as valid LogRecord")
    assertEqual(record?.message, testLine)
    assertEqual(record?.eventCropBase64, testBase64)
    assertEqual(record?.contextCropBase64, testContextBase64)
    
    // Verify exportLogFile copies the full file
    let tempExportURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("test_export_\(UUID().uuidString).jsonl")
    let exportSuccess = StorageService.exportLogFile(to: tempExportURL)
    assertTrue(exportSuccess, "Expected exportLogFile to succeed")
    let exportedContent = (try? String(contentsOf: tempExportURL, encoding: .utf8)) ?? ""
    assertTrue(exportedContent.contains(testLine), "Exported file should contain all logged lines")
    try? FileManager.default.removeItem(at: tempExportURL)
}

func testWebServerService() {
    print("▶ Running: testWebServerService")
    let ip = WebServerService.getLocalIP()
    assertTrue(ip != nil && !ip!.isEmpty, "Expected getLocalIP to return a non-empty IP address")
    
    let server = WebServerService.shared
    server.start(port: 18765)
    Thread.sleep(forTimeInterval: 0.15)
    assertTrue(server.isRunning, "Expected WebServer to be running")
    assertEqual(server.port, 18765)
    
    // Broadcast state test
    server.broadcastState("{\"test\": true}")
    server.stop()
    Thread.sleep(forTimeInterval: 0.15)
    assertFalse(server.isRunning, "Expected WebServer to be stopped")
}

func testFuzzyOcrMatching() {
    print("▶ Running: testFuzzyOcrMatching")
    // Target token: turkey
    assertTrue(WatcherClassifier.wordMatches(ocrWord: "Turkcy", targetToken: "turkey"), "Turkcy should match turkey")
    assertTrue(WatcherClassifier.wordMatches(ocrWord: "Tuntcy", targetToken: "turkey"), "Tuntcy should match turkey")
    assertTrue(WatcherClassifier.wordMatches(ocrWord: "Turkoy", targetToken: "turkey"), "Turkoy should match turkey")
    assertTrue(WatcherClassifier.wordMatches(ocrWord: "turkay", targetToken: "turkey"), "turkay should match turkey")
    
    // Target token: hunt
    assertTrue(WatcherClassifier.wordMatches(ocrWord: "Hung", targetToken: "hunt"), "Hung should match hunt")
    assertTrue(WatcherClassifier.wordMatches(ocrWord: "Hun?", targetToken: "hunt"), "Hun? should match hunt")
    assertTrue(WatcherClassifier.wordMatches(ocrWord: "Hunc", targetToken: "hunt"), "Hunc should match hunt")
    
    // Multi-line event tokens
    assertTrue(WatcherClassifier.wordMatches(ocrWord: "Purpkin", targetToken: "pumpkin"), "Purpkin should match pumpkin")
    assertTrue(WatcherClassifier.wordMatches(ocrWord: "Tycoom", targetToken: "tycoon"), "Tycoom should match tycoon")
    
    // Negative cases - unrelated UI elements must not match
    assertFalse(WatcherClassifier.wordMatches(ocrWord: "Leagues", targetToken: "turkey"), "Leagues must not match turkey")
    assertFalse(WatcherClassifier.wordMatches(ocrWord: "Loagues", targetToken: "hunt"), "Loagues must not match hunt")
    assertFalse(WatcherClassifier.wordMatches(ocrWord: "Merchant", targetToken: "turkey"), "Merchant must not match turkey")
    assertFalse(WatcherClassifier.wordMatches(ocrWord: "AutoHunt", targetToken: "hunt"), "AutoHunt must not match hunt")
    assertFalse(WatcherClassifier.wordMatches(ocrWord: "FREE", targetToken: "turkey"), "FREE must not match turkey")
    assertFalse(WatcherClassifier.wordMatches(ocrWord: "HUGE", targetToken: "hunt"), "HUGE must not match hunt")
    assertFalse(WatcherClassifier.wordMatches(ocrWord: "Rewards", targetToken: "turkey"), "Rewards must not match turkey")
}

func testIconTracerService() {
    print("▶ Running: testIconTracerService")
    
    let w = 200
    let h = 200
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var pixelData = [UInt8](repeating: 240, count: w * h * 4)
    
    // Draw 3px black border around icon at x=80..120, y=50..90
    for y in 50...90 {
        for x in 80...120 {
            let isBorder = (x <= 82 || x >= 118 || y <= 52 || y >= 88)
            let offset = (y * w + x) * 4
            if isBorder {
                pixelData[offset] = 10
                pixelData[offset + 1] = 10
                pixelData[offset + 2] = 10
                pixelData[offset + 3] = 255
            } else {
                pixelData[offset] = 255
                pixelData[offset + 1] = 150
                pixelData[offset + 2] = 20
                pixelData[offset + 3] = 255
            }
        }
    }
    
    // Draw text box border at x=80..120, y=105..125
    for y in 105...125 {
        for x in 80...120 {
            let isBorder = (x <= 81 || x >= 119 || y <= 106 || y >= 124)
            let offset = (y * w + x) * 4
            if isBorder {
                pixelData[offset] = 15
                pixelData[offset + 1] = 15
                pixelData[offset + 2] = 15
                pixelData[offset + 3] = 255
            }
        }
    }
    
    guard let ctx = CGContext(
        data: &pixelData,
        width: w,
        height: h,
        bitsPerComponent: 8,
        bytesPerRow: w * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ), let cgImg = ctx.makeImage() else {
        assertTrue(false, "Failed to create synthetic test image")
        return
    }
    
    // Text in Vision coordinates (0..1, bottom-left origin)
    let textVisionBox = CGRect(x: 0.40, y: 0.375, width: 0.20, height: 0.10)
    
    let traced = IconTracerService.traceIconBounds(in: cgImg, textBoundingBox: textVisionBox)
    assertTrue(traced != nil, "Expected IconTracer to find synthetic icon border")
    
    if let traced = traced {
        assertEqual(Double(round(traced.center.x * 100) / 100), 0.50)
        assertEqual(Double(round(traced.center.y * 100) / 100), 0.65)
        assertEqual(Double(round(traced.bounds.width * 100) / 100), 0.20)
        assertEqual(Double(round(traced.bounds.height * 100) / 100), 0.20)
    }
    
    // Fallback test: on a blank white image, refineTarget must preserve the original target
    var blankPixels = [UInt8](repeating: 255, count: w * h * 4)
    let blankCtx = CGContext(
        data: &blankPixels,
        width: w,
        height: h,
        bitsPerComponent: 8,
        bytesPerRow: w * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )
    if let blankImg = blankCtx?.makeImage() {
        let initialTarget = DetectedText(
            text: "Mock Event",
            boundingBox: textVisionBox,
            targetPoint: CGPoint(x: 0.50, y: 0.60),
            wholeIconBox: CGRect(x: 0.40, y: 0.50, width: 0.20, height: 0.20)
        )
        let refined = IconTracerService.refineTarget(initialTarget, in: blankImg)
        assertEqual(refined.clickPoint.x, 0.50)
        assertEqual(refined.clickPoint.y, 0.60)
        assertEqual(refined.text, "Mock Event")
    }
}

func testMenuGridExtraction() {
    print("▶ Running: testMenuGridExtraction")
    let w = 1000
    let h = 800
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var pixels = [UInt8](repeating: 245, count: w * h * 4)

    func drawIcon(x0: Int, y0: Int, size: Int, borderR: UInt8, borderG: UInt8, borderB: UInt8, fillR: UInt8, fillG: UInt8, fillB: UInt8) {
        for y in y0..<(y0 + size) {
            for x in x0..<(x0 + size) {
                let isBorder = (x < x0 + 3 || x >= x0 + size - 3 || y < y0 + 3 || y >= y0 + size - 3)
                let off = (y * w + x) * 4
                pixels[off] = isBorder ? borderR : fillR
                pixels[off + 1] = isBorder ? borderG : fillG
                pixels[off + 2] = isBorder ? borderB : fillB
                pixels[off + 3] = 255
            }
        }
    }

    // 2 columns x 3 rows of icons: 4 dark-outlined anchors + 1 orange-outlined event icon at row 2 col 1
    let cols = [30, 100]
    let rows = [140, 220, 300]
    let iconSize = 54
    for (rIdx, ry) in rows.enumerated() {
        for (cIdx, cx) in cols.enumerated() {
            if rIdx == 2 && cIdx == 1 {
                // Orange/crimson outline (non-black) directly below row 1 col 1
                drawIcon(x0: cx, y0: ry, size: iconSize, borderR: 180, borderG: 50, borderB: 20, fillR: 255, fillG: 140, fillB: 30)
            } else {
                drawIcon(x0: cx, y0: ry, size: iconSize, borderR: 15, borderG: 15, borderB: 15, fillR: 40, fillG: 180, fillB: 255)
            }
        }
    }

    guard let ctx = CGContext(
        data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ), let img = ctx.makeImage() else {
        assertTrue(false, "Failed to create synthetic grid image")
        return
    }

    let icons = MenuGridService.extractLeftMenuIcons(in: img)
    assertEqual(icons.count, 6)

    // Label directly below row 2 col 1 icon (y=300..354 in top-left px -> Vision maxY = 1 - 360/800 = 0.55)
    let labelVisionBox = CGRect(x: 0.095, y: 0.525, width: 0.064, height: 0.025)
    let traced = IconTracerService.traceIconBounds(in: img, textBoundingBox: labelVisionBox)
    assertTrue(traced != nil, "Expected grid-snapped trace for orange-outlined event icon")
    if let traced = traced {
        // Center of row 2 col 1 icon: x = 127/1000 = 0.127, y = 1 - 327/800 = 0.591
        assertTrue(abs(traced.center.x - 0.127) < 0.015, "Expected X center ~0.127, got \(traced.center.x)")
        assertTrue(abs(traced.center.y - 0.591) < 0.015, "Expected Y center ~0.591 (no upward spillover), got \(traced.center.y)")
    }
}

// MARK: - Main Test Runner Execution

@main
struct TestRunner {
    static func main() {
        print("==========================================")
        print("      Roblox Watcher Unit Test Suite      ")
        print("==========================================")
        let start = DispatchTime.now()
        
        testConfigDefaultsAndSerialization()
        testFatalDisconnectDetection()
        testVoiceChatNonFatalIgnoreFilter()
        testReconnectButtonDetection()
        testEventTargetDetectionBoundingBox()
        testFuzzyOcrMatching()
        testIconTracerService()
        testMenuGridExtraction()
        testPlaceIdParsing()
        testAntiAfkCountdownFormatting()
        testSingleInstanceKernelLock()
        testPowerServiceSleepPrevention()
        testUpdateServiceSemverComparison()
        testLogPersistence()
        testWebServerService()
        
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000.0
        print("==========================================")
        if failureCount == 0 {
            print("✅ ALL \(testCount) ASSERTIONS PASSED in \(String(format: "%.1f", elapsed))ms!")
            exit(0)
        } else {
            print("❌ \(failureCount) of \(testCount) ASSERTIONS FAILED in \(String(format: "%.1f", elapsed))ms!")
            exit(1)
        }
    }
}
