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
            let state = AppState.shared
            state.start()
            if !(state.micGranted && state.accessibilityGranted) || !UserDefaults.standard.bool(forKey: "onboarded") {
                UserDefaults.standard.set(true, forKey: "onboarded")
                OnboardingController.shared.show()
            }
        }
    }

    /// Opening Echo again (Finder, Spotlight, Dock) brings up the setup window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { @MainActor in OnboardingController.shared.show() }
        return true
    }
}
