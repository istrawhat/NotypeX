import AppKit
import os

/// A push-to-talk shortcut, any of:
/// - one modifier key on its own (Fn, Right ⌥, …)
/// - several modifiers held together (⌃⌥, fn ⌘, …), stored with `chordKeyCode`
/// - a key with optional modifiers (⌃⌥Space, fn Space, F5, …)
struct Hotkey: Codable, Equatable {
    var keyCode: Int64
    /// `CGEventFlags` raw value, limited to `Hotkey.modifierMask`.
    var modifiers: UInt64
    var modifierOnly: Bool

    static let modifierMask: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn]

    static let fn = Hotkey(keyCode: 63, modifiers: CGEventFlags.maskSecondaryFn.rawValue, modifierOnly: true)
    static let rightOption = Hotkey(keyCode: 61, modifiers: CGEventFlags.maskAlternate.rawValue, modifierOnly: true)
    static let rightCommand = Hotkey(keyCode: 54, modifiers: CGEventFlags.maskCommand.rawValue, modifierOnly: true)

    /// keyCode of a modifiers-only chord (no single physical key).
    static let chordKeyCode: Int64 = -1

    var flags: CGEventFlags { CGEventFlags(rawValue: modifiers) }
    var isChord: Bool { modifierOnly && keyCode == Self.chordKeyCode }

    var label: String {
        if isChord { return Self.symbols(flags) }
        if modifierOnly { return Self.modifierNames[keyCode] ?? "Key \(keyCode)" }
        return Self.symbols(flags) + (Self.keyNames[keyCode] ?? "Key \(keyCode)")
    }

    static func symbols(_ flags: CGEventFlags) -> String {
        var text = flags.contains(.maskSecondaryFn) ? "fn " : ""
        if flags.contains(.maskControl) { text += "⌃" }
        if flags.contains(.maskAlternate) { text += "⌥" }
        if flags.contains(.maskShift) { text += "⇧" }
        if flags.contains(.maskCommand) { text += "⌘" }
        return text
    }

    static func modifierCount(_ flags: CGEventFlags) -> Int {
        [CGEventFlags.maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn]
            .filter { flags.contains($0) }.count
    }

    /// macOS sets the fn flag by itself on F-keys, arrows and navigation keys.
    static func impliesFn(_ keyCode: Int64) -> Bool {
        isStandalone(keyCode) || [123, 124, 125, 126, 115, 116, 117, 119, 121].contains(keyCode)
    }

    static func flag(forModifierKey keyCode: Int64) -> CGEventFlags? {
        switch keyCode {
        case 54, 55: .maskCommand
        case 58, 61: .maskAlternate
        case 59, 62: .maskControl
        case 56, 60: .maskShift
        case 63: .maskSecondaryFn
        default: nil
        }
    }

    /// Keys that are safe to use without modifiers (they don't type text).
    static func isStandalone(_ keyCode: Int64) -> Bool {
        [96, 97, 98, 99, 100, 101, 103, 105, 106, 107, 109, 111, 113, 118, 120, 122, 64, 79, 80, 90].contains(keyCode)
    }

    private static let modifierNames: [Int64: String] = [
        63: "Fn 🌐", 61: "Right ⌥", 58: "Left ⌥", 54: "Right ⌘", 55: "Left ⌘",
        62: "Right ⌃", 59: "Left ⌃", 60: "Right ⇧", 56: "Left ⇧",
    ]

    private static let keyNames: [Int64: String] = {
        var names: [Int64: String] = [
            49: "Space", 36: "Return", 48: "Tab", 51: "Delete", 53: "Esc", 117: "⌦",
            123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
            106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
            24: "=", 27: "-", 30: "]", 33: "[", 39: "'", 41: ";", 42: "\\", 43: ",", 44: "/", 47: ".", 50: "`",
        ]
        let letters: [(Int64, String)] = [
            (0, "A"), (11, "B"), (8, "C"), (2, "D"), (14, "E"), (3, "F"), (5, "G"), (4, "H"), (34, "I"),
            (38, "J"), (40, "K"), (37, "L"), (46, "M"), (45, "N"), (31, "O"), (35, "P"), (12, "Q"),
            (15, "R"), (1, "S"), (17, "T"), (32, "U"), (9, "V"), (13, "W"), (7, "X"), (16, "Y"), (6, "Z"),
            (29, "0"), (18, "1"), (19, "2"), (20, "3"), (21, "4"), (23, "5"), (22, "6"), (26, "7"), (28, "8"), (25, "9"),
        ]
        for (code, name) in letters { names[code] = name }
        return names
    }()
}

