import SwiftUI

@main
struct EchoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var state = AppState.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(state)
        } label: {
            switch state.phase {
            case .idle: Image(nsImage: Brand.menuBarGlyph(lit: false))
            case .listening: Image(nsImage: Brand.menuBarGlyph(lit: true))
            case .transcribing: Image(nsImage: Brand.menuBarGlyph(lit: true, dimmed: true))
            case .notice: Image(nsImage: Brand.menuBarGlyph(lit: true))
            case .error: Image(systemName: "exclamationmark.triangle")
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(state)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            if PreviewRenderer.runIfRequested() { NSApp.terminate(nil); return }
            let state = AppState.shared
            state.start()
            HomeWindowController.shared.show()
            if !(state.micGranted && state.accessibilityGranted) || !UserDefaults.standard.bool(forKey: "onboarded") {
                UserDefaults.standard.set(true, forKey: "onboarded")
                OnboardingController.shared.show()
            }
        }
    }

    /// Clicking the Dock icon (or opening Echo from Finder/Spotlight) brings back the main window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { Task { @MainActor in HomeWindowController.shared.show() } }
        return true
    }

    /// Closing the window keeps Echo in the menu bar so the hotkey keeps working.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
