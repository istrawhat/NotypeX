import AppKit
import AVFoundation
import ApplicationServices
import os

enum Log {
    static let app = Logger(subsystem: "app.echo.Echo", category: "app")
}

enum Permissions {
    static var microphoneGranted: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    static var microphoneUndetermined: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined
    }

    static func requestMicrophone() {
        if microphoneUndetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        } else if !microphoneGranted {
            open("Privacy_Microphone")
        }
    }

    static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt (once per app signature) and adds Echo to the Accessibility list.
    static func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) { open("Privacy_Accessibility") }
    }

    /// Clears a stale Accessibility entry (left by an older build of Echo, so the switch looks
    /// on but doesn't apply) and asks again, which re-adds the current build to the list.
    static func resetAccessibility() {
        let reset = Process()
        reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        reset.arguments = ["reset", "Accessibility", Bundle.main.bundleIdentifier ?? "app.echo.Echo"]
        try? reset.run()
        reset.waitUntilExit()
        requestAccessibility()
    }

    /// What the 🌐 key does on its own: 0 nothing, 1 change input source, 2 emoji, 3 dictation.
    static var globeKeyAction: Int {
        (CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int) ?? 0
    }

    static func openKeyboardSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    }

    private static func open(_ anchor: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")!)
    }
}