/// Watches the push-to-talk shortcut system-wide with a CGEventTap: press and hold starts
/// dictation, release ends it. Combo shortcuts are swallowed so they don't type into the app.
///
/// Creating the tap fails until Echo has Accessibility permission, so we retry every second —
/// the hotkey starts working the moment the user flips the switch, without relaunching.
@MainActor
final class HotkeyMonitor {
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?
    var onActiveChange: ((Bool) -> Void)?
    /// Another key was pressed while holding a modifier hotkey: it was a shortcut (⌥←, ⌘C),
    /// not dictation.
    var onInterrupt: (() -> Void)?
    /// Esc while a dictation is recording (only reported when `escapeCancels` is on).
    var onEscape: (() -> Void)?
    var escapeCancels = false
    /// Space pressed while holding a modifier hotkey. Returns true if it locked the recording.
    var onLock: (() -> Bool)?
    /// ⌥⇧V: paste the last dictation again.
    var onPasteLast: (() -> Void)?
    var pasteLastEnabled = true

    private(set) var isActive = false {
        didSet { if isActive != oldValue { onActiveChange?(isActive) } }
    }

    private var hotkey: Hotkey = .fn
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var retryTimer: Timer?
    private var isDown = false
    /// Set after an interrupt; ignore the hotkey until its modifiers are released.
    private var interrupted = false
    /// Space just locked the recording: swallow its repeats until it's released.
    private var spaceHeld = false

    // Shortcut recording: the next key press becomes the new hotkey instead of dictating.
    private var onRecorded: ((Hotkey?) -> Void)?
    private var recordedFlags: CGEventFlags = []
    private var lastModifierKey: Int64?

    /// Changing the shortcut just swaps what the existing tap listens for.
    func setHotkey(_ hotkey: Hotkey) {
        self.hotkey = hotkey
        isDown = false
        interrupted = false
        Log.app.notice("Hotkey set to \(hotkey.label, privacy: .public)")
    }

