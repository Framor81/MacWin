import MacWinKit
import SwiftUI

/// Game Settings: choose how a game starts, without writing a profile by hand.
struct GameSettingsSheet: View {
    let model: AppModel
    let item: LibraryItem
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ProfileDraft
    @State private var programs: [String] = []
    @State private var error: String?

    init(model: AppModel, item: LibraryItem) {
        self.model = model
        self.item = item
        _draft = State(initialValue: item.tested ? ProfileDraft(item.profile)
            : ProfileDraft(appID: item.profile.primaryAppID, name: item.profile.name, programs: []))
    }

    private let renderers: [(String?, String)] = [("d3dmetal", "D3DMetal (recommended)"), ("dxmt", "DXMT"), ("dxvk", "DXVK"), (nil, "Wine's default")]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Game Settings").font(.title2.weight(.semibold))
                Text(item.profile.name).foregroundStyle(.secondary)
            }

            Form {
                Section {
                    Picker("Program", selection: $draft.program) {
                        ForEach(Array(programs.enumerated()), id: \.element) { i, path in
                            Text(i == 0 ? "\(path)  (recommended)" : path).tag(String?.some(path))
                        }
                        if let current = draft.program, !programs.contains(current) { Text(current).tag(String?.some(current)) }
                        Text("Through Steam").tag(String?.none)
                    }
                    Picker("Graphics", selection: $draft.renderer) {
                        ForEach(renderers, id: \.1) { Text($0.1).tag($0.0) }
                    }
                } header: {
                    Text("Starting the game")
                } footer: {
                    Text("Most games need their own program and D3DMetal. If a game won't start, try another graphics option.")
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
                Section("Fine-tuning") {
                    LabeledContent("Launch options") {
                        HStack {
                            TextField("", text: $draft.arguments, prompt: Text("optional"))
                            Menu("Suggest") {
                                Button("-force-d3d11  (Unity games)") { draft.arguments = "-force-d3d11" }
                                Button("-dx11  (Unreal games)") { draft.arguments = "-dx11" }
                                Button("-d3d12  (Unreal games)") { draft.arguments = "-d3d12" }
                                Button("None") { draft.arguments = "" }
                            }
                            .fixedSize()
                        }
                    }
                    Toggle(isOn: $draft.retina) {
                        Text("Retina resolution")
                        Text("Sharper on Retina screens, but slower, and some games then show tiny menus.")
                    }
                    Toggle(isOn: $draft.steamOverlay) {
                        Text("Steam overlay")
                        Text("Shift+Tab in game. Turn off if the mouse or keyboard stops working; invites still work from Steam's window.")
                    }
                    Picker(selection: frameRate) {
                        Text("Off").tag(0)
                        Text("Top left").tag(1)
                        Text("Top right").tag(2)
                    } label: {
                        Text("Show frame rate")
                        Text("Metal's performance overlay in a corner of the game: frames per second and frame time.")
                    }
                }
                Section {
                    Picker("How well does it run?", selection: $draft.result) {
                        ForEach(ProfileDraft.Result.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField("Tip for players", text: $draft.tip, prompt: Text("optional, e.g. Play in fullscreen"))
                } header: {
                    Text("Your result")
                } footer: {
                    Text("Shown on the game's cover. Click Share… to send it to MacWin, so everyone gets these settings.")
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .frame(height: 420)  // scrolls, so the sheet fits inside MacWin's window

            Text("MacWin saves these settings on your Mac; the game's files aren't changed.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            if let error { Text(error).font(.callout).foregroundStyle(.red) }

            HStack {
                if model.hasOwnSettings(draft.id) {
                    Button("Reset") { model.resetSettings(draft.id); dismiss() }
                        .help("Remove your settings and go back to MacWin's")
                }
                Button("Share…") { share() }
                    .help("Save, then open a GitHub form with these settings filled in, so everyone gets this game")
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(play: false) }
                Button("Save & Play") { save(play: true) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 620)
        .onAppear {
            programs = model.programs(for: item.profile)
            if !item.tested, draft.program == nil { draft.program = programs.first }
        }
    }

    /// Off, top left or top right, kept as the two profile settings it stands for.
    private var frameRate: Binding<Int> {
        Binding(get: { draft.fpsOverlay ? (draft.fpsTopLeft ? 1 : 2) : 0 },
                set: { draft.fpsOverlay = $0 != 0; draft.fpsTopLeft = $0 == 1 })
    }

    private func share() {
        do {
            try model.saveSettings(draft, play: false)
            model.open(draft.shareURL().absoluteString)
            dismiss()
        } catch {
            self.error = "\(error)"
        }
    }

    private func save(play: Bool) {
        do {
            try model.saveSettings(draft, play: play)
            dismiss()
        } catch {
            self.error = "\(error)"
        }
    }
}
