import AppKit
import Carbon.HIToolbox
import Combine
import OSLog

enum CaptureMode: UInt32, CaseIterable, Sendable {
    case screen = 1, area, window

    var title: String {
        switch self {
        case .screen: "Capture Screen"
        case .area: "Capture Area"
        case .window: "Capture Window"
        }
    }

    var storageKey: String {
        switch self {
        case .screen: "screen"
        case .area: "area"
        case .window: "window"
        }
    }

    var defaultBinding: ShortcutBinding {
        switch self {
        case .screen: ShortcutBinding(keyCode: UInt32(kVK_ANSI_1), modifiers: UInt32(cmdKey | shiftKey))
        case .area: ShortcutBinding(keyCode: UInt32(kVK_ANSI_2), modifiers: UInt32(cmdKey | shiftKey))
        case .window: ShortcutBinding(keyCode: UInt32(kVK_ANSI_3), modifiers: UInt32(cmdKey | shiftKey))
        }
    }
}

enum HotkeyUpdateOutcome: Equatable {
    case success
    case duplicate(CaptureMode)
    case unavailable
    case invalid
}

@MainActor
final class HotkeyManager: ObservableObject {
    private static let signature: OSType = 0x4672616D // Fram
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Frame", category: "Hotkeys")
    private var handler: EventHandlerRef?
    private var registrations: [CaptureMode: EventHotKeyRef] = [:]
    @Published private(set) var bindings: [CaptureMode: ShortcutBinding]
    @Published private(set) var registered: Set<CaptureMode> = []
    var onChange: (() -> Void)?
    private let action: (CaptureMode) -> Void

    init(action: @escaping (CaptureMode) -> Void) {
        self.action = action
        let stored = FrameSettings().loadShortcutBindings()
        var initial: [CaptureMode: ShortcutBinding] = [:]
        for mode in CaptureMode.allCases {
            if let binding = stored[mode.storageKey], binding.isValidGlobal {
                initial[mode] = binding
            } else {
                initial[mode] = mode.defaultBinding
            }
        }
        self.bindings = initial
    }

    func binding(for mode: CaptureMode) -> ShortcutBinding {
        bindings[mode] ?? mode.defaultBinding
    }

    func start() {
        guard handler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID(signature: 0, id: 0)
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard result == noErr, identifier.signature == 0x4672616D,
                  let mode = CaptureMode(rawValue: identifier.id) else {
                return OSStatus(eventNotHandledErr)
            }
            // Application event-target handlers execute on the main event loop.
            return MainActor.assumeIsolated {
                let manager = Unmanaged<HotkeyManager>.fromOpaque(context).takeUnretainedValue()
                manager.action(mode)
                return OSStatus(noErr)
            }
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else {
            logger.error("Hotkey handler installation failed: \(status)")
            registered = []
            onChange?()
            return
        }

        for mode in CaptureMode.allCases {
            let binding = binding(for: mode)
            if register(binding, for: mode) {
                logger.info("Registered \(mode.title, privacy: .public): \(binding.label, privacy: .public)")
            } else {
                logger.error("Registration failed for \(binding.label, privacy: .public)")
            }
        }
        registered = Set(registrations.keys)
        onChange?()
    }

    private func register(_ binding: ShortcutBinding, for mode: CaptureMode) -> Bool {
        var reference: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: Self.signature, id: mode.rawValue)
        let result = RegisterEventHotKey(binding.keyCode, binding.modifiers,
                                         identifier, GetApplicationEventTarget(),
                                         UInt32(kEventHotKeyExclusive), &reference)
        guard result == noErr, let reference else { return false }
        registrations[mode] = reference
        return true
    }

    /// Registers a new shortcut before releasing the previous one, so a failed
    /// registration keeps the old working combination and its persisted value.
    func update(_ mode: CaptureMode, to binding: ShortcutBinding) -> HotkeyUpdateOutcome {
        guard binding.isValidGlobal else { return .invalid }
        if let other = CaptureMode.allCases.first(where: { $0 != mode && self.binding(for: $0) == binding }) {
            return .duplicate(other)
        }
        if self.binding(for: mode) == binding, registrations[mode] != nil { return .success }
        guard handler != nil else { return .unavailable }

        var reference: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: Self.signature, id: mode.rawValue)
        let result = RegisterEventHotKey(binding.keyCode, binding.modifiers, identifier,
                                         GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &reference)
        guard result == noErr, let reference else {
            logger.error("Rebind failed for \(mode.title, privacy: .public): \(binding.label, privacy: .public)")
            return .unavailable
        }
        if let old = registrations[mode] { UnregisterEventHotKey(old) }
        registrations[mode] = reference
        bindings[mode] = binding
        registered = Set(registrations.keys)
        persistBindings()
        onChange?()
        return .success
    }

    func reset(_ mode: CaptureMode) -> HotkeyUpdateOutcome {
        update(mode, to: mode.defaultBinding)
    }

    private func persistBindings() {
        var stored: [String: ShortcutBinding] = [:]
        for (mode, binding) in bindings { stored[mode.storageKey] = binding }
        FrameSettings().saveShortcutBindings(stored)
    }

    func stop() {
        for reference in registrations.values { UnregisterEventHotKey(reference) }
        registrations.removeAll()
        registered = []
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
}
