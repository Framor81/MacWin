import AppKit
import MacWinKit
import SwiftUI

/// Artwork comes from Windows Steam's own cache in the wrapper, so nothing is downloaded.
private let imageCache = NSCache<NSURL, NSImage>()

/// Loads and decodes a picture off the main thread, so scrolling and switching games never wait on the disk.
@MainActor private func loadImage(_ url: URL) async -> NSImage? {
    let decoded = await Task.detached(priority: .userInitiated) { () -> CGImage? in
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }.value
    guard let decoded else { return nil }
    let image = NSImage(cgImage: decoded, size: NSSize(width: decoded.width, height: decoded.height))
    imageCache.setObject(image, forKey: url as NSURL)
    return image
}

/// A cover, banner or logo from disk: shown at once if already loaded, otherwise faded in when ready.
enum ArtPhase { case loading, image(Image), missing }

struct LocalArt<Content: View>: View {
    let url: URL?
    let content: (ArtPhase) -> Content
    @State private var loaded: (url: URL, image: NSImage?)?

    init(url: URL?, @ViewBuilder content: @escaping (ArtPhase) -> Content) {
        self.url = url
        self.content = content
    }

    var body: some View {
        content(phase)
            .task(id: url) {
                guard let url, imageCache.object(forKey: url as NSURL) == nil else { return }
                let image = await loadImage(url)
                withAnimation(.easeOut(duration: 0.2)) { loaded = (url, image) }
            }
    }

    private var phase: ArtPhase {
        guard let url else { return .missing }
        if let image = imageCache.object(forKey: url as NSURL) { return .image(Image(nsImage: image)) }
        guard let loaded, loaded.url == url else { return .loading }
        return loaded.image.map { .image(Image(nsImage: $0)) } ?? .missing
    }
}

struct LibraryView: View {
    let model: AppModel
    let goToSetup: () -> Void
    @State private var query = ""
    @State private var showOthers = false  // supported games you haven't installed, collapsed by default
    @State private var gridWidth: CGFloat = 0
    @AppStorage("librarySort") private var sort = "recent"  // "recent" or "name"
    @FocusState private var gridFocused: Bool
    @FocusState private var searchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func matches(_ item: LibraryItem) -> Bool {
        query.isEmpty || item.profile.name.localizedCaseInsensitiveContains(query.trimmingCharacters(in: .whitespaces))
    }
    /// Recently played first (games never played after, by name), or by name.
    private var installed: [LibraryItem] {
        let games = model.library.filter { $0.installed && matches($0) }
        guard sort == "recent" else { return games }
        return games.sorted { a, b in
            switch (a.lastPlayed, b.lastPlayed) {
            case let (x?, y?): return x > y
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return a.profile.name.localizedStandardCompare(b.profile.name) == .orderedAscending
            }
        }
    }
    private var others: [LibraryItem] { model.library.filter { !$0.installed && matches($0) } }

    private func canPlay(_ item: LibraryItem) -> Bool {
        item.installed && model.running[item.id] == nil && model.launching[item.id] == nil && !model.busy.contains(item.id)
    }

