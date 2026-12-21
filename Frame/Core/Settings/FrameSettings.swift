import AppKit
import Carbon.HIToolbox
import Foundation

enum FramePreferenceKeys {
    static let showMenuBarIcon = "showMenuBarIcon"
    static let saveDirectory = "saveDirectory"
    static let showSaveNotification = "showSaveNotification"
    static let penWidth = "penWidth"
    static let eraserWidth = "eraserWidth"
    static let penColorHex = "penColorHex"
    static let defaultPenColorHex = "FF0000"
    static let defaultPenWidth = 4.0
    static let defaultEraserWidth = 20.0
    static let penWidthRange = 2.0...48.0
    static let eraserWidthRange = 4.0...120.0
    static let automaticallyCopyScreenshot = "automaticallyCopyScreenshot"
    static let openEditorAfterCapture = "openEditorAfterCapture"
    static let appearance = "appearance"
    static let shortcutBindings = "shortcutBindings"
    static let schemaVersion = "settingsSchemaVersion"
}

enum AppAppearance: String, CaseIterable, Sendable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

// Global shortcut description persisted as JSON. Modifiers use Carbon's
// RegisterEventHotKey mask so a stored value needs no conversion at startup.
struct ShortcutBinding: Codable, Equatable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt32

    private static let supportedModifiers = UInt32(cmdKey | shiftKey | optionKey | controlKey)
    private static let safeGlobalModifiers = UInt32(cmdKey | optionKey | controlKey)

    /// Global shortcuts must include Command, Option or Control; Shift alone or
    /// no modifier would intercept ordinary typing system-wide.
    var isValidGlobal: Bool {
        modifiers & ~Self.supportedModifiers == 0 && modifiers & Self.safeGlobalModifiers != 0
    }

    var label: String {
        var symbols = ""
        if modifiers & UInt32(controlKey) != 0 { symbols += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { symbols += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { symbols += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { symbols += "⌘" }
        return symbols + Self.keyName(for: keyCode)
    }

    static func modifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mask: UInt32 = 0
        if flags.contains(.command) { mask |= UInt32(cmdKey) }
        if flags.contains(.shift) { mask |= UInt32(shiftKey) }
        if flags.contains(.option) { mask |= UInt32(optionKey) }
        if flags.contains(.control) { mask |= UInt32(controlKey) }
        return mask
    }

    private static func keyName(for keyCode: UInt32) -> String {
        if let name = keyNames[keyCode] { return name }
        return "Key \(keyCode)"
    }

    private static let keyNames: [UInt32: String] = {
        var names: [UInt32: String] = [
            UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C",
            UInt32(kVK_ANSI_D): "D", UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F",
            UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H", UInt32(kVK_ANSI_I): "I",
            UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
            UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O",
            UInt32(kVK_ANSI_P): "P", UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R",
            UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T", UInt32(kVK_ANSI_U): "U",
            UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
            UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",
            UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2",
            UInt32(kVK_ANSI_3): "3", UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5",
            UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7", UInt32(kVK_ANSI_8): "8",
            UInt32(kVK_ANSI_9): "9",
            UInt32(kVK_ANSI_Minus): "-", UInt32(kVK_ANSI_Equal): "=",
            UInt32(kVK_ANSI_LeftBracket): "[", UInt32(kVK_ANSI_RightBracket): "]",
            UInt32(kVK_ANSI_Backslash): "\\", UInt32(kVK_ANSI_Semicolon): ";",
            UInt32(kVK_ANSI_Quote): "'", UInt32(kVK_ANSI_Comma): ",",
            UInt32(kVK_ANSI_Period): ".", UInt32(kVK_ANSI_Slash): "/",
            UInt32(kVK_ANSI_Grave): "`",
            UInt32(kVK_Space): "Space", UInt32(kVK_Return): "↩", UInt32(kVK_Tab): "⇥",
            UInt32(kVK_Delete): "⌫", UInt32(kVK_ForwardDelete): "⌦", UInt32(kVK_Escape): "⎋",
            UInt32(kVK_LeftArrow): "←", UInt32(kVK_RightArrow): "→",
            UInt32(kVK_UpArrow): "↑", UInt32(kVK_DownArrow): "↓",
            UInt32(kVK_Home): "↖", UInt32(kVK_End): "↘",
            UInt32(kVK_PageUp): "⇞", UInt32(kVK_PageDown): "⇟",
            UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3",
            UInt32(kVK_F4): "F4", UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6",
            UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8", UInt32(kVK_F9): "F9",
            UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12",
            UInt32(kVK_F13): "F13", UInt32(kVK_F14): "F14", UInt32(kVK_F15): "F15",
            UInt32(kVK_F16): "F16", UInt32(kVK_F17): "F17", UInt32(kVK_F18): "F18",
            UInt32(kVK_F19): "F19", UInt32(kVK_F20): "F20"
        ]
        return names
    }()
}

// Persists a pen color as six uppercase hex digits; malformed values fall back
// to the documented red default instead of producing an invisible stroke.
enum PenColorCodec {
    static func normalizedHex(_ hex: String) -> String {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let body = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard body.count == 6, body.allSatisfy({ $0.isHexDigit }) else {
            return FramePreferenceKeys.defaultPenColorHex
        }
        return body
    }

    static func nsColor(hex: String) -> NSColor {
        let value = UInt32(normalizedHex(hex), radix: 16) ?? 0xFF0000
        return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                       green: CGFloat((value >> 8) & 0xFF) / 255,
                       blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

// Typed access for non-UI code. SwiftUI views observe the same UserDefaults
// keys through @AppStorage, so both layers stay on one persisted store.
struct FrameSettings {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var automaticallyCopiesScreenshot: Bool {
        defaults.bool(forKey: FramePreferenceKeys.automaticallyCopyScreenshot)
    }

    var opensEditorAfterCapture: Bool {
        defaults.bool(forKey: FramePreferenceKeys.openEditorAfterCapture)
    }

    var appearance: AppAppearance {
        AppAppearance(rawValue: defaults.string(forKey: FramePreferenceKeys.appearance) ?? "") ?? .system
    }

    var penWidth: Double {
        let value = defaults.double(forKey: FramePreferenceKeys.penWidth)
        return FramePreferenceKeys.penWidthRange.contains(value) ? value : FramePreferenceKeys.defaultPenWidth
    }

    var eraserWidth: Double {
        let value = defaults.double(forKey: FramePreferenceKeys.eraserWidth)
        return FramePreferenceKeys.eraserWidthRange.contains(value) ? value : FramePreferenceKeys.defaultEraserWidth
    }

    func loadShortcutBindings() -> [String: ShortcutBinding] {
        guard let data = defaults.data(forKey: FramePreferenceKeys.shortcutBindings),
              let decoded = try? JSONDecoder().decode([String: ShortcutBinding].self, from: data) else {
            return [:]
        }
        return decoded.filter { $0.value.isValidGlobal }
    }

    func saveShortcutBindings(_ bindings: [String: ShortcutBinding]) {
        guard let data = try? JSONEncoder().encode(bindings) else { return }
        defaults.set(data, forKey: FramePreferenceKeys.shortcutBindings)
    }
}

enum SettingsSchema {
    static let currentVersion = 1

    /// Registers defaults and migrates persisted values written by older builds
    /// or corrupted by manual edits. Runs once per launch, before any UI reads.
    static func prepare(defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            FramePreferenceKeys.showMenuBarIcon: true,
            FramePreferenceKeys.saveDirectory: "",
            FramePreferenceKeys.showSaveNotification: true,
            FramePreferenceKeys.penWidth: FramePreferenceKeys.defaultPenWidth,
            FramePreferenceKeys.eraserWidth: FramePreferenceKeys.defaultEraserWidth,
            FramePreferenceKeys.penColorHex: FramePreferenceKeys.defaultPenColorHex,
            FramePreferenceKeys.automaticallyCopyScreenshot: true,
            FramePreferenceKeys.openEditorAfterCapture: true,
            FramePreferenceKeys.appearance: AppAppearance.system.rawValue
        ])

        let storedVersion = defaults.integer(forKey: FramePreferenceKeys.schemaVersion)
        guard storedVersion < currentVersion else { return }
        if storedVersion < 1 {
            migrateToVersion1(defaults)
        }
        defaults.set(currentVersion, forKey: FramePreferenceKeys.schemaVersion)
    }

    private static func migrateToVersion1(_ defaults: UserDefaults) {
        if AppAppearance(rawValue: defaults.string(forKey: FramePreferenceKeys.appearance) ?? "") == nil {
            defaults.set(AppAppearance.system.rawValue, forKey: FramePreferenceKeys.appearance)
        }
        let pen = defaults.double(forKey: FramePreferenceKeys.penWidth)
        if !FramePreferenceKeys.penWidthRange.contains(pen) {
            defaults.set(FramePreferenceKeys.defaultPenWidth, forKey: FramePreferenceKeys.penWidth)
        }
        let eraser = defaults.double(forKey: FramePreferenceKeys.eraserWidth)
        if !FramePreferenceKeys.eraserWidthRange.contains(eraser) {
            defaults.set(FramePreferenceKeys.defaultEraserWidth, forKey: FramePreferenceKeys.eraserWidth)
        }
        let storedHex = defaults.string(forKey: FramePreferenceKeys.penColorHex) ?? ""
        let normalized = PenColorCodec.normalizedHex(storedHex)
        if normalized != storedHex.uppercased() {
            defaults.set(normalized, forKey: FramePreferenceKeys.penColorHex)
        }
        if let data = defaults.data(forKey: FramePreferenceKeys.shortcutBindings) {
            let decoded = try? JSONDecoder().decode([String: ShortcutBinding].self, from: data)
            if decoded == nil {
                defaults.removeObject(forKey: FramePreferenceKeys.shortcutBindings)
            }
        }
    }
}
