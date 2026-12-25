import AppKit
import ApplicationServices

/// The field that had focus when dictation started: its selection (for Edit Mode), the text
/// around the cursor (for spelling), and a way back to it. Ideas from Notype; text only, never
/// screenshots, and never from password fields or terminals.
@MainActor
struct FocusTarget {
    let pid: pid_t
    let element: AXUIElement
    /// Text selected in an editable field, if any.
    let selection: String?
    /// Up to a few hundred characters around the cursor.
    let nearby: String?

    /// Terminals: a selection there is output, not editable text, and may hold secrets.
    private static let terminals: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable",
        "net.kovidgoyal.kitty", "org.alacritty", "io.alacritty", "com.github.wez.wezterm", "co.zeit.hyper",
    ]
    private static let nearbyLimit = 300

    static func capture(selection wantsSelection: Bool, nearby wantsNearby: Bool) -> FocusTarget? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != Bundle.main.bundleIdentifier,
              let element = focusedElement(pid: app.processIdentifier) else { return nil }
        let secret = string(element, kAXSubroleAttribute) == kAXSecureTextFieldSubrole as String
        let isTerminal = terminals.contains(app.bundleIdentifier ?? "")
        let readable = !secret && !isTerminal

        var selection: String?
        if wantsSelection, readable, isEditable(element),
           let text = string(element, kAXSelectedTextAttribute),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            selection = text
        }
        return FocusTarget(pid: app.processIdentifier, element: element, selection: selection,
                           nearby: wantsNearby && readable ? nearbyText(element) : nil)
    }

    /// This exact field has focus right now.
    var isFocused: Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let now = Self.focusedElement(pid: pid) else { return false }
        return CFEqual(now, element)
    }

    /// The text being edited is still selected, so pasting replaces exactly that.
    var selectionUnchanged: Bool {
        selection != nil && Self.string(element, kAXSelectedTextAttribute) == selection
    }

    /// Brings the field back to the front. False if it's gone or didn't take focus.
    func refocus() async -> Bool {
        if isFocused { return true }
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return false }
        if let window = Self.copy(element, kAXWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID() {
            AXUIElementPerformAction(window as! AXUIElement, kAXRaiseAction as CFString)
        }
        app.activate()
        // macOS may ignore activate() from a background app; Accessibility can still do it.
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        for _ in 0..<12 {
            AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            if isFocused { return true }
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
        return false
    }

    // MARK: Accessibility helpers

    private static func focusedElement(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2) // a hung app must not delay recording
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        guard let focused = copy(app, kAXFocusedUIElementAttribute),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.2)
        return element
    }

    private static func isEditable(_ element: AXUIElement) -> Bool {
        [kAXSelectedTextAttribute, kAXValueAttribute].contains { attribute in
            var settable: DarwinBoolean = false
            return AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .success && settable.boolValue
        }
    }

    private static func nearbyText(_ element: AXUIElement) -> String? {
        guard let value = string(element, kAXValueAttribute) else { return nil }
        let full = value as NSString
        var cursor = full.length
        if let range = copy(element, kAXSelectedTextRangeAttribute), CFGetTypeID(range) == AXValueGetTypeID() {
            var selected = CFRange()
            if AXValueGetValue(range as! AXValue, .cfRange, &selected) { cursor = min(max(0, selected.location), full.length) }
        }
        let start = max(0, cursor - nearbyLimit), end = min(full.length, cursor + nearbyLimit / 3)
        guard end > start else { return nil }
        let text = full.substring(with: full.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: end - start)))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        copy(element, attribute) as? String
    }
}
