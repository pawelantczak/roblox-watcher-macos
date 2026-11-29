import Foundation
import CoreGraphics
import AppKit

// MARK: - Macro Recording & Size-Locked Replay Service

public class MacroService {
    public static let shared = MacroService()
    
    public private(set) var profile: MacroProfile = StorageService.loadMacro()
    public private(set) var isRecording: Bool = false
    public private(set) var isReplaying: Bool = false
    
    public var onStateChanged: (() -> Void)? = nil
    public var onOverlayUpdate: ((_ countdown: Int?, _ isRec: Bool, _ bounds: CGRect?) -> Void)? = nil
    
    private var eventTap: CFMachPort? = nil
    private var runLoopSource: CFRunLoopSource? = nil
    private var tapRunLoop: CFRunLoop? = nil
    private var recordedBounds: CGRect = .zero
    private var recordedSteps: [MacroStep] = []
    private var lastEventTime: Date = Date()
    private var lastMoveTime: Date = .distantPast
    private var cancelCountdown: Bool = false
    private let lock = NSLock()
    private var activeLogger: ((String) -> Void)? = nil
    
    private init() {}
    
    public func setEnabled(_ enabled: Bool) {
        profile.enabled = enabled
        StorageService.saveMacro(profile)
        onStateChanged?()
    }
    
    public func clearMacro() {
        stopRecording(save: false)
        profile = MacroProfile(enabled: false, recordedWidth: 0, recordedHeight: 0, steps: [])
        StorageService.saveMacro(profile)
        onStateChanged?()
    }
    
