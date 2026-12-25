import AppKit

/// Types text into whatever app has focus by pasting it, then restores the user's clipboard.
/// Synthesizing ⌘V requires Accessibility permission.
@MainActor
enum TextInserter {
    static func insert(_ text: String) async {
        // With a shortcut like ⌃⌥ one key can still be down here; the app would see ⌃⌘V, not ⌘V.
        for _ in 0..<30 {
            let held = CGEventSource.flagsState(.hidSystemState)
            if held.intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand, .maskSecondaryFn]).isEmpty { break }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }

        let pasteboard = NSPasteboard.general
        let saved = snapshot(pasteboard)
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let ours = pasteboard.changeCount

        let source = CGEventSource(stateID: .privateState)
        let vKey: CGKeyCode = 9
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }

        // Give slow apps time to read the pasteboard. If something else was copied meanwhile, keep that.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard pasteboard.changeCount == ours else { return }
            pasteboard.clearContents()
            if !saved.isEmpty { pasteboard.writeObjects(saved) }
        }
    }

    /// Dictation into one of NotypeX's own fields. False if no field is active, or it holds a key.
    static func insertIntoOwnWindow(_ text: String) -> Bool {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isEditable,
              !(editor.delegate is NSSecureTextField) else { return false }
        editor.insertText(text, replacementRange: editor.selectedRange())
        return true
    }

    private static func snapshot(_ pasteboard: NSPasteboard) -> [NSPasteboardItem] {
        (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }
}
