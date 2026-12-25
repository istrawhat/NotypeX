import AppKit
import SwiftUI

enum MainPage: String, CaseIterable, Identifiable {
    case home, history, models, personalize, settings
    var id: String { rawValue }
    var label: String { self == .personalize ? "Dictionary" : rawValue.capitalized }
    var icon: String {
        switch self {
        case .home: "house"
        case .history: "clock"
        case .models: "cube"
        case .personalize: "character.book.closed"
        case .settings: "gearshape"
        }
    }
}

/// Which page the main window shows, plus the History search text.
final class MainNav: ObservableObject {
    static let shared = MainNav()
    @Published var page: MainPage = .home
    @Published var query = ""
    /// History entry showing its details.
    @Published var expanded: UUID?
    /// Settings → API keys → Advanced is open.
    @Published var showAdvanced = false
}

/// Echo's main window: opens at launch and from the Dock icon. Closing it keeps Echo running
/// in the menu bar, so the hotkey keeps working.
@MainActor
final class HomeWindowController {
    static let shared = HomeWindowController()
    private var window: NSWindow?

    func show(page: MainPage? = nil) {
        if let page { MainNav.shared.page = page }
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 980, height: 660),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "NotypeX"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.backgroundColor = Brand.canvasNS
            window.minSize = NSSize(width: 880, height: 580)
            window.contentView = NSHostingView(rootView: MainView().environmentObject(AppState.shared))
            window.center()
            window.setFrameAutosaveName("EchoMain")
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct MainView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var nav = MainNav.shared

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(nav: nav)
                .frame(width: 220)
            Rectangle().fill(Brand.line).frame(width: 1)
            Group {
                switch nav.page {
                case .home:
                    ScrollView { HomePage(nav: nav).padding(40) }
                case .history:
                    HistoryPage(nav: nav).padding(.horizontal, 40).padding(.top, 40)
                case .models:
                    ScrollView { ModelsPage().padding(40) }
                case .personalize:
                    ScrollView { PersonalizePage().padding(40) }
                case .settings:
                    ScrollView { SettingsPage().padding(40) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Brand.canvas)
        }
        .ignoresSafeArea()
    }
}

// MARK: Sidebar

struct Sidebar: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var nav: MainNav

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 30, height: 30)
                Text("NotypeX").font(Brand.display(19)).tracking(-0.2).foregroundStyle(Brand.ink)
            }
            .padding(.horizontal, 8)
            .padding(.top, 48) // clear the window's traffic lights
            .padding(.bottom, 22)

            ForEach(MainPage.allCases) { page in
                NavItem(page: page, selected: nav.page == page) { nav.page = page }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 10) {
                StatusChip()
                HStack(spacing: 6) {
                    Text("Hold").foregroundStyle(Brand.muted)
                    Keycap(text: state.hotkey.label)
                    Text("to talk").foregroundStyle(Brand.muted)
                }
                .font(.system(size: 11.5))
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Brand.muted.opacity(0.7))
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 18)
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Brand.sidebar)
    }
}

private struct NavItem: View {
    let page: MainPage
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: page.icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? Brand.gold : Brand.muted)
                    .frame(width: 18)
                Text(page.label).font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                Spacer()
            }
            .foregroundStyle(selected ? Brand.ink : Brand.muted)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Brand.raised)
                        .shadow(color: .black.opacity(0.07), radius: 3, y: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: Home

struct HomePage: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var nav: MainNav

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            PageTitle(title: greeting)

            if !state.isReady {
                Button { OnboardingController.shared.show() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Brand.coral)
                        Text("Finish setup to start dictating").font(.system(size: 13, weight: .medium))
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.muted)
                    }
                    .foregroundStyle(Brand.ink)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.coral.opacity(0.1)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Brand.coral.opacity(0.3)))
                }
                .buttonStyle(PressableStyle())
            }

            HeroCard()

            StatsStrip(stats: state.stats)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionLabel("Recent")
                    Spacer()
                    if !state.entries.isEmpty {
                        Button("See all") { nav.page = .history }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Brand.muted)
                    }
                }
                if state.entries.isEmpty {
                    VStack(spacing: 6) {
                        Text("Nothing yet").font(Brand.display(20)).foregroundStyle(Brand.ink)
                        Text("Hold \(state.hotkey.label) in any app and speak.").font(.system(size: 12)).foregroundStyle(Brand.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .cardSurface()
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(state.entries.prefix(6).enumerated()), id: \.element.id) { index, entry in
                            if index > 0 { RowDivider() }
                            EntryRow(entry: entry, compact: true)
                        }
                    }
                    .padding(.horizontal, 16)
                    .cardSurface()
                }
            }
        }
        .frame(maxWidth: 760, alignment: .leading)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let part = hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
        let first = NSFullUserName().split(separator: " ").first.map { $0.capitalized } ?? ""
        return first.isEmpty ? part : "\(part), \(first)"
    }
}

