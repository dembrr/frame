import AppKit
import Carbon.HIToolbox
import Foundation

@main
enum SettingsChecks {
    static func main() {
        let suite = "FrameSettingsChecks-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        // Shortcut value semantics.
        let screen = ShortcutBinding(keyCode: UInt32(kVK_ANSI_1), modifiers: UInt32(cmdKey | shiftKey))
        precondition(screen.label == "⇧⌘1")
        precondition(screen.isValidGlobal)
        precondition(!ShortcutBinding(keyCode: UInt32(kVK_ANSI_1), modifiers: UInt32(shiftKey)).isValidGlobal)
        precondition(ShortcutBinding(keyCode: UInt32(kVK_ANSI_1), modifiers: UInt32(optionKey)).isValidGlobal)
        precondition(ShortcutBinding(keyCode: UInt32(kVK_ANSI_1), modifiers: UInt32(controlKey)).isValidGlobal)
        precondition(!ShortcutBinding(keyCode: UInt32(kVK_ANSI_1), modifiers: 0).isValidGlobal)
        precondition(!ShortcutBinding(keyCode: UInt32(kVK_ANSI_1), modifiers: 0xFFFF).isValidGlobal)
        precondition(ShortcutBinding.modifiers(from: [.command, .shift]) == UInt32(cmdKey | shiftKey))
        precondition(ShortcutBinding.modifiers(from: [.option, .control]) == UInt32(optionKey | controlKey))

        // Pen color normalization.
        precondition(PenColorCodec.normalizedHex("#ff00aa") == "FF00AA")
        precondition(PenColorCodec.normalizedHex("0a0b0c") == "0A0B0C")
        precondition(PenColorCodec.normalizedHex("zzzzzz") == "FF0000")
        precondition(PenColorCodec.normalizedHex("") == "FF0000")
        let teal = PenColorCodec.nsColor(hex: "#00FF80").usingColorSpace(.sRGB)!
        precondition(abs(teal.redComponent) < 0.01 && abs(teal.greenComponent - 1) < 0.01 && abs(teal.blueComponent - 0.5) < 0.01)

        // Defaults are registered on first launch.
        SettingsSchema.prepare(defaults: defaults)
        let first = FrameSettings(defaults: defaults)
        precondition(first.automaticallyCopiesScreenshot)
        precondition(first.opensEditorAfterCapture)
        precondition(first.appearance == .system)
        precondition(first.penWidth == 4.0)
        precondition(first.eraserWidth == 20.0)
        precondition(defaults.bool(forKey: FramePreferenceKeys.showMenuBarIcon))
        precondition(defaults.bool(forKey: FramePreferenceKeys.showSaveNotification))
        precondition(defaults.string(forKey: FramePreferenceKeys.penColorHex) == "FF0000")
        precondition(defaults.integer(forKey: FramePreferenceKeys.schemaVersion) == SettingsSchema.currentVersion)

        // Persisted preferences survive a second launch and are not reset by migration.
        defaults.set(false, forKey: FramePreferenceKeys.automaticallyCopyScreenshot)
        defaults.set(false, forKey: FramePreferenceKeys.openEditorAfterCapture)
        defaults.set("dark", forKey: FramePreferenceKeys.appearance)
        defaults.set(12.0, forKey: FramePreferenceKeys.penWidth)
        defaults.set(2, forKey: FramePreferenceKeys.schemaVersion)
        SettingsSchema.prepare(defaults: defaults)
        let second = FrameSettings(defaults: defaults)
        precondition(!second.automaticallyCopiesScreenshot)
        precondition(!second.opensEditorAfterCapture)
        precondition(second.appearance == .dark)
        precondition(second.penWidth == 12.0)
        precondition(defaults.integer(forKey: FramePreferenceKeys.schemaVersion) == 2)

        // Shortcut bindings round-trip and reject malformed entries on read.
        let stored = [
            "screen": ShortcutBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(cmdKey | optionKey)),
            "area": screen
        ]
        FrameSettings(defaults: defaults).saveShortcutBindings(stored)
        let loaded = FrameSettings(defaults: defaults).loadShortcutBindings()
        precondition(loaded["screen"]?.label == "⌥⌘A")
        precondition(loaded["area"] == screen)

        // Version 1 migration repairs invalid values and malformed shortcut data.
        defaults.set("neon", forKey: FramePreferenceKeys.appearance)
        defaults.set(999.0, forKey: FramePreferenceKeys.penWidth)
        defaults.set(1.0, forKey: FramePreferenceKeys.eraserWidth)
        defaults.set("not-a-color", forKey: FramePreferenceKeys.penColorHex)
        defaults.set(Data([1, 2, 3]), forKey: FramePreferenceKeys.shortcutBindings)
        defaults.set(0, forKey: FramePreferenceKeys.schemaVersion)
        SettingsSchema.prepare(defaults: defaults)
        let migrated = FrameSettings(defaults: defaults)
        precondition(migrated.appearance == .system)
        precondition(migrated.penWidth == 4.0)
        precondition(migrated.eraserWidth == 20.0)
        precondition(defaults.string(forKey: FramePreferenceKeys.penColorHex) == "FF0000")
        precondition(migrated.loadShortcutBindings().isEmpty)
        precondition(defaults.integer(forKey: FramePreferenceKeys.schemaVersion) == 1)

        // Valid custom bindings survive migration.
        FrameSettings(defaults: defaults).saveShortcutBindings(stored)
        defaults.set(0, forKey: FramePreferenceKeys.schemaVersion)
        SettingsSchema.prepare(defaults: defaults)
        precondition(FrameSettings(defaults: defaults).loadShortcutBindings()["screen"]?.label == "⌥⌘A")

        print("Settings checks passed")
    }
}
