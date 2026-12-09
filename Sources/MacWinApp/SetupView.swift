import MacWinKit
import SwiftUI

struct SetupView: View {
    let model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Setup").font(.largeTitle.weight(.bold))
                    Text("One-time setup, about 5 minutes. MacWin builds a Windows version of Steam that runs on your Mac.")
                        .foregroundStyle(.secondary)
                }

                if !model.steamReady {
                    ForEach(model.preflight, id: \.title) { issue in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: issue.blocking ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(issue.blocking ? .red : .orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(issue.title).fontWeight(.semibold)
                                Text(issue.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background((issue.blocking ? Color.red : .orange).opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    }
                }

                VStack(spacing: 0) {
                    StepRow(number: 1, title: "Rosetta 2", state: model.rosetta) {
                        if model.installingRosetta {
                            ProgressView().controlSize(.small)
                        } else if case .needed = model.rosetta {
                            Button("Install Rosetta") { model.setUpRosetta() }.buttonStyle(.borderedProminent)
                        }
                    }
                    Divider().padding(.leading, 56)
                    StepRow(number: 2, title: "Windows engine", state: sikarugirState) {
                        if model.installingSikarugir != nil {
                            ProgressView().controlSize(.small)
                        } else if case .needed = model.sikarugir {
                            Button("Download") { model.installSikarugir() }.buttonStyle(.borderedProminent)
                        }
                    }
                    Divider().padding(.leading, 56)
                    StepRow(number: 3, title: "Windows Steam", state: model.steamInstalled) {
                        if !model.steamReady {
                            let waitingFor: String? = model.rosetta != .ok("Installed") ? "Install Rosetta first (step 1)."
                                : model.sikarugir.isOK ? nil : "Download the Windows engine first (step 2)."
                            Button("Set Up") { model.setUp() }
                                .buttonStyle(.borderedProminent)
                                .disabled(model.settingUp || model.preflight.contains(where: \.blocking) || waitingFor != nil)
                                .help(waitingFor ?? "Builds Windows Steam and opens it so you can sign in")
                        }
                    }
                    Divider().padding(.leading, 56)
                    StepRow(number: 4, title: "Sign in to Steam", state: signInState) {
                        if model.steamReady && model.steam != .signedIn {
                            Button(model.steam == .closed ? "Open Steam" : "Show Steam") { model.openSteamWindow() }
                        } else if model.steam == .signedIn {
                            Button("Go to Library") { model.page = .library }.buttonStyle(.borderedProminent)
                        }
                    }
                }
                .padding(.vertical, 6)
                .background(CardStyle(), in: RoundedRectangle(cornerRadius: 12))

                if model.settingUp || !model.setupLines.isEmpty { SetupProgress(model: model) }

                HStack {
                    Text("Already made a wrapper with Windows Steam?").foregroundStyle(.secondary)
                    Button("Use Existing Wrapper…") { model.useExistingWrapper() }.buttonStyle(.link)
                }
                .font(.callout)
            }
            .padding(32)
            .frame(maxWidth: 720, alignment: .leading)
        }
    }

    var sikarugirState: CheckState {
        if let progress = model.installingSikarugir { return .needed(progress) }
        return model.sikarugir
    }

    var signInState: CheckState {
        switch model.steam {
        case .signedIn: return .ok("Signed in. Your games are ready to play.")
        case .waitingForSignIn: return .needed("Steam is open in a Windows-style window. It's the real Steam: sign in as usual. MacWin never sees your password.")
        case .closed: return .ok("Steam is closed. It opens and signs in when you play.")
        case .notSetUp: return .needed("Steam opens in a Windows-style window. It's the real Steam: sign in with your own account. MacWin never sees your password.")
        }
    }
}

struct StepRow<Action: View>: View {
    let number: Int
    let title: String
    let state: CheckState
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(circleColor.opacity(0.15)).frame(width: 30, height: 30)
                switch state {
                case .ok: Image(systemName: "checkmark").font(.callout.weight(.bold)).foregroundStyle(.green)
                    .transition(.scale.combined(with: .opacity))
                case .needed: Text("\(number)").font(.callout.weight(.bold)).foregroundStyle(.orange)
                case .checking: ProgressView().controlSize(.small)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            action()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        // A step turning done pops its checkmark in, rather than swapping it.
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.6), value: isOK)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isOK: Bool { if case .ok = state { return true } else { return false } }
    var circleColor: Color { isOK ? .green : .orange }
    var detail: String {
        switch state {
        case let .ok(s), let .needed(s): return s
        case .checking: return "Checking…"
        }
    }
}

struct SetupProgress: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.settingUp {
                ProgressView(value: Double(max(model.setupStep - 1, 0)), total: 6) {
                    Text(model.setupStep == 6 ? "Waiting for you to sign in to Steam…" : "Setting up Windows Steam…")
                        .font(.callout.weight(.medium))
                }
            }
            ForEach(Array(model.setupLines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(2).textSelection(.enabled)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardStyle(), in: RoundedRectangle(cornerRadius: 12))
    }
}
