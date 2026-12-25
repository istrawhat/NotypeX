import AppKit
import SwiftUI

/// Debug aid: with ECHO_RENDER_PREVIEWS=/some/folder set, Echo draws each main-window page
/// off-screen to PNGs there and quits. Used to check the UI where screen capture isn't allowed.
@MainActor
enum PreviewRenderer {
    static func runIfRequested() -> Bool {
        guard let folder = ProcessInfo.processInfo.environment["ECHO_RENDER_PREVIEWS"] else { return false }
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dark = ProcessInfo.processInfo.environment["ECHO_RENDER_DARK"] != nil
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)

        AppState.shared.markReadyForPreview()
        for page in MainPage.allCases {
            MainNav.shared.page = page
            let size = NSSize(width: 1040, height: page == .home ? 700 : 1150)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSApp.appearance
            let host = NSHostingView(rootView: MainView().environmentObject(AppState.shared))
            host.frame = NSRect(origin: .zero, size: size)
            window.contentView = host
            window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
            window.orderBack(nil)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            host.cacheDisplay(in: host.bounds, to: rep)
            let file = dir.appendingPathComponent("\(page.rawValue)\(dark ? "-dark" : "").png")
            try? rep.representation(using: .png, properties: [:])?.write(to: file)
            window.orderOut(nil)
        }
        return true
    }
}
