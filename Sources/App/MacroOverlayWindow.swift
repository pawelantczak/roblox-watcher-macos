import Foundation
import AppKit
import CoreGraphics

// MARK: - Floating Macro Countdown & Recording HUD

public class MacroOverlayWindow {
    public static let shared = MacroOverlayWindow()
    
    private var panel: NSPanel?
    private var label: NSTextField?
    private var subLabel: NSTextField?
    
    private init() {}
    
    public func update(countdown: Int?, isRecording: Bool, robloxBounds: CGRect?) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let bounds = robloxBounds, (countdown != nil || isRecording) else {
                self.panel?.orderOut(nil)
                return
            }
            self.ensurePanel()
            guard let panel = self.panel, let label = self.label, let sub = self.subLabel else { return }
            
            let screenHeight = NSScreen.screens.first?.frame.height ?? 1440.0
            let cocoaBoundsY = screenHeight - bounds.origin.y - bounds.height
            
            if let count = countdown {
                let w: CGFloat = 220
                let h: CGFloat = 120
                let x = bounds.origin.x + (bounds.width - w) * 0.5
                let y = cocoaBoundsY + (bounds.height - h) * 0.5
                panel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
                label.font = NSFont.monospacedDigitSystemFont(ofSize: 54, weight: .black)
                label.textColor = NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 1.0)
                label.stringValue = "\(count)"
                label.frame = NSRect(x: 0, y: 36, width: w, height: 64)
                sub.stringValue = "Macro starting..."
                sub.frame = NSRect(x: 0, y: 14, width: w, height: 20)
            } else if isRecording {
                let w: CGFloat = 310
                let h: CGFloat = 42
                let x = bounds.origin.x + (bounds.width - w) * 0.5
                let y = cocoaBoundsY + bounds.height - h - 18
                panel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
                label.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .bold)
                label.textColor = NSColor(calibratedRed: 0.96, green: 0.25, blue: 0.37, alpha: 1.0)
                label.stringValue = "● REC"
                label.frame = NSRect(x: 14, y: 11, width: 64, height: 20)
                sub.stringValue = "Move cursor outside window to stop"
                sub.frame = NSRect(x: 74, y: 11, width: 226, height: 20)
            }
            panel.orderFrontRegardless()
        }
    }
    
    private func ensurePanel() {
        guard panel == nil else { return }
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 120),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.ignoresMouseEvents = true
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        
        let container = NSView(frame: p.contentView!.bounds)
        container.autoresizingMask = [.width, .height]
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor(calibratedRed: 0.04, green: 0.06, blue: 0.11, alpha: 0.88).cgColor
        container.layer?.cornerRadius = 16
        container.layer?.borderWidth = 1.5
        container.layer?.borderColor = NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.55).cgColor
        
        let mainLbl = NSTextField(labelWithString: "")
        mainLbl.alignment = .center
        mainLbl.isBezeled = false
        mainLbl.drawsBackground = false
        
        let subLbl = NSTextField(labelWithString: "")
        subLbl.alignment = .center
        subLbl.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        subLbl.textColor = NSColor(calibratedWhite: 0.82, alpha: 1.0)
        subLbl.isBezeled = false
        subLbl.drawsBackground = false
        
        container.addSubview(mainLbl)
        container.addSubview(subLbl)
        p.contentView = container
        
        self.panel = p
        self.label = mainLbl
        self.subLabel = subLbl
    }
}