    func start(hotkey: Hotkey) {
        stop()
        self.hotkey = hotkey
        if !installTap() {
            Log.app.notice("Hotkey tap unavailable (AX trusted: \(AXIsProcessTrusted())); retrying")
            retryTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.installTap() else { return }
                    self.retryTimer?.invalidate()
                    self.retryTimer = nil
                }
            }
        }
    }

    func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        isDown = false
        isActive = false
    }

    /// Captures the next shortcut the user presses. Esc cancels (callback gets nil).
    func record(_ completion: @escaping (Hotkey?) -> Void) {
        onRecorded = completion
        recordedFlags = []
        lastModifierKey = nil
    }

    func cancelRecording() {
        finishRecording(nil)
    }

    private func installTap() -> Bool {
        let types: [CGEventType] = [.flagsChanged, .keyDown, .keyUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap, // needs Accessibility only, and lets us swallow the shortcut
            eventsOfInterest: mask,
            callback: hotkeyTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        isActive = true
        Log.app.notice("Hotkey tap installed for \(self.hotkey.label, privacy: .public)")
        return true
    }

    /// Returns true to swallow the event.
    fileprivate func handle(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        if onRecorded != nil { return record(type: type, keyCode: keyCode, event: event) }

        if type == .keyDown, keyCode == 53, escapeCancels,
           event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
            if isDown, hotkey.modifierOnly { interrupted = true } // ignore the still-held key
            isDown = false
            onEscape?()
            return true
        }
        if type == .keyDown, pasteLastEnabled, keyCode == 9,
           event.flags.intersection(Hotkey.modifierMask).subtracting(.maskSecondaryFn) == [.maskAlternate, .maskShift] {
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                if isDown, hotkey.modifierOnly {
                    // ⌥ was also the dictation key: this press was the paste shortcut, not dictation.
                    isDown = false
                    interrupted = true
                    onInterrupt?()
                }
                onPasteLast?()
            }
            return true
        }

        if spaceHeld, keyCode == 49, type != .flagsChanged {
            if type == .keyUp { spaceHeld = false }
            return true
        }
        if hotkey.modifierOnly {
            if type == .keyDown, isDown, keyCode == 49, onLock?() == true {
                spaceHeld = true
                isDown = false
                interrupted = true // ignore the still-held modifiers until they're released
                return true
            }
            if type == .keyDown, isDown {
                isDown = false
                interrupted = true
                onInterrupt?()
                return false
            }
            guard type == .flagsChanged else { return false }
            let held = hotkey.isChord
                ? event.flags.intersection(Hotkey.modifierMask).isSuperset(of: hotkey.flags)
                : event.flags.contains(hotkey.flags)
            if interrupted {
                if !held { interrupted = false }
                return false
            }
            if hotkey.isChord || keyCode == hotkey.keyCode { setDown(held) }
            return false
        }

        guard keyCode == hotkey.keyCode else { return false }
        switch type {
        case .keyDown:
            if isDown { return true } // key auto-repeat while holding
            guard pressedModifiers(event, keyCode) == comparableFlags(hotkey) else { return false }
            setDown(true)
            return true
        case .keyUp:
            guard isDown else { return false }
            setDown(false)
            return true
        default:
            return false
        }
    }

    /// Modifiers held for a key press; fn only counts where macOS doesn't add it by itself.
    private func pressedModifiers(_ event: CGEvent, _ keyCode: Int64) -> CGEventFlags {
        var flags = event.flags.intersection(Hotkey.modifierMask)
        if Hotkey.impliesFn(keyCode) { flags.remove(.maskSecondaryFn) }
        return flags
    }

    private func comparableFlags(_ hotkey: Hotkey) -> CGEventFlags {
        Hotkey.impliesFn(hotkey.keyCode) ? hotkey.flags.subtracting(.maskSecondaryFn) : hotkey.flags
    }

    private func setDown(_ down: Bool) {
        guard down != isDown else { return }
        isDown = down
        down ? onPress?() : onRelease?()
    }

    private func record(type: CGEventType, keyCode: Int64, event: CGEvent) -> Bool {
        switch type {
        case .keyDown:
            let modifiers = pressedModifiers(event, keyCode)
            if keyCode == 53, modifiers.isEmpty {
                finishRecording(nil)
            } else if !modifiers.isEmpty || Hotkey.isStandalone(keyCode) {
                finishRecording(Hotkey(keyCode: keyCode, modifiers: modifiers.rawValue, modifierOnly: false))
            }
            // Plain letters without modifiers would hijack typing: ignore and keep listening.
            return true
        case .flagsChanged:
            guard let flag = Hotkey.flag(forModifierKey: keyCode) else { return false }
            let held = event.flags.intersection(Hotkey.modifierMask)
            if !held.isEmpty {
                recordedFlags.formUnion(held)
                if held.contains(flag) { lastModifierKey = keyCode }
            } else if !recordedFlags.isEmpty {
                // Modifiers pressed and released with no other key: hold-to-talk on them alone.
                if Hotkey.modifierCount(recordedFlags) == 1, let key = lastModifierKey,
                   let single = Hotkey.flag(forModifierKey: key) {
                    finishRecording(Hotkey(keyCode: key, modifiers: single.rawValue, modifierOnly: true))
                } else {
                    finishRecording(Hotkey(keyCode: Hotkey.chordKeyCode, modifiers: recordedFlags.rawValue, modifierOnly: true))
                }
            }
            return false
        case .keyUp:
            return true
        default:
            return false
        }
    }

    private func finishRecording(_ hotkey: Hotkey?) {
        let completion = onRecorded
        onRecorded = nil
        recordedFlags = []
        lastModifierKey = nil
        completion?(hotkey)
    }
}

private func hotkeyTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    let swallow = MainActor.assumeIsolated { monitor.handle(type: type, event: event) }
    return swallow ? nil : Unmanaged.passUnretained(event)
}