    public func startRecording(logger: ((String) -> Void)? = nil) {
        guard !isRecording && !isReplaying else { return }
        guard AXIsProcessTrusted() else {
            logger?("\(WindowService.logTimestamp()) [Macro] Accessibility permission required to record macro.")
            return
        }
        guard let win = WindowService.findRobloxWindow() else {
            logger?("\(WindowService.logTimestamp()) [Macro] Roblox window not found. Bring Roblox into view before recording.")
            return
        }
        
        isRecording = true
        cancelCountdown = false
        activeLogger = logger
        recordedBounds = win.bounds
        recordedSteps = []
        onStateChanged?()
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            WindowService.activateRoblox()
            if let liveWin = WindowService.findRobloxWindow() {
                self.recordedBounds = liveWin.bounds
            }
            
            // 3... 2... 1... countdown (1.5s per step)
            for step in [3, 2, 1] {
                if self.cancelCountdown { self.finishCancel(); return }
                self.onOverlayUpdate?(step, false, self.recordedBounds)
                Thread.sleep(forTimeInterval: 1.5)
            }
            if self.cancelCountdown { self.finishCancel(); return }
            
            // Re-capture bounds right before recording starts
            if let liveWin = WindowService.findRobloxWindow() {
                self.recordedBounds = liveWin.bounds
            }
            self.lastEventTime = Date()
            self.lastMoveTime = .distantPast
            self.onOverlayUpdate?(nil, true, self.recordedBounds)
            logger?("\(WindowService.logTimestamp()) [Macro] Recording started (\(Int(self.recordedBounds.width))x\(Int(self.recordedBounds.height))). Move cursor outside Roblox window to stop.")
            self.runEventTap()
        }
    }
    
    public func stopRecording(save: Bool = true) {
        cancelCountdown = true
        lock.lock()
        let wasRecording = isRecording
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let rl = tapRunLoop { CFRunLoopStop(rl) }
        eventTap = nil
        runLoopSource = nil
        tapRunLoop = nil
        isRecording = false
        let steps = recordedSteps
        let bounds = recordedBounds
        lock.unlock()
        
        onOverlayUpdate?(nil, false, nil)
        guard wasRecording else { return }
        
        if save && !steps.isEmpty {
            profile = MacroProfile(
                enabled: true,
                recordedWidth: Double(bounds.width),
                recordedHeight: Double(bounds.height),
                steps: steps
            )
            StorageService.saveMacro(profile)
            activeLogger?("\(WindowService.logTimestamp()) [Macro] Saved \(steps.count) steps at \(Int(bounds.width))x\(Int(bounds.height)).")
        } else if save {
            activeLogger?("\(WindowService.logTimestamp()) [Macro] Recording stopped with 0 steps.")
        }
        onStateChanged?()
    }
    
    private func finishCancel() {
        isRecording = false
        onOverlayUpdate?(nil, false, nil)
        onStateChanged?()
    }
    
    private func runEventTap() {
        let mask: CGEventMask =
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue) |
            (1 << CGEventType.rightMouseDown.rawValue) |
            (1 << CGEventType.rightMouseUp.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)
        
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
                let svc = Unmanaged<MacroService>.fromOpaque(refcon).takeUnretainedValue()
                svc.handleTapEvent(type: type, event: event)
                return Unmanaged.passUnretained(event)
            },
            userInfo: selfPtr
        ) else {
            activeLogger?("\(WindowService.logTimestamp()) [Macro] Failed to create event tap. Verify Accessibility permission.")
            stopRecording(save: false)
            return
        }
        
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        lock.lock()
        eventTap = tap
        runLoopSource = source
        tapRunLoop = CFRunLoopGetCurrent()
        lock.unlock()
        
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        CFRunLoopRun()
    }
    
    private func handleTapEvent(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        let now = Date()
        let loc = event.location
        let isMouse = (type == .leftMouseDown || type == .leftMouseUp || type == .rightMouseDown || type == .rightMouseUp || type == .mouseMoved || type == .leftMouseDragged)
        
        if isMouse && !recordedBounds.contains(loc) {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.stopRecording(save: true) }
            return
        }
        if type == .keyDown && event.getIntegerValueField(.keyboardEventKeycode) == 53 {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.stopRecording(save: true) }
            return
        }
        
        if type == .mouseMoved || type == .leftMouseDragged {
            if now.timeIntervalSince(lastMoveTime) < 0.030 { return } // 30ms throttle
            lastMoveTime = now
        }
        
        let stepType: MacroStepType
        switch type {
        case .leftMouseDown: stepType = .leftDown
        case .leftMouseUp: stepType = .leftUp
        case .rightMouseDown: stepType = .rightDown
        case .rightMouseUp: stepType = .rightUp
        case .mouseMoved, .leftMouseDragged: stepType = .mouseMoved
        case .keyDown: stepType = .keyDown
        case .keyUp: stepType = .keyUp
        default: return
        }
        
        let delayMs = min(5000, max(0, Int(now.timeIntervalSince(lastEventTime) * 1000.0)))
        lastEventTime = now
        let normX = (loc.x - recordedBounds.origin.x) / max(1.0, recordedBounds.width)
        let normY = (loc.y - recordedBounds.origin.y) / max(1.0, recordedBounds.height)
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        
        lock.lock()
        recordedSteps.append(MacroStep(type: stepType, normX: normX, normY: normY, keyCode: keyCode, delayMs: delayMs))
        lock.unlock()
    }
    
    public func replay(logger: ((String) -> Void)? = nil) {
        guard !isRecording && !isReplaying, !profile.steps.isEmpty else { return }
        isReplaying = true
        onStateChanged?()
        defer { isReplaying = false; onStateChanged?() }
        
        WindowService.activateRoblox()
        if profile.recordedWidth >= 200 && profile.recordedHeight >= 200 {
            _ = WindowService.resizeRobloxWindow(width: profile.recordedWidth, height: profile.recordedHeight)
        }
        guard let win = WindowService.findRobloxWindow() else {
            logger?("\(WindowService.logTimestamp()) [Macro] Replay aborted: Roblox window not found.")
            return
        }
        
        logger?("\(WindowService.logTimestamp()) [Macro] Replaying \(profile.steps.count) steps on \(Int(win.bounds.width))x\(Int(win.bounds.height)) window...")
        for step in profile.steps {
            if step.delayMs > 0 { usleep(useconds_t(step.delayMs * 1000)) }
            let pt = CGPoint(
                x: win.bounds.origin.x + step.normX * win.bounds.width,
                y: win.bounds.origin.y + step.normY * win.bounds.height
            )
            switch step.type {
            case .mouseMoved:
                CGWarpMouseCursorPosition(pt)
                CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: pt, mouseButton: .left)?.post(tap: .cghidEventTap)
            case .leftDown, .leftUp, .rightDown, .rightUp:
                if step.type == .leftDown || step.type == .rightDown { CGWarpMouseCursorPosition(pt) }
                let mType: CGEventType = (step.type == .leftDown) ? .leftMouseDown : (step.type == .leftUp) ? .leftMouseUp : (step.type == .rightDown) ? .rightMouseDown : .rightMouseUp
                let btn: CGMouseButton = (step.type == .rightDown || step.type == .rightUp) ? .right : .left
                CGEvent(mouseEventSource: nil, mouseType: mType, mouseCursorPosition: pt, mouseButton: btn)?.post(tap: .cghidEventTap)
            case .keyDown, .keyUp:
                CGEvent(keyboardEventSource: nil, virtualKey: step.keyCode, keyDown: step.type == .keyDown)?.post(tap: .cghidEventTap)
            }
        }
        logger?("\(WindowService.logTimestamp()) [Macro] Replay finished.")
    }
}
