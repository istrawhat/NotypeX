import AppKit
import ApplicationServices

/// Asks the Accessibility API whether the focused element in the frontmost app takes text,
/// so Echo can show the transcript instead of pasting into nowhere.
enum FocusInspector {
    /// true = a text field has focus, false = definitely not, nil = couldn't tell.
    static func focusedElementAcceptsText() -> Bool? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        // Electron/Chromium apps (Slack, VS Code, Discord) only expose their UI when asked.
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)

        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return nil }
        let element = focused as! AXUIElement

        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        if let role = role as? String,
           ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role) {
            return true
        }

        // Rich editors (web contenteditable, Notion, Google Docs) report other roles but
        // expose a settable value or a text selection.
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success,
           settable.boolValue {
            return true
        }
        var range: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success {
            return true
        }
        return false
    }
}
