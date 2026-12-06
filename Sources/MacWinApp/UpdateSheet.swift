import MacWinKit
import SwiftUI

enum UpdateState: Equatable {
    case checking
    case upToDate
    case available(AppRelease)
    case installing(String)
    case failed(String)
}

/// Check for Updates: shows what's new and installs it in place. Settings, profiles and Steam stay.
struct UpdateSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title3.weight(.semibold))
                    Text("You have MacWin \(MacWinKit.version).").foregroundStyle(.secondary)
                }
            }
            switch model.update {
            case .checking:
                HStack { ProgressView().controlSize(.small); Text("Checking GitHub…").foregroundStyle(.secondary) }
            case .upToDate:
                Text("You're on the latest version.").foregroundStyle(.secondary)
            case let .available(release):
                ScrollView {
                    Text((try? AttributedString(markdown: readableNotes(release.notes), options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                         ?? AttributedString(release.notes))
                        .font(.callout).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
                .frame(height: 180)
                .padding(10)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
                Text("Your settings, games and Windows Steam stay as they are. The old version goes to the Trash.")
                    .font(.callout).foregroundStyle(.secondary)
            case let .installing(progress):
                HStack { ProgressView().controlSize(.small); Text(progress).foregroundStyle(.secondary) }
            case let .failed(message):
                Text(message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if case let .available(release) = model.update {
                    Button("View on GitHub") { NSWorkspace.shared.open(release.page) }.buttonStyle(.link)
                } else if case .failed = model.update {
                    Button("Open Releases on GitHub") { model.open(repoURL + "/releases/latest") }.buttonStyle(.link)
                }
                Spacer()
                switch model.update {
                case let .available(release):
                    Button("Later") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Install and Relaunch") { model.installUpdate(release) }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                case .installing:
                    EmptyView()
                default:
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24)
        .frame(width: 480)
        .interactiveDismissDisabled({ if case .installing = model.update { return true } else { return false } }())
    }

    /// Release notes are Markdown; drop the "# MacWin x.y.z" heading (the sheet's title says it), bold the subheadings, show bullets as "•".
    func readableNotes(_ notes: String) -> String {
        notes.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasPrefix("# ") }
            .map { line -> String in
                if line.hasPrefix("## ") { return "**" + line.dropFirst(3) + "**" }
                return line.hasPrefix("- ") ? "• " + line.dropFirst(2) : String(line)
            }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var title: String {
        switch model.update {
        case let .available(release): return "MacWin \(release.version) is available"
        case .upToDate: return "MacWin is up to date"
        case .installing: return "Updating MacWin"
        case .failed: return "Couldn't update"
        case .checking: return "Checking for updates"
        }
    }
}
