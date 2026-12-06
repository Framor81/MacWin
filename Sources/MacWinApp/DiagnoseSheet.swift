import AppKit
import MacWinKit
import SwiftUI

/// Diagnose: checks a game step by step, starts it, and ends with a verdict to act on or share.
struct DiagnoseSheet: View {
    let model: AppModel
    let item: LibraryItem
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Diagnose \(item.profile.name)").font(.title2.weight(.semibold))
                Text("Checks the game's settings, files and Wine, then starts it and watches it for about 30 seconds. The game stays open afterwards.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            ScrollView { Checklist(steps: model.diagnosisSteps) }.frame(maxHeight: 360)
            if let verdict = model.diagnosisVerdict {
                Label(verdict, systemImage: model.diagnosisSteps.contains { $0.state == .problem } ? "lightbulb.fill" : "checkmark.seal.fill")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(CardStyle(), in: RoundedRectangle(cornerRadius: 10))
            }
            HStack {
                Button(copied ? "Copied" : "Copy for Discord") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.diagnosisText, forType: .string)
                    copied = true
                }
                .disabled(model.diagnosisText.isEmpty)
                .help("Copies the results, with personal details removed, to paste into Discord or a GitHub issue")
                Button("Report a Problem…") { model.reportProblem(item.profile) }.disabled(model.diagnosisText.isEmpty)
                Spacer()
                if model.diagnosisVerdict == nil { ProgressView().controlSize(.small) }
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 580)
    }
}
