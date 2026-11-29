import Foundation
import WebKit
import AppKit
import CoreGraphics

// MARK: - Dashboard Script Actions

public enum DashboardAction: String {
    case start
    case stop
    case testTeleport
    case refreshScreenshot
    case openExternal
    case getConfig
    case saveConfig
    case resetStats
    case requestPermissions
    case exportLogs
    case clearLogs
    case setAntiAfkInterval
    case setEventKeywords
    case testJump
    case setScanInterval
    case setAutoTeleport
    case setMacroEnabled
    case recordMacro
    case stopMacroRecord
    case playMacro
    case clearMacro
}

// MARK: - WebKit Script Message Bridge

public class NativeBridgeHandler: NSObject, WKScriptMessageHandler {
    public weak var webView: WKWebView?
     
    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        NativeBridgeHandler.handleAction(body: body, webView: webView)
    }
    
    public static func handleAction(body: [String: Any], webView: WKWebView? = nil) {
        guard let actionString = body["action"] as? String,
              let action = DashboardAction(rawValue: actionString) else { return }
        
        switch action {
        case .start:
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Clicked Start Watcher.")
            WatcherManager.shared.start()
        case .stop:
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Clicked Stop Watcher.")
            WatcherManager.shared.stop()
        case .testTeleport:
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Clicked Test Click.")
            WatcherManager.shared.triggerTestTeleport()
        case .refreshScreenshot:
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Refreshed window capture.")
            _ = VisionService.captureRobloxWindow(savePath: StorageService.getScreenshotFileURL().path)
        case .openExternal:
            if let urlString = body["url"] as? String, let url = URL(string: urlString) {
                NSWorkspace.shared.open(url)
            }
        case .getConfig:
            let cfg = WatcherManager.shared.config
            if let data = try? JSONEncoder().encode(cfg),
               let jsonString = String(data: data, encoding: .utf8) {
                DispatchQueue.main.async {
                    webView?.evaluateJavaScript("window.populateConfig(\(jsonString));", completionHandler: nil)
                }
            }
        case .saveConfig:
            if let cfgDict = body["config"] as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: cfgDict, options: []),
               let newCfg = try? JSONDecoder().decode(Config.self, from: data) {
                let prevEnabled = WatcherManager.shared.config.webServerEnabled
                let prevPort = WatcherManager.shared.config.webServerPort
                WatcherManager.shared.config = newCfg
                StorageService.saveConfig(newCfg)
                WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Saved settings -> \(newCfg.summaryLine)")
                if newCfg.webServerEnabled != prevEnabled || newCfg.webServerPort != prevPort {
                    if newCfg.webServerEnabled {
                        WebServerService.shared.start(port: UInt16(newCfg.webServerPort))
                    } else {
                        WebServerService.shared.stop()
                    }
                }
            }
        case .resetStats:
            WatcherManager.shared.sessionRestarts = 0
            WatcherManager.shared.stats = Stats(totalGameRestarts: 0, lastRestartTime: nil)
            StorageService.saveStats(WatcherManager.shared.stats)
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Reset restarts counter to 0.")
        case .requestPermissions:
            if !AXIsProcessTrusted() {
                let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
            if !CGPreflightScreenCaptureAccess() {
                CGRequestScreenCaptureAccess()
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }
        case .exportLogs:
            DispatchQueue.main.async {
                let panel = NSSavePanel()
                panel.title = "Save Full Roblox Watcher Log"
                panel.nameFieldStringValue = "roblox-watcher.jsonl"
                panel.canCreateDirectories = true
                panel.begin { response in
                    guard response == .OK, let targetURL = panel.url else { return }
                    if !StorageService.exportLogFile(to: targetURL) {
                        let lines = WatcherManager.shared.logs.compactMap {
                            (try? JSONEncoder().encode(LogRecord(message: $0))).flatMap { String(data: $0, encoding: .utf8) }
                        }.joined(separator: "\n") + "\n"
                        try? lines.write(to: targetURL, atomically: true, encoding: .utf8)
                    }
                    WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [System] Full log exported to: \(targetURL.lastPathComponent)")
                }
            }
        case .clearLogs:
            WatcherManager.shared.clearLogs()
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Cleared activity console.")
        case .setAntiAfkInterval:
            let val = (body["minutes"] as? Double) ?? (body["minutes"] as? Int).map(Double.init)
            if let minutes = val, minutes >= 1.0, minutes <= 19.0 {
                let seconds = minutes * 60.0
                if WatcherManager.shared.config.antiAfkIntervalSeconds != seconds {
                    WatcherManager.shared.config.antiAfkIntervalSeconds = seconds
                    StorageService.saveConfig(WatcherManager.shared.config)
                    WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Anti-AFK interval set to \(Int(minutes))m (\(Int(seconds))s).")
                }
            }
        case .setEventKeywords:
            if let kws = body["keywords"] as? [String] {
                let cleaned = kws.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                if WatcherManager.shared.config.eventTargetKeywords != cleaned {
                    WatcherManager.shared.config.eventTargetKeywords = cleaned
                    StorageService.saveConfig(WatcherManager.shared.config)
                    WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Smart Click keywords set to [\(cleaned.joined(separator: ", "))].")
                }
            }
        case .testJump:
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Clicked Test Jump.")
            WatcherManager.shared.triggerTestJump()
        case .setScanInterval:
            let val = (body["seconds"] as? Double) ?? (body["seconds"] as? Int).map(Double.init)
            if let secs = val, secs >= 1.0, secs <= 60.0 {
                WatcherManager.shared.config.checkIntervalSeconds = secs
                StorageService.saveConfig(WatcherManager.shared.config)
                WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Scan interval set to \(Int(secs))s.")
                WatcherManager.shared.onStateChanged?()
            }
        case .setAutoTeleport:
            if let enabled = body["enabled"] as? Bool {
                WatcherManager.shared.config.autoTeleportToEvent = enabled
                StorageService.saveConfig(WatcherManager.shared.config)
                WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Smart Click toggled \(enabled ? "ON" : "OFF").")
                WatcherManager.shared.onStateChanged?()
            }
        case .setMacroEnabled:
            if let enabled = body["enabled"] as? Bool {
                MacroService.shared.setEnabled(enabled)
                WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Macro toggled \(enabled ? "ON" : "OFF").")
            }
        case .recordMacro:
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Started Macro recording.")
            MacroService.shared.startRecording { WatcherManager.shared.appendLog($0) }
        case .stopMacroRecord:
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Stopped Macro recording.")
            MacroService.shared.stopRecording(save: true)
        case .playMacro:
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Triggered Macro replay.")
            DispatchQueue.global(qos: .userInitiated).async {
                MacroService.shared.replay { WatcherManager.shared.appendLog($0) }
            }
        case .clearMacro:
            MacroService.shared.clearMacro()
            WatcherManager.shared.appendLog("\(WindowService.logTimestamp()) [User Action] Cleared recorded Macro.")
        }
    }
}
