import Foundation
import AppKit
import CoreGraphics

// MARK: - Watcher Controller Engine

public class WatcherManager {
    public static let shared = WatcherManager()
    
    public private(set) var isRunning: Bool = false
    private var workerThread: Thread?
    private var shouldStop: Bool = false
    
    public var logs: [String] = []
    private let logLock = NSLock()
    
    public var config: Config = StorageService.loadConfig()
    public var stats: Stats = StorageService.loadStats()
    public var sessionRestarts: Int = 0
    public var lastKnownPlaceId: String? = nil
    
    public var latestEventCropBase64: String? = nil
    public var latestEventNormalizedCoords: CGPoint? = nil
    public var latestEventMatchedText: String? = nil
    public var lastAntiAfkClickTimestamp: Date = Date()
    public var sessionStartTimestamp: Date? = nil
    public var lastScanTimestamp: Date = .distantPast
    public var lastActionTimestamp: Date = .distantPast
    public var recognizedTargets: [RecognizedTargetInfo] = []
    public var lastClickedTarget: RecognizedTargetInfo? = nil
    private var activeLoggedTargetKeys: Set<String> = []
    public var onStateChanged: (() -> Void)? = nil
    
    public init() { lastKnownPlaceId = config.placeId }
    
    public func appendLog(_ line: String, eventCropBase64: String? = nil, contextCropBase64: String? = nil) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        logLock.lock()
        logs.append(trimmed)
        if logs.count > 200 { logs.removeFirst() }
        logLock.unlock()
        StorageService.appendLogToFile(trimmed, eventCropBase64: eventCropBase64, contextCropBase64: contextCropBase64)
    }
    
    public func clearLogs() {
        logLock.lock(); logs.removeAll(); logLock.unlock()
    }
    
    public func getRecentLogs() -> [String] {
        logLock.lock()
        defer { logLock.unlock() }
        return Array(logs.suffix(200))
    }
    
    public func start() {
        guard !isRunning else { return }
        isRunning = true
        shouldStop = false
        sessionRestarts = 0
        lastAntiAfkClickTimestamp = Date()
        sessionStartTimestamp = Date()
        onStateChanged?()
        
        workerThread = Thread { [weak self] in
            guard let self = self else { return }
            self.config = StorageService.loadConfig()
            self.stats = StorageService.loadStats()
            self.appendLog("\(WindowService.logTimestamp()) [System] Roblox Watcher v\(StorageService.getAppVersion()) starting...")
            self.appendLog("\(WindowService.logTimestamp()) [Config] \(self.config.summaryLine)")
            PowerService.shared.enableSleepPrevention(reason: "Roblox Watcher Monitoring & Keep-Alive")
            self.appendLog("\(WindowService.logTimestamp()) [Power] Display sleep & auto-lock prevention active.")
            self.runLoop()
        }
        workerThread?.start()
    }
    
    public func stop() {
        guard isRunning else { return }
        shouldStop = true
        isRunning = false
        sessionStartTimestamp = nil
        activeLoggedTargetKeys.removeAll()
        onStateChanged?()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            PowerService.shared.disableSleepPrevention()
            self?.appendLog("\(WindowService.logTimestamp()) [Power] Display sleep prevention released.")
            self?.appendLog("\(WindowService.logTimestamp()) [System] Stopped watcher engine.")
        }
    }
    
    public func triggerTestTeleport() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            self.appendLog("\(WindowService.logTimestamp()) [Action] Manual test teleport triggered...")
            GameService.executeManualEventClick(keywords: self.config.eventTargetKeywords, logger: { self.appendLog($0, eventCropBase64: $1) }, onFound: { self.latestEventNormalizedCoords = $0; self.latestEventMatchedText = $1 })
        }
    }
    
    public func triggerTestJump() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            guard let win = WindowService.findRobloxWindow() else { self.appendLog("\(WindowService.logTimestamp()) [Warning] Test Jump skipped: Roblox window not found."); return }
            InputService.clickRobloxCenterInBackground(bounds: win.bounds, pid: win.ownerPID) { self.appendLog($0) }
        }
    }
    
    private func isSameTarget(_ a: RecognizedTargetInfo, _ b: RecognizedTargetInfo) -> Bool {
        guard a.kind == b.kind && a.label == b.label else { return false }
        if a.cropBase64 == b.cropBase64 { return true }
        return abs(a.normPoint.x - b.normPoint.x) < 0.008 && abs(a.normPoint.y - b.normPoint.y) < 0.008
    }

    private func recordCycleTarget(kind: String, label: String, crop: String, norm: CGPoint, box: CGRect, in image: CGImage, logMessage: String, into cycleTargets: inout [RecognizedTargetInfo], keys: inout Set<String>) {
        cycleTargets.append(RecognizedTargetInfo(kind: kind, label: label, cropBase64: crop, normPoint: norm))
        let key = "\(kind):\(label)"
        keys.insert(key)
        if !activeLoggedTargetKeys.contains(key) {
            let contextCrop = VisionService.cropBase64(from: image, boundingBox: box, scale: 5.0)
            appendLog(logMessage, eventCropBase64: crop, contextCropBase64: contextCrop)
        }
    }
    
    private func runLoop() {
        let screenshotPath = StorageService.getScreenshotFileURL().path
        self.lastAntiAfkClickTimestamp = Date()
        let logTime = WindowService.logTimestamp
        appendLog("\(logTime()) [Config] Check Interval: \(config.checkIntervalSeconds)s | Target: \(config.reconnectButtonText)")
        appendLog("\(logTime()) [Status] Watcher is actively monitoring screen.\n")
        
        while !shouldStop {
            autoreleasepool {
                let now = Date()
                if let currentRoblox = WindowService.findRobloxProcess() {
                    if let pid = currentRoblox.placeId, pid != lastKnownPlaceId {
                        lastKnownPlaceId = pid
                        appendLog("\(logTime()) [Process] Active Place ID updated: \(pid)")
                    }
                    appendLog("\(logTime()) [Process] Roblox running (PID: \(currentRoblox.pid), Place: \(lastKnownPlaceId ?? "--")) | Restarts: \(sessionRestarts)")
                } else {
                    appendLog("\(logTime()) [Process] RobloxPlayer is not running.")
                }
                
                // 2. Cooldown Evaluation
                let elapsed = now.timeIntervalSince(lastActionTimestamp)
                let inCooldown = elapsed < config.reconnectCooldownSeconds
                
                if inCooldown {
                    let remaining = Int(config.reconnectCooldownSeconds - elapsed)
                    appendLog("\(logTime()) [Cooldown] Reconnect cooldown active (\(remaining)s remaining).")
                } else {
                    // 3. Screen Capture & OCR (Roblox Window ONLY)
                    if let (screenImage, winBounds) = VisionService.captureRobloxWindow(savePath: screenshotPath) {
                        let (detectedItems, durationMs) = VisionService.scanScreenForText(image: screenImage)
                        self.lastScanTimestamp = Date()
                        appendLog("\(logTime()) [OCR] Scanned Roblox window (\(Int(winBounds.width))x\(Int(winBounds.height))) in \(String(format: "%.1f", durationMs))ms: \(detectedItems.count) text segments")
                        var cycleTargets: [RecognizedTargetInfo] = []
                        var currentTargetKeys: Set<String> = []
                        
                        // Crop Event Icon for Debug UI if enabled
                        if config.autoTeleportToEvent {
                            var target = WatcherClassifier.findEventTarget(in: detectedItems, keywords: config.eventTargetKeywords)
                            if target == nil {
                                let sidebarItems = VisionService.scanLeftSidebarForText(image: screenImage)
                                target = WatcherClassifier.findEventTarget(in: sidebarItems, keywords: config.eventTargetKeywords)
                            }
                            if let target = target {
                                let refinedTarget = IconTracerService.refineTarget(target, in: screenImage)
                                let cropBox = refinedTarget.wholeIconBox ?? refinedTarget.boundingBox
                                if let base64 = VisionService.cropBase64(from: screenImage, boundingBox: cropBox) {
                                    let norm = CGPoint(x: refinedTarget.clickPoint.x, y: 1.0 - refinedTarget.clickPoint.y)
                                    self.latestEventCropBase64 = base64
                                    self.latestEventNormalizedCoords = norm
                                    self.latestEventMatchedText = refinedTarget.text
                                    recordCycleTarget(kind: "event", label: refinedTarget.text, crop: base64, norm: norm, box: cropBox, in: screenImage, logMessage: "\(logTime()) [Event Icon] Recognized \"\(refinedTarget.text)\" on UI (icon logged to file)", into: &cycleTargets, keys: &currentTargetKeys)
                                }
                            } else {
                                (self.latestEventCropBase64, self.latestEventNormalizedCoords, self.latestEventMatchedText) = (nil, nil, nil)
                            }
                        }
                        
                        var isDisconnected = false
                        var reconnectBox: CGRect? = nil
                        var matchedKeyword = ""
                        if let btn = WatcherClassifier.findReconnectButton(in: detectedItems, buttonText: config.reconnectButtonText, ignorePhrases: config.ignorePhrases) {
                            reconnectBox = btn.boundingBox; isDisconnected = true; matchedKeyword = "\"\(btn.text)\" button"
                            if let rCrop = VisionService.cropBase64(from: screenImage, boundingBox: btn.boundingBox) {
                                let norm = CGPoint(x: btn.boundingBox.midX, y: 1.0 - btn.boundingBox.midY)
                                recordCycleTarget(kind: "reconnect", label: btn.text, crop: rCrop, norm: norm, box: btn.boundingBox, in: screenImage, logMessage: "\(logTime()) [Reconnect] Recognized \"\(btn.text)\" at (\(Int(winBounds.origin.x + norm.x * winBounds.width)), \(Int(winBounds.origin.y + norm.y * winBounds.height))) (icon logged to file)", into: &cycleTargets, keys: &currentTargetKeys)
                            }
                        }
                        if let item = detectedItems.first(where: { WatcherClassifier.isFatalDisconnect(text: $0.text, disconnectKeywords: config.disconnectKeywords, ignorePhrases: config.ignorePhrases) }) {
                            isDisconnected = true
                            if matchedKeyword.isEmpty { matchedKeyword = item.text }
                            if let dCrop = VisionService.cropBase64(from: screenImage, boundingBox: item.boundingBox) {
                                let norm = CGPoint(x: item.boundingBox.midX, y: 1.0 - item.boundingBox.midY)
                                recordCycleTarget(kind: "disconnect", label: item.text, crop: dCrop, norm: norm, box: item.boundingBox, in: screenImage, logMessage: "\(logTime()) [Disconnect] Recognized \"\(item.text)\" at (\(Int(winBounds.origin.x + norm.x * winBounds.width)), \(Int(winBounds.origin.y + norm.y * winBounds.height))) (icon logged to file)", into: &cycleTargets, keys: &currentTargetKeys)
                            }
                        }
                        activeLoggedTargetKeys = currentTargetKeys
                        var historical = self.recognizedTargets.map { RecognizedTargetInfo(kind: $0.kind, label: $0.label, cropBase64: $0.cropBase64, normPoint: $0.normPoint, isHistorical: true) }
                        for t in cycleTargets {
                            historical.removeAll { isSameTarget($0, t) }
                        }
                        self.recognizedTargets = Array((cycleTargets + historical).prefix(20))
                        
                        if isDisconnected {
                            stats.totalGameRestarts += 1
                            sessionRestarts += 1
                            stats.lastRestartTime = logTime()
                            StorageService.saveStats(stats)
                            
                            appendLog("\n\(logTime()) [ALERT] Disconnect detected on Roblox window! Matched: \(matchedKeyword)")
                            appendLog("\(logTime()) [Stats] Session Restarts: \(sessionRestarts) (All-time Total: \(stats.totalGameRestarts))")
                            lastActionTimestamp = now
                            
                            if let box = reconnectBox, config.autoClickReconnect {
                                appendLog("\(logTime()) [Decision] Identified \(matchedKeyword). Dispatching click...")
                                let pt = CGPoint(x: winBounds.origin.x + Double(box.midX) * winBounds.width, y: winBounds.origin.y + (1.0 - Double(box.midY)) * winBounds.height)
                                InputService.clickScreenAtPoint(point: pt, label: "Reconnect Button") { self.appendLog($0) }
                                runPostReconnectActions(screenshotPath: screenshotPath)
                            } else if config.autoRelaunchOnKick {
                                appendLog("\(logTime()) [Decision] Reconnect button not found. Relaunching game...")
                                GameService.killAndRelaunchGame(placeId: lastKnownPlaceId, vipUrl: config.vipServerUrl) { self.appendLog($0) }
                                runPostReconnectActions(screenshotPath: screenshotPath)
                            }
                        } else {
                            if let sample = detectedItems.prefix(3).map({ "\"\($0.text)\"" }) as [String]?, !sample.isEmpty {
                                appendLog("\(logTime()) [Check] Game healthy. Screen samples: [\(sample.joined(separator: ", "))]")
                            } else {
                                appendLog("\(logTime()) [Check] Game healthy. No disconnect dialog present.")
                            }
                            
                            // Anti-AFK Keep-Alive Click (background focus-click)
                            if self.config.antiAfkEnabled && now.timeIntervalSince(self.lastAntiAfkClickTimestamp) >= self.config.antiAfkIntervalSeconds {
                                self.lastAntiAfkClickTimestamp = now
                                let liveWin = WindowService.findRobloxWindow()
                                let currentBounds = liveWin?.bounds ?? winBounds
                                let targetPid = liveWin?.ownerPID ?? (WindowService.findRobloxProcess()?.pid ?? 0)
                                if targetPid > 0 {
                                    InputService.clickRobloxCenterInBackground(bounds: currentBounds, pid: targetPid) { self.appendLog($0) }
                                }
                            }
                        }
                    } else {
                        appendLog("\(logTime()) [Warning] Screen capture failed. Verify Screen Recording permissions.")
                    }
                }
            }
            
            // Sleep check interval in chunks of 0.5s for fast cancellation
            let steps = Int(max(1.0, config.checkIntervalSeconds) * 2)
            for _ in 0..<steps {
                if shouldStop { break }
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
    }

    private func runPostReconnectActions(screenshotPath: String) {
        if config.autoTeleportToEvent { GameService.teleportToEventArea(screenshotPath: screenshotPath, targetKeywords: config.eventTargetKeywords) { self.appendLog($0, eventCropBase64: $1) } }
        if MacroService.shared.profile.enabled { MacroService.shared.replay { self.appendLog($0) } }
    }
}
