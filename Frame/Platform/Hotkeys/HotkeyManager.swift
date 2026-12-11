import AppKit
import Carbon.HIToolbox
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

    var shortcutLabel: String { "⌘⇧\(rawValue)" }

    var keyCode: UInt32 {
        switch self {
        case .screen: UInt32(kVK_ANSI_1)
        case .area: UInt32(kVK_ANSI_2)
        case .window: UInt32(kVK_ANSI_3)
        }
    }
}

@MainActor
final class HotkeyManager {
    private static let signature: OSType = 0x4672616D // Fram
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Frame", category: "Hotkeys")
    private var handler: EventHandlerRef?
    private var registrations: [CaptureMode: EventHotKeyRef] = [:]
    private let action: (CaptureMode) -> Void

    init(action: @escaping (CaptureMode) -> Void) {
        self.action = action
    }

    func start() -> Set<CaptureMode> {
        guard handler == nil else { return Set(registrations.keys) }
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
            return []
        }

        for mode in CaptureMode.allCases {
            var reference: EventHotKeyRef?
            let identifier = EventHotKeyID(signature: Self.signature, id: mode.rawValue)
            let result = RegisterEventHotKey(mode.keyCode, UInt32(cmdKey | shiftKey),
                                             identifier, GetApplicationEventTarget(),
                                             UInt32(kEventHotKeyExclusive), &reference)
            if result == noErr, let reference {
                registrations[mode] = reference
                logger.info("Registered \(mode.shortcutLabel, privacy: .public)")
            } else {
                logger.error("Registration failed for \(mode.shortcutLabel, privacy: .public): \(result)")
            }
        }
        return Set(registrations.keys)
    }

    func stop() {
        for reference in registrations.values { UnregisterEventHotKey(reference) }
        registrations.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
}
