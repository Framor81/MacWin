import SwiftUI

/// A list of checks as they run ("Check 3/7"), each with what it found. Repair and Diagnose use it.
struct Checklist: View {
    let steps: [CheckStep]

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

    @ViewBuilder func icon(_ state: CheckStep.State) -> some View {
        switch state {
        case .waiting: Image(systemName: "circle").foregroundStyle(.tertiary)
        case .checking: ProgressView().controlSize(.mini)
        case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .fixed: Image(systemName: "wrench.and.screwdriver.fill").foregroundStyle(.teal)
        case .problem: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .info: Image(systemName: "info.circle.fill").foregroundStyle(.blue)
        }
    }
}

/// One check in a Checklist.
struct CheckStep: Identifiable, Equatable {
    enum State { case waiting, checking, ok, fixed, problem, info }
    let id: Int
    let title: String
    var state: State = .waiting
    var detail = ""

    /// One step per case, in order. A check's raw value is its place in the list.
    static func make<C: NamedCheck>(_: C.Type) -> [CheckStep] { C.allCases.map { CheckStep(id: $0.rawValue, title: $0.title) } }
}

/// The checks of a Checklist, by name, so code can't put a result on the wrong line.
protocol NamedCheck: CaseIterable, RawRepresentable where RawValue == Int {
    var title: String { get }
}

enum RepairCheck: Int, NamedCheck {
    case rosetta, sikarugirFiles, windowsSteam, wineEngine, graphicsLayers, testedVersions, steamResponding
    var title: String {
        switch self {
        case .rosetta: return "Rosetta"
        case .sikarugirFiles: return "Sikarugir's files"
        case .windowsSteam: return "Windows Steam"
        case .wineEngine: return "Wine engine"
        case .graphicsLayers: return "Graphics layers"
        case .testedVersions: return "Tested versions"
        case .steamResponding: return "Steam responding"
        }
    }
}

enum DiagnoseCheck: Int, NamedCheck {
    case settings, graphicsFiles, gameFolder, wineEngine, start, graphicsInUse, staysOpen
    var title: String {
        switch self {
        case .settings: return "Game settings"
        case .graphicsFiles: return "Graphics files"
        case .gameFolder: return "Game folder"
        case .wineEngine: return "Wine engine"
        case .start: return "Start the game"
        case .graphicsInUse: return "Graphics in use"
        case .staysOpen: return "Stays open"
        }
    }
}
