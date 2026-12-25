import AppKit
import ApplicationServices

/// Decides whether to paste into the app in front. Many apps (browsers, Electron, Word) report
/// their focus late, oddly or not at all, so "can't tell" means paste. Only a focus that clearly
/// isn't text, like a Finder icon or a button, stops the paste.
@MainActor
enum FocusInspector {
    enum Verdict: String { case textField, unsure, notText }

    private static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
    private static let controlRoles: Set<String> = [
        "AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXMenuItem", "AXMenuBarItem",
        "AXSlider", "AXDisclosureTriangle", "AXDockItem", "AXImage",
    ]

    static func inspect(_ target: NSRunningApplication? = nil) async -> Verdict {
        guard let app = target ?? NSWorkspace.shared.frontmostApplication else { return .unsure }
        var element = focused(in: app.processIdentifier)
        for _ in 0..<2 where element == nil { // Chromium builds its accessibility tree on demand
            try? await Task.sleep(nanoseconds: 60_000_000)
            element = focused(in: app.processIdentifier)
        }
        let role = element.flatMap { copy($0, kAXRoleAttribute) as? String }
        let verdict = judge(element, role: role, bundleID: app.bundleIdentifier)
        Log.app.notice("Focus in \(app.bundleIdentifier ?? "?", privacy: .public): \(role ?? "none", privacy: .public) → \(verdict.rawValue, privacy: .public)")
        return verdict
    }

    /// Asks an app to switch on its accessibility tree, so it's ready before the first dictation.
    static func wake(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard pid != getpid() else { return }
        DispatchQueue.global(qos: .utility).async {
            let element = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(element, 0.3)
            AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            var value: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &value)
        }
    }

    private static func judge(_ element: AXUIElement?, role: String?, bundleID: String?) -> Verdict {
        if let role, textRoles.contains(role) { return .textField }
        if let element {
            // Rich editors (Notion, Google Docs, chat boxes) use other roles but expose a caret.
            var settable: DarwinBoolean = false
            if AXUIElementIsAttributeSettable(element, kAXSelectedTextRangeAttribute as CFString, &settable) == .success,
               settable.boolValue { return .textField }
        }
        if bundleID == "com.apple.finder" { return .notText }
        if let role, controlRoles.contains(role) { return .notText }
        return .unsure
    }

    private static func focused(in pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        for source in [app, system] {
            if let value = copy(source, kAXFocusedUIElementAttribute), CFGetTypeID(value) == AXUIElementGetTypeID() {
                let element = value as! AXUIElement
                AXUIElementSetMessagingTimeout(element, 0.25)
                return element
            }
        }
        return nil
    }

    private static func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}
