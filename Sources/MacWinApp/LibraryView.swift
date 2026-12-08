import AppKit
import MacWinKit
import SwiftUI

/// Artwork comes from Windows Steam's own cache in the wrapper, so nothing is downloaded.
private let imageCache = NSCache<NSURL, NSImage>()

func localImage(_ url: URL?) -> NSImage? {
    guard let url else { return nil }
    if let cached = imageCache.object(forKey: url as NSURL) { return cached }
    guard let image = NSImage(contentsOf: url) else { return nil }
    imageCache.setObject(image, forKey: url as NSURL)
    return image
}

struct LibraryView: View {
    let model: AppModel
    let goToSetup: () -> Void
    @State private var query = ""
    @State private var showOthers = false  // supported games you haven't installed, collapsed by default

    private func matches(_ item: LibraryItem) -> Bool {
        query.isEmpty || item.profile.name.localizedCaseInsensitiveContains(query.trimmingCharacters(in: .whitespaces))
    }
    private var installed: [LibraryItem] { model.library.filter { $0.installed && matches($0) } }
    private var others: [LibraryItem] { model.library.filter { !$0.installed && matches($0) } }

    private func grid(_ items: [LibraryItem]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 18)], spacing: 22) {
            ForEach(items) { item in
                CoverCard(item: item, selected: item.id == model.selected?.id, running: model.running[item.id] != nil,
                          starting: model.launching[item.id] != nil || (model.busy.contains(item.id) && model.running[item.id] == nil))
                    .onTapGesture { model.selection = item.id }
                    .onTapGesture(count: 2) { if item.installed && model.running[item.id] == nil && model.launching[item.id] == nil { model.play(item.profile) } }
                    .contextMenu { GameMenu(model: model, item: item) }
            }
        }
    }

    var body: some View {
        if !model.steamReady {
            ContentUnavailableView {
                Label("Set up Windows Steam first", systemImage: "gamecontroller")
            } description: {
                Text("MacWin builds a Windows Steam for your Mac. You sign in with your own account and play the games you own.")
            } actions: {
                Button("Go to Setup", action: goToSetup).buttonStyle(.borderedProminent)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if let game = model.selected { Hero(model: model, item: game) }
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(model.profileProblems, id: \.file) { problem in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Couldn't load \(problem.file)").fontWeight(.semibold)
                                    Text(problem.message).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                                }
                                Spacer()
                                Button("Open Folder") { model.openProfilesFolder() }
                            }
                            .padding(12)
                            .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                        }
                        HStack(alignment: .center) {
                            Text("Your games").font(.title3.weight(.semibold))
                            Text("\(model.library.filter(\.installed).count) installed").foregroundStyle(.secondary)
                            Spacer()
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                                TextField("Search games", text: $query).textFieldStyle(.plain)
                                if !query.isEmpty {
                                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                        .buttonStyle(.plain).help("Clear the search").accessibilityLabel("Clear search")
                                }
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .frame(width: 220)
                            .background(CardStyle(), in: RoundedRectangle(cornerRadius: 8))
                            Button { model.addingGame = true } label: { Label("Add a Game", systemImage: "plus") }
                                .help("Install another game you own from Steam")
                        }
                        if !model.library.contains(where: \.installed) {
                            ContentUnavailableView {
                                Label("No games installed yet", systemImage: "square.stack.3d.down.right")
                            } description: {
                                Text("Install a game you own in MacWin's Windows Steam, and it shows up here by itself.")
                            } actions: {
                                Button("Add a Game") { model.addingGame = true }.buttonStyle(.borderedProminent)
                            }
                            .padding(.vertical, 12)
                        }
                        grid(installed)
                        if !query.isEmpty && installed.isEmpty && others.isEmpty {
                            Text("No games match \u{201C}\(query)\u{201D}.").foregroundStyle(.secondary).padding(.vertical, 8)
                        }
                        if !others.isEmpty {
                            DisclosureGroup(isExpanded: Binding(get: { showOthers || !query.isEmpty }, set: { showOthers = $0 })) {
                                grid(others).padding(.top, 12)
                            } label: {
                                HStack(spacing: 8) {
                                    Text("Other supported games").font(.headline)
                                    Text("\(others.count) not installed").foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { withAnimation(.snappy) { showOthers.toggle() } }
                            }
                            .padding(.top, 8)
                        }
                    }
                    .padding(.horizontal, 28)
                }
                .padding(.bottom, 28)
            }
            .ignoresSafeArea(edges: .top)
            .background(SurfaceStyle())
        }
    }
}