/// The one bold element: how to talk, what will write it, and a button to start.
private struct HeroCard: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        let listening = state.phase == .listening
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    if listening {
                        Text("Listening…")
                    } else {
                        Text(state.shortcutMode == .hold ? "Hold" : "Press")
                        Text(state.hotkey.label)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Brand.goldOnDark)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.08)))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.14)))
                        Text("and speak")
                    }
                }
                .font(Brand.display(24))
                .foregroundStyle(.white)
                Text(listening && !state.liveText.isEmpty ? state.liveText : summary)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.66))
                    .lineLimit(1)
                    .truncationMode(listening ? .head : .tail)
            }
            Spacer(minLength: 12)
            Waveform(levels: listening ? state.levels : Self.resting, color: Brand.goldOnDark.opacity(listening ? 1 : 0.55))
                .accessibilityHidden(true)
            Button { state.toggleDictation() } label: {
                Image(systemName: listening ? "stop.fill" : "mic.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(listening ? .white : Color(hex: 0x1A1509))
                    .frame(width: 54, height: 54)
                    .background(Circle().fill(listening ? Color(hex: 0xE5483C) : Brand.goldOnDark))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(listening ? "Stop dictating" : "Start dictating")
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 28)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Brand.hero)
            .shadow(color: .black.opacity(0.18), radius: 14, y: 6))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }

    private var summary: String {
        guard state.engineIsSetUp else {
            return "\(state.effectiveEngine.shortName) isn't set up yet, so On-device is used. See Models."
        }
        var parts = [state.language.shortLabel, state.effectiveEngine.shortName]
        if state.polishEnabled { parts.append("cleaned by \(state.effectiveEngine == .gemini ? "Gemini" : state.cleanupEngine.label)") }
        return parts.joined(separator: "  ·  ")
    }

    private static let resting: [Float] = [0.12, 0.2, 0.34, 0.52, 0.78, 0.6, 0.9, 0.66, 0.42, 0.56, 0.3, 0.2, 0.14, 0.1]
}

/// Words, speed, time saved and count in one quiet row.
private struct StatsStrip: View {
    let stats: DictationStats

    var body: some View {
        HStack(spacing: 0) {
            item(stats.words.formatted(), "words")
            divider
            item("\(stats.wordsPerMinute)", "words per minute")
            divider
            item("\(stats.minutesSaved) min", "saved vs typing")
            divider
            item("\(stats.dictations)", "dictations")
        }
        .padding(.vertical, 16)
        .cardSurface()
    }

    private var divider: some View { Rectangle().fill(Brand.line).frame(width: 1, height: 36) }

    private func item(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(Brand.display(26)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 11.5)).foregroundStyle(Brand.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }
}

private struct CardHeader: View {
    let title: String
    var body: some View { SectionLabel(title) }
}

// MARK: History

