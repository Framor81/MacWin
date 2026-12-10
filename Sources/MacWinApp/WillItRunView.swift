import MacWinKit
import SwiftUI

/// Will It Run?: check a Windows game before buying it. Search Steam or paste a store link; each result says
/// whether it has a Mac version, was tested in MacWin, or ships anti-cheat.
struct WillItRunView: View {
    let model: AppModel

    struct Result: Identifiable {
        let game: StoreGame
        let verdict: Verdict
        var id: Int { game.id }
    }

    @State private var query = ""
    @State private var results: [Result] = []
    @State private var searching = false
    @State private var searched = ""  // the query the results are for
    @State private var known: [Int: GameDetails] = [:]  // store details already fetched, by app ID
    @State private var problem: String?
    @State private var antiCheat: [Int: [String]]?
    @State private var antiCheatUnavailable = false  // the list failed to download this visit; don't hold up every search for it
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tested: [GameProfile] { model.library.filter(\.tested).map(\.profile) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Will it run?").font(.largeTitle.weight(.bold))
                    Text("Check a Windows game before you buy it. Search Steam, or paste a link to the game's store page.")
                        .foregroundStyle(.secondary)
                }

                // Before anyone buys anything: what these results are, and aren't.
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "info.circle.fill").font(.title3).foregroundStyle(accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("A guide, not a promise").font(.headline)
                        Text("MacWin is a community project, and games are tested by players. It can't guarantee that a game runs, or how well. If one doesn't work for you, Steam refunds games bought in the last 14 days with less than 2 hours played.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(accent.opacity(0.35), lineWidth: 1))

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.title3).foregroundStyle(.secondary)
                    TextField("Game name or Steam store link", text: $query)
                        .textFieldStyle(.plain).font(.title3).focused($focused)
                    if searching { ProgressView().controlSize(.small) }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(CardStyle(), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(focused ? accent.opacity(0.8) : .clear, lineWidth: 1.5))

                if let problem {
                    Label(problem, systemImage: "wifi.exclamationmark").foregroundStyle(.orange)
                } else if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Tested in MacWin").font(.headline)
                        FlowRow(names: tested.map(\.name).sorted()) { query = $0 }
                    }
                } else if !searching && results.isEmpty && searched == query {
                    Text("No Steam games match \u{201C}\(query)\u{201D}.").foregroundStyle(.secondary)
                }

                VStack(spacing: 10) {
                    ForEach(results) { result in
                        ResultRow(result: result, model: model)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: results.map(\.id))

                Text("Sources: the Steam store, MacWin's tested games and [AreWeAntiCheatYet](https://areweanticheatyet.com)'s list of games with anti-cheat. **Good chance**, **Maybe** and **Unlikely** are guesses from a game's store page.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(32)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .onAppear { focused = true }
        // Search as you type, once typing pauses.
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await search()
        }
    }

    private func search() async {
        guard let request = storeRequest(for: query) else { results = []; problem = nil; searched = query; return }
        searching = true
        defer { searching = false }
        do {
            // The anti-cheat list downloads alongside the first search. A download cut short by typing is tried
            // again on the next search; one that failed isn't, and anti-cheat then comes only from store pages.
            let needList = antiCheat == nil && !antiCheatUnavailable
            async let list = needList ? try? URLSession.shared.data(for: URLRequest(url: antiCheatListURL, timeoutInterval: 10)) : nil
            let (data, _) = try await URLSession.shared.data(from: request)
            if needList, !Task.isCancelled {
                let parsed = (await list).map { parseAntiCheatList($0.0) } ?? [:]
                if parsed.isEmpty { antiCheatUnavailable = true } else { antiCheat = parsed }
            }
            guard !Task.isCancelled else { return }
            // The store search can't tell games from DLC and soundtracks; each one's store details can.
            let found = parseStoreAnswer(data).prefix(10)
            let missing = found.map(\.id).filter { known[$0] == nil }
            let fetched = await withTaskGroup(of: (Int, GameDetails?).self) { group in
                for id in missing {
                    group.addTask { (id, (try? await URLSession.shared.data(from: gameDetailsURL(id))).flatMap { parseGameDetails($0.0) }) }
                }
                return await group.reduce(into: [Int: GameDetails]()) { if let details = $1.1 { $0[$1.0] = details } }
            }
            known.merge(fetched) { $1 }
            guard !Task.isCancelled else { return }
            let profiles = loadProfiles()
            // Only games: no DLC, soundtracks, demos or videos. A game whose details didn't load still shows.
            results = found.filter { (known[$0.id]?.type ?? "game") == "game" }.prefix(8).map {
                Result(game: $0, verdict: verdict(for: $0, profiles: profiles, antiCheat: antiCheat ?? [:], details: known[$0.id]))
            }
            searched = query
            problem = nil
        } catch {
            if (error as? URLError)?.code == .cancelled || Task.isCancelled { return }
            problem = "Couldn't reach the Steam store. Check your internet connection."
        }
    }
}