    /// Pick a game: its page slides into view at the top, where Play is.
    private func select(_ item: LibraryItem, _ proxy: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) {
            model.selection = item.id
            proxy.scrollTo("hero", anchor: .top)
        }
    }

    /// Arrow keys move through the games, a row at a time up and down; Return plays the selected one.
    private func move(_ key: KeyEquivalent, _ proxy: ScrollViewProxy) -> KeyPress.Result {
        let othersShown = showOthers || !query.isEmpty
        let lists = [installed, othersShown ? others : []].filter { !$0.isEmpty }
        guard !searchFocused else { return .ignored }  // typing in the search box moves nothing and plays nothing
        guard let current = model.selected,
              let list = lists.first(where: { $0.contains { $0.id == current.id } }),
              let index = list.firstIndex(where: { $0.id == current.id }) else {
            // The selected game is hidden by the search or a collapsed section: arrows pick the first
            // game shown, and Return does nothing, since the game in the banner isn't in the grid.
            guard key != .return, let first = lists.first?.first else { return .ignored }
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                model.selection = first.id
                proxy.scrollTo(first.id)
            }
            return .handled
        }
        if key == .return {
            guard canPlay(current) else { return .ignored }
            model.play(current.profile)
            return .handled
        }
        let columns = max(1, Int((gridWidth + 18) / (150 + 18)))  // as many as the adaptive grid fits
        let step = [KeyEquivalent.leftArrow: -1, .rightArrow: 1, .upArrow: -columns, .downArrow: columns][key] ?? 0
        let next = index + step
        guard step != 0, list.indices.contains(next) else { return .handled }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
            model.selection = list[next].id
            proxy.scrollTo(list[next].id)
        }
        return .handled
    }

    private func grid(_ items: [LibraryItem], _ proxy: ScrollViewProxy) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 18)], spacing: 22) {
            ForEach(items) { item in
                let running = model.running[item.id] != nil
                Button { gridFocused = true; select(item, proxy) } label: {
                    CoverCard(item: item, selected: item.id == model.selected?.id, running: running,
                              starting: model.launching[item.id] != nil || (model.busy.contains(item.id) && !running),
                              play: canPlay(item) ? { select(item, proxy); model.play(item.profile) } : nil)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.profile.name), \(item.rating.label)\(running ? ", running" : "")\(item.installed ? "" : ", not installed")")
                .accessibilityAddTraits(item.id == model.selected?.id ? .isSelected : [])
                .accessibilityAction(named: "Play") { if canPlay(item) { model.play(item.profile) } }
                .contextMenu { GameMenu(model: model, item: item) }
                .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.94)))
                .id(item.id)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
        // A game finishing its install in Steam arrives in the grid instead of popping in.
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85), value: items.map(\.id))
    }

    var body: some View {
        if !model.loaded {
            // The first status check takes a moment; don't flash "Set up Windows Steam first" at people who have.
            ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity).background(SurfaceStyle())
        } else if !model.steamReady {
            ContentUnavailableView {
                Label("Set up Windows Steam first", systemImage: "gamecontroller")
            } description: {
                Text("MacWin builds a Windows Steam for your Mac. You sign in with your own account and play the games you own.")
            } actions: {
                Button("Go to Setup", action: goToSetup).buttonStyle(.borderedProminent)
            }
        } else {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    // With nothing installed, the empty state below is the page: no game you may not own up top.
                    if let game = model.selected, model.library.contains(where: \.installed) {
                        ZStack { Hero(model: model, item: game).id(game.id).transition(.opacity) }  // cross-fades between games
                            .id("hero")
                    }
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
                                TextField("Search games", text: $query).textFieldStyle(.plain).focused($searchFocused)
                                if !query.isEmpty {
                                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                        .buttonStyle(.plain).help("Clear the search").accessibilityLabel("Clear search")
                                }
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .frame(width: 220)
                            .background(CardStyle(), in: RoundedRectangle(cornerRadius: 8))
                            Menu {
                                Picker("Sort by", selection: $sort) {
                                    Text("Recently Played").tag("recent")
                                    Text("Name").tag("name")
                                }
                                .pickerStyle(.inline)
                            } label: {
                                Label("Sort", systemImage: "arrow.up.arrow.down")
                            }
                            .menuStyle(.button).fixedSize()
                            .help(sort == "recent" ? "Sorted by recently played" : "Sorted by name")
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
                        grid(installed, proxy)
                        if !query.isEmpty && installed.isEmpty && others.isEmpty {
                            Text("No games match \u{201C}\(query)\u{201D}.").foregroundStyle(.secondary).padding(.vertical, 8)
                        }
                        HStack(spacing: 4) {
                            Text("Want a game tested and supported?").foregroundStyle(.secondary)
                            Button("Suggest a Game") { model.suggestGame() }.buttonStyle(.link)
                        }
                        .font(.callout)
                        if !others.isEmpty {
                            DisclosureGroup(isExpanded: Binding(get: { showOthers || !query.isEmpty }, set: { showOthers = $0 })) {
                                grid(others, proxy).padding(.top, 12)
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
            .focusable()
            .focusEffectDisabled()
            .focused($gridFocused)
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .return]) { move($0.key, proxy) }
            .onAppear { gridFocused = true }
            }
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
                LocalArt(url: item.hero) { phase in
                    switch phase {
                    case let .image(image): image.resizable().aspectRatio(contentMode: .fill)
                    case .loading: Color.black
                    case .missing: LinearGradient(colors: [accent.opacity(0.7), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height).clipped()
            }
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 14) {
                LocalArt(url: item.logo) { phase in
                    switch phase {
                    case let .image(logo):
                        logo.resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 340, maxHeight: 96, alignment: .leading)
                            .shadow(radius: 8)
                    case .loading: Color.clear.frame(width: 340, height: 96)
                    case .missing: Text(item.profile.name).font(.system(size: 34, weight: .bold)).foregroundStyle(.white).shadow(radius: 6)
                    }
                }
                HStack(spacing: 12) {
                    if model.running[item.id] != nil {
                        Button { model.stop(item.profile) } label: {
                            Label("Stop", systemImage: "stop.fill").font(.title3.weight(.semibold)).frame(minWidth: 110).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent).tint(.red).controlSize(.large)
                        .disabled(model.busy.contains(item.id) || model.stopping.contains(item.id))
                    } else if model.launching[item.id] != nil {
                        Button {} label: {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small).tint(.white)
                                Text("Starting…").font(.title3.weight(.semibold))
                            }
                            .frame(minWidth: 110).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent).tint(.green.opacity(0.7)).controlSize(.large).disabled(true)
                    } else if item.installed {
                        Button { model.play(item.profile) } label: {
                            Label("Play", systemImage: "play.fill").font(.title3.weight(.semibold)).frame(minWidth: 110).padding(.vertical, 6)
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
                        .help("More for \(item.profile.name)").accessibilityLabel("More actions for \(item.profile.name)")
                    if model.busy.contains(item.id), !model.stopping.contains(item.id) { ProgressView().controlSize(.small).tint(.white) }
                    VStack(alignment: .leading, spacing: 4) {
                        Pill(text: item.rating.label, color: item.rating.color, onDark: true)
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
                                        Text("Still not starting? **Restart Steam**").font(.callout).foregroundStyle(.white.opacity(0.85))
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Text("Starting the game. It opens in its own window.").font(.callout).foregroundStyle(.white.opacity(0.85))
                                }
                            }
                        } else if let note = item.profile.notes.first {
                            Text(note).font(.callout).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
                        } else if let found = item.antiCheat {
                            Text("Uses \(found), which doesn't run on a Mac, so it most likely won't start. Some games only use it online.")
                                .font(.callout).foregroundStyle(.white.opacity(0.85)).frame(maxWidth: 460, alignment: .leading)
                        } else if !item.tested {
                            Button { model.settingsItem = item } label: {
                                Text("Not tested with MacWin yet. Click Play to try it; if it doesn't run, open **Game Settings…**")
                                    .font(.callout).foregroundStyle(.white.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(28)
            // Play → Starting… → Stop, and the line under the rating, change smoothly rather than jump.
            .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: phase)
        }
        .frame(height: 320)
        .clipped()
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What the game is doing, for animating between states (not on every refresh).
    private var phase: [Bool] {
        [model.running[item.id] != nil, model.launching[item.id] != nil, model.stopping.contains(item.id),
         model.failure[item.id] != nil, model.busy.contains(item.id)]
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
                Button("Restart Steam") { model.failure[item.id] = nil; model.restartWine() }
                    .help("Quits Steam and every game, then opens Steam again. Then click Play.")
                Button("Try Another Graphics Mode") { model.play(item.profile, tryRenderer: other) }
                    .help("Starts the game once with \(GraphicsInUse(renderer: other).rawValue) instead, without changing its settings")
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
    /// Set when the game can start now: a play button shows over the cover on hover.
    var play: (() -> Void)?
    @State private var hovering = false
    @State private var onPlay = false  // the pointer is on the play button itself
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                LocalArt(url: item.cover) { phase in
                    switch phase {
                    case let .image(image): image.resizable().aspectRatio(contentMode: .fill)
                    case .loading: Color.primary.opacity(0.08)
                    case .missing:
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
                Group {
                    if !item.installed { Pill(text: "Not installed", color: .black, onDark: true) }
                    if running { Pill(text: "Running", color: .green, onDark: true, dot: true) }
                    else if starting { Pill(text: "Starting…", color: .blue, onDark: true) }
                }
                .padding(8)
                .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.9, anchor: .topLeading)))
            }
            .overlay(alignment: .bottomTrailing) {
                if hovering, let play {
                    Button(action: play) {
                        Image(systemName: "play.fill").font(.title3.weight(.bold)).foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(.green).brightness(onPlay ? 0.08 : 0))
                            // Pointing at Play: it grows and glows green, so it's clear a click starts the game.
                            .shadow(color: .green.opacity(onPlay ? 0.9 : 0), radius: onPlay ? 14 : 0)
                            .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
                            .scaleEffect(onPlay && !reduceMotion ? 1.15 : 1)
                            .animation(.easeOut(duration: 0.15), value: onPlay)
                    }
                    .buttonStyle(.plain).help("Play \(item.profile.name)").padding(10)
                    .onHover { onPlay = $0 }
                    .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.8)))
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? accent : .clear, lineWidth: 3))
            .shadow(color: .black.opacity(hovering ? 0.35 : 0.18), radius: hovering ? 12 : 5, y: hovering ? 6 : 3)
            .scaleEffect(hovering && !reduceMotion ? 1.03 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: hovering)
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: [running, starting])

            Text(item.profile.name).font(.callout.weight(.medium)).lineLimit(1)
            Pill(text: item.rating.label, color: item.rating.color)
                .help(item.profile.notes.first ?? "")
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0; if !$0 { onPlay = false } }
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
        if !item.tested { Button("Ask for Support…") { model.suggestGame(item) } }
        // Stop Everything and Restart Steam act on every game, so they live in the Steam menu, not here.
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