/// The selected game, large: banner art, logo, rating and the Play button.
struct Hero: View {
    let model: AppModel
    let item: LibraryItem

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { geo in
                Group {
                    if let image = localImage(item.hero) {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(colors: [accent.opacity(0.7), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height).clipped()
            }
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 14) {
                if let logo = localImage(item.logo) {
                    Image(nsImage: logo).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 340, maxHeight: 96, alignment: .leading)
                        .shadow(radius: 8)
                } else {
                    Text(item.profile.name).font(.system(size: 34, weight: .bold)).foregroundStyle(.white).shadow(radius: 6)
                }
                HStack(spacing: 12) {
                    if model.running[item.id] != nil {
                        Button { model.stop(item.profile) } label: {
                            Label("Stop", systemImage: "stop.fill").font(.title3.weight(.semibold)).padding(.horizontal, 22).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent).tint(.red).controlSize(.large)
                        .disabled(model.busy.contains(item.id) || model.stopping.contains(item.id))
                    } else if model.launching[item.id] != nil {
                        Button {} label: {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small).tint(.white)
                                Text("Starting…").font(.title3.weight(.semibold))
                            }
                            .padding(.horizontal, 14).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent).tint(.green.opacity(0.7)).controlSize(.large).disabled(true)
                    } else if item.installed {
                        Button { model.play(item.profile) } label: {
                            Label("Play", systemImage: "play.fill").font(.title3.weight(.semibold)).padding(.horizontal, 22).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent).tint(.green).controlSize(.large)
                        .disabled(model.busy.contains(item.id))
                    } else {
                        Button { model.install(item.profile) } label: {
                            Label("Install in Steam", systemImage: "arrow.down.circle.fill").padding(.horizontal, 10).padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent).controlSize(.large).disabled(model.busy.contains(item.id))
                    }
                    Menu { GameMenu(model: model, item: item) } label: { Image(systemName: "ellipsis") }
                        .menuStyle(.button).menuIndicator(.hidden).controlSize(.large).fixedSize()
                    if model.busy.contains(item.id), !model.stopping.contains(item.id) { ProgressView().controlSize(.small).tint(.white) }
                    VStack(alignment: .leading, spacing: 4) {
                        Pill(text: item.ratingLabel, color: item.rating.color, onDark: true)
                        if let warning = model.graphicsWarning[item.id] {
                            Label(warning, systemImage: "exclamationmark.triangle.fill")
                                .font(.callout).foregroundStyle(.orange).lineLimit(3).frame(maxWidth: 420, alignment: .leading)
                        }
                        if let failure = model.failure[item.id] {
                            FailureHelp(model: model, item: item, message: failure)
                        } else if model.running[item.id] != nil, model.stopping.contains(item.id) {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small).tint(.white)
                                Text("Closing \(item.profile.name)…").font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.9))
                            }
                        } else if model.running[item.id] != nil {
                            HStack(spacing: 10) {
                                Label(runningText, systemImage: "circle.fill").font(.callout.weight(.medium)).foregroundStyle(.green)
                                    .symbolEffect(.pulse)
                                if let tried = model.trying[item.id] {
                                    Button("Keep \(GraphicsInUse(renderer: tried).rawValue) for this game") { model.keepTriedRenderer(item) }
                                        .controlSize(.small)
                                }
                            }
                        } else if let status = model.status[item.id] {
                            Text(status).font(.callout).foregroundStyle(.white.opacity(0.85))
                        } else if let started = model.launching[item.id] {
                            TimelineView(.periodic(from: .now, by: 5)) { context in
                                if context.date.timeIntervalSince(started) > 40 {
                                    Button { model.restartWine() } label: {
                                        Text("Still not starting? **Restart Wine**").font(.callout).foregroundStyle(.white.opacity(0.85))
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Text("Starting the game. It opens in its own window.").font(.callout).foregroundStyle(.white.opacity(0.85))
                                }
                            }
                        } else if let note = item.profile.notes.first {
                            Text(note).font(.callout).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
                        } else if !item.tested {
                            Button { model.settingsItem = item } label: {
                                Text("Not tested yet. Doesn't run well? **Game Settings…**").font(.callout).foregroundStyle(.white.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(28)
        }
        .frame(height: 320)
        .clipped()
    }

    /// "Running on D3DMetal" once the graphics check has looked.
    var runningText: String {
        switch model.graphicsInUse[item.id] {
        case nil, .unknown?: return "Running"
        case let used?: return "Running on \(used.rawValue)"
        }
    }
}

/// Shown when a game closed soon after starting: what to try next.
struct FailureHelp: View {
    let model: AppModel
    let item: LibraryItem
    let message: String

    var body: some View {
        let other = model.alternativeRenderer(item.profile)
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "exclamationmark.triangle.fill").font(.callout.weight(.medium)).foregroundStyle(.orange)
                .frame(maxWidth: 460, alignment: .leading)
            HStack(spacing: 8) {
                Button("Restart Wine") { model.failure[item.id] = nil; model.restartWine() }
                    .help("Quits Steam and every game, then opens Steam again. Then click Play.")
                Button("Try \(GraphicsInUse(renderer: other).rawValue)") { model.play(item.profile, tryRenderer: other) }
                    .help("Starts the game once with another graphics layer, without changing its settings")
                Button("Diagnose…") { model.diagnose(item) }
                Button("Dismiss") { model.failure[item.id] = nil }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.7))
            }
            .controlSize(.small)
        }
    }
}

