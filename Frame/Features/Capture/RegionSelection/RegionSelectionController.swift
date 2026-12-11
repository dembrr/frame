import AppKit
import CoreGraphics
import OSLog

struct SelectedRegion: Sendable {
    let displayID: CGDirectDisplayID
    let pixelRect: CGRect
    let displayPixelSize: CGSize
}

@MainActor
private final class SelectionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class RegionSelectionController: NSObject {
    private var panels: [SelectionPanel] = []
    private var completion: ((SelectedRegion?) -> Void)?
    private var started = false
    private var previousApplication: NSRunningApplication?
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Frame", category: "RegionSelection")

    var isSelecting: Bool { completion != nil }

    func cancel() { finish(nil) }

    func select(completion: @escaping (SelectedRegion?) -> Void) {
        guard self.completion == nil else { return }
        self.completion = completion
        started = false
        previousApplication = NSWorkspace.shared.frontmostApplication

        for screen in NSScreen.screens {
            guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else { continue }
            let panel = SelectionPanel(contentRect: screen.frame,
                                       styleMask: [.borderless, .nonactivatingPanel],
                                       backing: .buffered, defer: false, screen: screen)
            panel.setFrame(screen.frame, display: false)
            panel.isOpaque = false
            // Disable AppKit ordering animations and retain the smallest nonzero
            // 8-bit alpha for reliable mouse hit-testing on the selection surface.
            panel.animationBehavior = .none
            panel.backgroundColor = NSColor.white.withAlphaComponent(1.0 / 255.0)
            panel.ignoresMouseEvents = false
            panel.isMovable = false
            panel.isMovableByWindowBackground = false
            panel.hasShadow = false
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.becomesKeyOnlyIfNeeded = false
            panel.level = .popUpMenu
            panel.collectionBehavior = [.moveToActiveSpace, .canJoinAllApplications]
            panel.acceptsMouseMovedEvents = true
            let view = SelectionView(frame: CGRect(origin: .zero, size: screen.frame.size),
                                     displayID: id, scale: screen.backingScaleFactor)
            view.onStart = { [weak self, weak panel] in
                guard let self, let panel, !self.started else { return false }
                self.started = true
                self.logger.info("Region mouse-down received")
                // The display where the drag starts owns the entire selection.
                for other in self.panels where other !== panel { other.orderOut(nil) }
                panel.makeKey()
                NSCursor.crosshair.set()
                return true
            }
            view.onFinish = { [weak self] in self?.finish($0) }
            panel.contentView = view
            panels.append(panel)
        }

        guard !panels.isEmpty else { finish(nil); return }
        NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(selectionDidBecomeActive),
                                               name: NSApplication.didBecomeActiveNotification,
                                               object: NSApplication.shared)
        NotificationCenter.default.addObserver(self, selector: #selector(selectionDidResignActive),
                                               name: NSApplication.didResignActiveNotification,
                                               object: NSApplication.shared)
        for panel in panels {
            panel.displayIfNeeded()
            panel.orderFrontRegardless()
            panel.contentView.map { panel.invalidateCursorRects(for: $0) }
        }
        let cursor = NSEvent.mouseLocation
        let key = panels.first(where: { $0.frame.contains(cursor) }) ?? panels.first
        key?.makeKeyAndOrderFront(nil)
        if let key, let view = key.contentView { key.makeFirstResponder(view) }
        // A background application's NSCursor.set may not change the displayed cursor.
        // Only the transient selection takes activation; preview panels remain nonactivating.
        if !NSApplication.shared.isActive { NSApplication.shared.activate() }
        NSCursor.crosshair.set()
        // AppKit may rebuild cursor rectangles after the panel becomes key.
        // Reassert once on the next main-loop turn, even if the mouse is still.
        DispatchQueue.main.async { [weak self, weak key] in
            guard let self, let key, self.isSelecting,
                  self.panels.contains(where: { $0 === key }) else { return }
            if let view = key.contentView {
                key.invalidateCursorRects(for: view)
            }
            NSCursor.crosshair.set()
        }
        logger.info("Selection panels shown: \(self.panels.count); key: \(key?.isKeyWindow == true)")
    }

    @objc private func displaysChanged() { finish(nil) }

    @objc private func selectionDidBecomeActive() {
        guard isSelecting else { return }
        let cursor = NSEvent.mouseLocation
        if let key = panels.first(where: { $0.isKeyWindow && $0.isVisible })
            ?? panels.first(where: { $0.isVisible && $0.frame.contains(cursor) })
            ?? panels.first(where: { $0.isVisible }) {
            key.makeKeyAndOrderFront(nil)
            if let view = key.contentView {
                key.makeFirstResponder(view)
                key.invalidateCursorRects(for: view)
            }
        }
        NSCursor.crosshair.set()
    }

    @objc private func selectionDidResignActive() {
        // Do not leave invisible selection panels intercepting input after an app switch.
        finish(nil)
    }

    private func finish(_ selection: SelectedRegion?) {
        guard let callback = completion else { return }
        completion = nil
        let previous = previousApplication
        previousApplication = nil
        NotificationCenter.default.removeObserver(self)
        for panel in panels { panel.orderOut(nil); panel.close() }
        panels.removeAll()
        started = false
        NSCursor.arrow.set()
        if NSApplication.shared.isActive, let previous,
           previous.processIdentifier != ProcessInfo.processInfo.processIdentifier,
           !previous.isTerminated {
            _ = previous.activate(options: [])
        }
        callback(selection)
    }
}