private struct ResultRow: View {
    let result: WillItRunView.Result
    let model: AppModel
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AsyncImage(url: result.game.image) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.primary.opacity(0.08)
            }
            .frame(width: 138, height: 52).clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(result.game.name).font(.headline).lineLimit(1)
                    Pill(text: label, color: color)
                }
                Text(explanation).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Button("Steam Store") { NSWorkspace.shared.open(result.game.storeURL) }
                    .help("Opens the game's store page in your browser")
                if case .untested = result.verdict {
                    Button("Suggest") { model.suggestGame(name: result.game.name, appID: result.game.id, antiCheat: nil) }
                        .help("Ask for this game to be tested in MacWin")
                }
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(CardStyle(), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(color.opacity(hovering ? 0.6 : 0.25), lineWidth: 1))
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onHover { hovering = $0 }
    }

    var label: String {
        switch result.verdict {
        case .macVersion: return "Mac version"
        case .works(let tip): return tip == nil ? "Works" : "Works with a tip"
        case .doesntWork: return "Doesn't work"
        case .antiCheat: return "Anti-cheat"
        case .untested(let outlook):
            switch outlook?.chance {
            case .good?: return "Good chance"
            case .poor?: return "Unlikely"
            case .fair?: return "Maybe"
            case nil: return "Untested"
            }
        }
    }

    var color: Color {
        switch result.verdict {
        case .macVersion: return .blue
        case .works(let tip): return tip == nil ? .green : .teal
        case .doesntWork, .antiCheat: return .red
        case .untested(let outlook):
            switch outlook?.chance {
            case .good?: return .teal
            case .poor?: return .red
            case .fair?, nil: return .orange
            }
        }
    }

    var explanation: String {
        switch result.verdict {
        case .macVersion:
            return "Has a Mac version. Play it in the Mac Steam app; you don't need MacWin for it."
        case .works(let tip):
            return "Tested in MacWin and it runs." + (tip.map { " Tip: \($0)" } ?? "")
        case .doesntWork(let note):
            return "Tested in MacWin, and it doesn't run yet." + (note.map { " \($0)" } ?? "")
        case .antiCheat(let names):
            return "Uses \(names.joined(separator: " and ")), which \(names.count == 1 ? "doesn't" : "don't") run on a Mac."
        case .untested(let outlook):
            let reasons = outlook?.reasons ?? []
            return reasons.isEmpty ? "Not tested in MacWin yet. Many Windows games run." : reasons.joined(separator: " ")
        }
    }
}

/// Tested game names as small buttons that wrap onto new lines; clicking one checks it.
private struct FlowRow: View {
    let names: [String]
    let pick: (String) -> Void

    var body: some View {
        WrapLayout(spacing: 8) {
            ForEach(names, id: \.self) { name in
                Button(name) { pick(name) }.buttonStyle(.bordered).controlSize(.small)
            }
        }
    }
}

private struct WrapLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
        }
        return CGSize(width: width, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}