struct HistoryPage: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var nav: MainNav

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .bottom) {
                PageTitle(title: "History", subtitle: "\(state.entries.count) dictations, newest first")
                Spacer()
                if !state.entries.isEmpty {
                    Button("Clear All") { state.clearHistory() }
                        .buttonStyle(OutlineButtonStyle())
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Brand.muted)
                TextField("Search your dictations", text: $nav.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .foregroundStyle(Brand.ink)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Brand.surface))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Brand.line))

            if filtered.isEmpty {
                VStack(spacing: 6) {
                    Text(state.entries.isEmpty ? "Nothing yet" : "No matches")
                        .font(Brand.display(22)).foregroundStyle(Brand.ink)
                    Text(state.entries.isEmpty ? "Hold \(state.hotkey.label) and speak to make your first dictation." : "Try a different word.")
                        .font(.system(size: 12.5)).foregroundStyle(Brand.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(groups, id: \.title) { group in
                            CardHeader(title: group.title)
                                .padding(.top, 10)
                            ForEach(group.entries) { entry in
                                EntryRow(entry: entry, compact: false)
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private var filtered: [DictationEntry] {
        let query = nav.query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return state.entries }
        return state.entries.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    /// Today / Yesterday / Earlier.
    private var groups: [(title: String, entries: [DictationEntry])] {
        let calendar = Calendar.current
        let today = filtered.filter { calendar.isDateInToday($0.date) }
        let yesterday = filtered.filter { calendar.isDateInYesterday($0.date) }
        let earlier = filtered.filter { !calendar.isDateInToday($0.date) && !calendar.isDateInYesterday($0.date) }
        return [("Today", today), ("Yesterday", yesterday), ("Earlier", earlier)].filter { !$0.1.isEmpty }
    }
}

/// One dictation: time, text, copy and delete; in History it opens to show what was heard.
private struct EntryRow: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var nav = MainNav.shared
    let entry: DictationEntry
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row
            if !compact && nav.expanded == entry.id { details }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, compact ? 0 : 16)
        .background {
            if !compact { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.surface) }
        }
        .overlay {
            if !compact { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Brand.line) }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Brand.line).frame(height: 1)
            if let raw = entry.raw {
                Text("WHAT ECHO HEARD").font(.system(size: 10, weight: .semibold)).tracking(0.8).foregroundStyle(Brand.muted)
                HStack(alignment: .top) {
                    Text(raw).font(.system(size: 13)).foregroundStyle(Brand.ink.opacity(0.8)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Copy raw") { state.copyToClipboard(raw) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(state.justCopied == raw ? Brand.ready : Brand.muted)
                }
            } else {
                Text("Pasted exactly as heard.").font(.system(size: 12)).foregroundStyle(Brand.muted)
            }
            Text(meta).font(.system(size: 11.5)).foregroundStyle(Brand.muted)
        }
        .padding(.leading, 72)
    }

    private var meta: String {
        var parts = [String]()
        if let app = entry.app { parts.append("Into \(app)") }
        if let engine = entry.engine { parts.append(engine) }
        if entry.seconds > 0 { parts.append(String(format: "%.1f s spoken", entry.seconds)) }
        parts.append("\(entry.words) words")
        return parts.joined(separator: " · ")
    }

    private var row: some View {
        let copied = state.justCopied == entry.text
        return HStack(alignment: .top, spacing: 14) {
            Text(entry.date, format: .dateTime.hour().minute())
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(Brand.muted)
                .frame(width: 58, alignment: .leading)
                .padding(.top, 1)
            Text(entry.text)
                .font(.system(size: compact ? 13 : 14))
                .foregroundStyle(Brand.ink)
                .lineLimit(compact ? 2 : nil)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button { state.copyToClipboard(entry.text) } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(copied ? Brand.ready : Brand.muted)
                }
                .help("Copy")
                if !compact {
                    Button {
                        nav.expanded = nav.expanded == entry.id ? nil : entry.id
                    } label: {
                        Image(systemName: nav.expanded == entry.id ? "chevron.up" : "info.circle")
                            .foregroundStyle(Brand.muted)
                    }
                    .help("Details")
                    Button { state.deleteEntry(entry) } label: {
                        Image(systemName: "trash").foregroundStyle(Brand.muted)
                    }
                    .help("Delete")
                }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
        }
    }
}