@MainActor
private final class SelectionView: NSView {
    let displayID: CGDirectDisplayID
    let scale: CGFloat
    var onStart: (() -> Bool)?
    var onFinish: ((SelectedRegion?) -> Void)?
    private var start: CGPoint?
    private var current: CGRect = .null
    private var tracking: NSTrackingArea?

    init(frame: CGRect, displayID: CGDirectDisplayID, scale: CGFloat) {
        self.displayID = displayID
        self.scale = scale
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { return nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeInActiveApp, .inVisibleRect, .cursorUpdate, .mouseEnteredAndExited, .mouseMoved, .enabledDuringMouseDrag],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func rightMouseDown(with event: NSEvent) { onFinish?(nil) }

    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
    override func mouseEntered(with event: NSEvent) { NSCursor.crosshair.set() }
    override func mouseMoved(with event: NSEvent) { NSCursor.crosshair.set() }
    override func flagsChanged(with event: NSEvent) { NSCursor.crosshair.set() }

    override func mouseDown(with event: NSEvent) {
        guard onStart?() == true else { return }
        window?.makeFirstResponder(self)
        NSCursor.crosshair.set()
        start = convert(event.locationInWindow, from: nil)
        current = .null
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        NSCursor.crosshair.set()
        updateSelection(event)
    }

    override func mouseUp(with event: NSEvent) {
        guard start != nil else { return }
        updateSelection(event)
        guard let pixels = RegionGeometry.pixels(for: current, scale: scale, bounds: bounds) else {
            onFinish?(nil)
            return
        }
        onFinish?(SelectedRegion(displayID: displayID, pixelRect: pixels,
                                 displayPixelSize: CGSize(width: (bounds.width * scale).rounded(),
                                                          height: (bounds.height * scale).rounded())))
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onFinish?(nil) } // Escape
        else { super.keyDown(with: event) }
    }

    override func cancelOperation(_ sender: Any?) { onFinish?(nil) }

    private func updateSelection(_ event: NSEvent) {
        guard let start else { return }
        current = RegionGeometry.selection(from: start, to: convert(event.locationInWindow, from: nil), in: bounds)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        // The panel supplies a near-transparent input surface for mouse events.
        guard let pixels = RegionGeometry.pixels(for: current, scale: scale, bounds: bounds) else { return }

        let border = NSBezierPath(rect: current)
        NSColor.black.setStroke()
        border.lineWidth = 2
        border.stroke()
        NSColor.white.setStroke()
        border.lineWidth = 1
        border.stroke()

        let text = "\(Int(pixels.width)) × \(Int(pixels.height)) px" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let size = text.size(withAttributes: attributes)
        let padding: CGFloat = 5
        let labelSize = CGSize(width: size.width + padding * 2, height: size.height + padding * 2)
        let x = max(bounds.minX, min(current.minX, bounds.maxX - labelSize.width))
        let below = current.maxY + padding
        let y = below + labelSize.height <= bounds.maxY ? below : max(bounds.minY, current.minY - labelSize.height - padding)
        let label = CGRect(origin: CGPoint(x: x, y: y), size: labelSize)
        NSColor.black.withAlphaComponent(0.85).setFill()
        NSBezierPath(roundedRect: label, xRadius: 4, yRadius: 4).fill()
        text.draw(at: CGPoint(x: x + padding, y: y + padding), withAttributes: attributes)
    }
}
