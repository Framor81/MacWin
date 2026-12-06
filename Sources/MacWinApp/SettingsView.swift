import MacWinKit
import SwiftUI

/// Everything you might need after setup: updates and release notes, repairs, and your files.
struct SettingsView: View {
    let model: AppModel
    @AppStorage("appearance") private var appearance = Appearance.system.rawValue
    @AppStorage(startSteamEarlyKey) private var startSteamEarly = false
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Settings").font(.largeTitle.weight(.bold))
                    Text("Updates, repairs and your files.").foregroundStyle(.secondary)
                }

                Card(title: "Appearance", icon: "circle.lefthalf.filled") {
                    Row(title: "Theme", detail: "Dark uses deep navy instead of black. System follows your Mac.") {
                        Picker("Theme", selection: $appearance) {
                            ForEach(Appearance.allCases) { Text($0.rawValue).tag($0.rawValue) }
                        }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 220)
                    }
                }

                Card(title: "Steam", icon: "gamecontroller") {
                    Row(title: "Start Steam when MacWin opens",
                        detail: "Steam starts in the background, so your first Play doesn't wait for it. Uses some memory while MacWin is open.") {
                        Toggle("Start Steam when MacWin opens", isOn: $startSteamEarly).toggleStyle(.switch).labelsHidden()
                    }
                }

                Card(title: "Updates", icon: "arrow.down.circle") {
                    Row(title: "MacWin \(MacWinKit.version)", detail: "Updating keeps your settings, games and Windows Steam.") {
                        Button("Check for Updates…") { model.checkForUpdates() }.buttonStyle(.borderedProminent)
                    }
                    Divider()
                    Row(title: "Release notes", detail: "What changed in each version, on GitHub.") {
                        Button("What's New in \(MacWinKit.version)") { model.open(releaseNotesURL(MacWinKit.version)) }
                        Button("All Releases") { model.open(repoURL + "/releases") }
                    }
                }

                Card(title: "Repair and troubleshooting", icon: "wrench.and.screwdriver") {
                    Row(title: "Repair",
                        detail: (model.repairing ? nil : model.repairMessage) ?? "Something not working? Checks Rosetta, Sikarugir's files, Windows Steam, its Wine engine and graphics layers, and fixes what's wrong, downloading what's needed.") {
                        Button(model.repairing ? "Repairing…" : "Repair") { model.repairWrapper() }.disabled(model.repairing || model.settingUp)
                    }
                    if !model.repairSteps.isEmpty { RepairChecklist(steps: model.repairSteps) }
                    Divider()
                    Row(title: "Restart Wine", detail: model.steamNotice ?? "A game won't start or Steam's window won't open? Quits Steam and every game, then opens Steam again.") {
                        Button("Restart Wine") { model.restartWine() }.disabled(!model.steamReady)
                    }
                    Divider()
                    Row(title: "Stop Everything", detail: "Closes Steam and every game in the wrapper.") {
                        Button("Stop Everything") { model.stopEverything() }.disabled(!model.steamReady)
                    }
                    Divider()
                    Row(title: "Report a problem", detail: "Opens a GitHub form with your Mac, MacWin and a short log, personal details removed. You review it before sending. For a game, use its ⋯ menu.") {
                        Button("Report a Problem…") { model.reportProblem(nil) }
                    }
                }

                Card(title: "Your files", icon: "folder") {
                    Row(title: "Everything MacWin uses", detail: "Windows Steam, your games, the Wine engine, graphics layers, Sikarugir's files and logs, with their sizes.") {
                        Button("Show Files…") { openWindow(id: "files") }
                    }
                    Divider()
                    Row(title: "Your game profiles", detail: "Settings you saved in Game Settings, one file per game.") {
                        Button("Open Folder") { model.openProfilesFolder() }
                    }
                    Divider()
                    Row(title: "Logs", detail: "What happened when games and Steam started. They stay on your Mac.") {
                        Button("Show Logs") { model.showLogs() }
                    }
                    Divider()
                    Row(title: "Windows Steam wrapper", detail: "Use a Sikarugir wrapper you made yourself instead.") {
                        Button("Use Existing Wrapper…") { model.useExistingWrapper() }
                    }
                }

                Card(title: "Start over", icon: "arrow.counterclockwise") {
                    Row(title: "Fresh Setup", detail: "Rebuilds Windows Steam's wrapper, Wine engine and graphics layers with the tested versions. Keeps your Steam install, sign-in and games unless you choose otherwise.") {
                        Button("Fresh Setup…") { model.freshSetup() }.disabled(model.settingUp)
                    }
                    Divider()
                    Row(title: "Uninstall MacWin", detail: "Removes everything MacWin added, and MacWin itself. Asks whether to keep your Steam games.") {
                        Button("Uninstall…") { model.uninstall() }
                    }
                }
            }
            .padding(32)
            .frame(maxWidth: 720, alignment: .leading)
        }
    }
}

func releaseNotesURL(_ version: String) -> String { repoURL + "/releases/tag/v" + version }

private struct Card<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.headline)
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardStyle(), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct Row<Actions: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) { actions() }
        }
    }
}

/// Repair's checks: "3/6", each with what it found.
private struct RepairChecklist: View {
    let steps: [RepairStep]

    var body: some View {
        let done = steps.filter { $0.state != .waiting && $0.state != .checking }.count
        VStack(alignment: .leading, spacing: 8) {
            Text(done == steps.count ? "\(done)/\(steps.count) checks done" : "Check \(min(done + 1, steps.count))/\(steps.count)")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(steps) { step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    icon(step.state).frame(width: 16)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(step.id + 1). \(step.title)").font(.callout.weight(.medium))
                            .foregroundStyle(step.state == .waiting ? .secondary : .primary)
                        if !step.detail.isEmpty {
                            Text(step.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .animation(.easeOut(duration: 0.2), value: steps)
    }

    @ViewBuilder func icon(_ state: RepairStep.State) -> some View {
        switch state {
        case .waiting: Image(systemName: "circle").foregroundStyle(.tertiary)
        case .checking: ProgressView().controlSize(.mini)
        case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .fixed: Image(systemName: "wrench.and.screwdriver.fill").foregroundStyle(.teal)
        case .problem: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}