struct CoverCard: View {
    let item: LibraryItem
    let selected: Bool
    var running = false
    var starting = false
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                Group {
                    if let image = localImage(item.cover) {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            LinearGradient(colors: [accent.opacity(0.55), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
                            Text(item.profile.name).font(.headline).multilineTextAlignment(.center).foregroundStyle(.white).padding(12)
                        }
                    }
                }
                .aspectRatio(2 / 3, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .saturation(item.installed ? 1 : 0)
                .opacity(item.installed ? 1 : 0.55)
                if !item.installed { Pill(text: "Not installed", color: .black, onDark: true).padding(8) }
                if running { Pill(text: "● Running", color: .green, onDark: true).padding(8) }
                else if starting { Pill(text: "Starting…", color: .blue, onDark: true).padding(8) }
            }
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? accent : .clear, lineWidth: 3))
            .shadow(color: .black.opacity(hovering ? 0.35 : 0.18), radius: hovering ? 12 : 5, y: hovering ? 6 : 3)
            .scaleEffect(hovering ? 1.03 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: hovering)

            Text(item.profile.name).font(.callout.weight(.medium)).lineLimit(1)
            Pill(text: item.tested ? item.ratingLabel : "Untested", color: item.rating.color)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

struct GameMenu: View {
    let model: AppModel
    let item: LibraryItem

    var body: some View {
        if model.running[item.id] != nil {
            Button("Stop Game") { model.stop(item.profile) }
            Button("Show Game Folder") { model.showGameFolder(item.profile) }
        } else if item.installed {
            Button("Play") { model.play(item.profile) }
            Button("Show Game Folder") { model.showGameFolder(item.profile) }
        } else {
            Button("Install in Steam") { model.install(item.profile) }
        }
        if item.installed { Button("Game Settings…") { model.settingsItem = item } }
        if !item.profile.fixes.isEmpty { Button("Fixes…") { model.fixesGame = item.profile } }
        if item.installed { Button("Diagnose…") { model.diagnose(item) } }
        if item.installed { Button("Report a Problem…") { model.reportProblem(item.profile) } }
        Divider()
        Button("Stop Everything") { model.stopEverything() }.disabled(model.wineAction != nil)
        Button("Restart Wine") { model.restartWine() }.disabled(model.wineAction != nil)
    }
}

struct FixesSheet: View {
    struct Item: Identifiable {
        let profile: GameProfile
        var id: String { profile.id }
    }

    let profile: GameProfile
    let prefixID: String
    @Environment(\.dismiss) private var dismiss
    @State private var fixes: [FixAction] = []
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Fixes for \(profile.name)").font(.title3.weight(.semibold))
            Text("Changes MacWin can make to the game's files. Each is backed up and can be undone.")
                .font(.callout).foregroundStyle(.secondary)
            ForEach(fixes, id: \.id) { fix in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fix.title).fontWeight(.medium)
                        if fix.retired { Pill(text: "Breaks the game: undo it", color: .red) }
                        else if fix.experimental { Pill(text: "Experimental", color: .orange) }
                        Text(fix.reason.isEmpty ? fix.description : fix.reason).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if fix.applied {
                        Button("Undo") { act { try undoFixes(profile, prefixID: prefixID, id: fix.id) } }
                    } else {
                        Button("Apply") { act { try applyFixes(profile, prefixID: prefixID, id: fix.id) } }.disabled(!fix.available)
                    }
                }
                .padding(12)
                .background(CardStyle(), in: RoundedRectangle(cornerRadius: 8))
            }
            if !message.isEmpty { Text(message).font(.caption.monospaced()) }
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(22)
        .frame(width: 500)
        .onAppear(perform: reload)
    }

    // A retired fix shows only while it's applied, so it can be undone.
    func reload() { fixes = ((try? planFixes(profile, prefixID: prefixID)) ?? []).filter { !$0.retired || $0.applied } }

    func act(_ body: () throws -> String) {
        do { message = try body() } catch { message = "\(error)" }
        reload()
    }
}
