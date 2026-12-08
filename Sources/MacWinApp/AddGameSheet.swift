import SwiftUI

/// How games get into MacWin: you install them in its Windows Steam, and the Library picks them up.
struct AddGameSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var before: Set<String> = []

    /// Games that finished installing while this sheet was open.
    private var newGames: [LibraryItem] { model.library.filter { $0.installed && !before.contains($0.id) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Add a Game").font(.title2.weight(.semibold))
                Text("Games come from your Steam account. You must own the game.").foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 14) {
                step(1, "Install it in MacWin's Steam",
                     "MacWin runs its own Windows copy of Steam, separate from Steam for Mac. Select the game in your Steam library and click Install.") {
                    Button("Open My Steam Library") { model.openSteamWindow("steam://open/games") }
                        .buttonStyle(.borderedProminent)
                }
                step(2, "It shows up here by itself",
                     "When Steam finishes installing, the game appears in your Library. A game MacWin hasn't seen before is marked Untested: click Play to try it.") {
                    EmptyView()
                }
            }
            .padding(16)
            .background(CardStyle(), in: RoundedRectangle(cornerRadius: 10))

            if let game = newGames.first {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.title3)
                    Text("**\(game.profile.name)** is in your Library.")
                    Spacer()
                    Button("Show It") { model.selection = game.id; dismiss() }.buttonStyle(.borderedProminent)
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Watching for new games…").font(.callout).foregroundStyle(.secondary)
                }
            }

            Text("Doesn't run well? Select the game, then ⋯ → Game Settings…")
                .font(.callout).foregroundStyle(.secondary)

            HStack {
                Button("Tutorial: Add a Game and Change Settings…") { model.open(repoURL + "/blob/main/docs/add-a-game.md") }.buttonStyle(.link)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520)
        .onAppear { before = Set(model.library.filter(\.installed).map(\.id)) }
    }

    private func step(_ n: Int, _ title: String, _ detail: String, @ViewBuilder actions: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.headline).foregroundStyle(.white).frame(width: 26, height: 26).background(accent, in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                actions()
            }
        }
    }
}
