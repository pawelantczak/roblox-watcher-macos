import Foundation

// MARK: - Persistent Storage Management

public struct StorageService {
    
    public static func getStorageDirectory() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("RobloxWatcher")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    
    public static func getConfigFileURL() -> URL {
        let local = URL(fileURLWithPath: "config.json")
        if FileManager.default.fileExists(atPath: local.path) {
            return local
        }
        return getStorageDirectory().appendingPathComponent("config.json")
    }
    
    public static func getStatsFileURL() -> URL {
        let local = URL(fileURLWithPath: "stats.json")
        if FileManager.default.fileExists(atPath: local.path) {
            return local
        }
        return getStorageDirectory().appendingPathComponent("stats.json")
    }
    
    public static func getScreenshotFileURL() -> URL {
        return getStorageDirectory().appendingPathComponent("latest_capture.png")
    }
    
    public static func getMacroFileURL() -> URL {
        return getStorageDirectory().appendingPathComponent("macro.json")
    }
    
    public static func loadMacro() -> MacroProfile {
        let file = getMacroFileURL()
        if let data = try? Data(contentsOf: file),
           let profile = try? JSONDecoder().decode(MacroProfile.self, from: data) {
            return profile
        }
        return MacroProfile()
    }
    
    public static func saveMacro(_ profile: MacroProfile) {
        let file = getMacroFileURL()
        if let encoded = try? JSONEncoder().encode(profile) {
            try? encoded.write(to: file, options: .atomic)
        }
    }
    
    public static var customLogFileURL: URL? = nil
    
    public static func getLogFileURL() -> URL {
        return customLogFileURL ?? getStorageDirectory().appendingPathComponent("watcher.jsonl")
    }
    
    private static let logFileQueue = DispatchQueue(label: "xyz.ps99clan.robloxwatcher.logqueue")
    
    public static func appendLogToFile(_ line: String, eventCropBase64: String? = nil, contextCropBase64: String? = nil) {
        logFileQueue.async {
            let fileURL = getLogFileURL()
            let record = LogRecord(message: line, eventCropBase64: eventCropBase64, contextCropBase64: contextCropBase64)
            guard let jsonData = try? JSONEncoder().encode(record),
                  let jsonString = String(data: jsonData, encoding: .utf8) else { return }
            let logLine = jsonString + "\n"
            if let data = logLine.data(using: .utf8) {
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    if let handle = try? FileHandle(forWritingTo: fileURL) {
                        handle.seekToEndOfFile()
                        handle.write(data)
                        try? handle.close()
                    }
                } else {
                    try? data.write(to: fileURL, options: .atomic)
                }
            }
        }
    }
    
    public static func exportLogFile(to targetURL: URL) -> Bool {
        return logFileQueue.sync {
            let sourceURL = getLogFileURL()
            guard FileManager.default.fileExists(atPath: sourceURL.path) else { return false }
            try? FileManager.default.removeItem(at: targetURL)
            do {
                try FileManager.default.copyItem(at: sourceURL, to: targetURL)
                return true
            } catch {
                return false
            }
        }
    }
    
    public static func loadConfig() -> Config {
        let file = getConfigFileURL()
        if let data = try? Data(contentsOf: file),
           let config = try? JSONDecoder().decode(Config.self, from: data) {
            return config
        }
        let defaultConfig = Config()
        saveConfig(defaultConfig)
        return defaultConfig
    }
    
    public static func saveConfig(_ config: Config) {
        let file = getConfigFileURL()
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let encoded = try? encoder.encode(config) {
            try? encoded.write(to: file)
        }
    }
    
    public static func loadStats() -> Stats {
        let file = getStatsFileURL()
        if let data = try? Data(contentsOf: file),
           let stats = try? JSONDecoder().decode(Stats.self, from: data) {
            return stats
        }
        return Stats()
    }
    
    public static func saveStats(_ stats: Stats) {
        let file = getStatsFileURL()
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let encoded = try? encoder.encode(stats) {
            try? encoded.write(to: file)
        }
    }
    
    public static func getAppVersion() -> String {
        if let path = Bundle.main.path(forResource: "VERSION", ofType: nil),
           let version = try? String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) {
            return version
        }
        if let infoDict = Bundle.main.infoDictionary,
           let shortVer = infoDict["CFBundleShortVersionString"] as? String {
            if let build = infoDict["CFBundleVersion"] as? String, !build.isEmpty, build != shortVer {
                return "\(shortVer)+\(build)"
            }
            return shortVer
        }
        if let version = try? String(contentsOfFile: "VERSION", encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) {
            return version
        }
        return "1.0.0"
    }
}
