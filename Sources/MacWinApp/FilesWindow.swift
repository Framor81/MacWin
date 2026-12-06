import MacWinKit
import SwiftUI

/// Everything MacWin uses on this Mac, each with its size and a Show in Finder button.
/// Its own window, so it can be moved and resized; the list scrolls.
struct FilesWindow: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var places: [MacWinPlace] = []
    @State private var sizes: [URL: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("MacWin's files").font(.title2.weight(.semibold))
                Text("Everything MacWin uses on this Mac.").foregroundStyle(.secondary)
            }
            ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(places.enumerated()), id: \.element.url) { index, place in
                    if index > 0 { Divider() }
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(place.title).fontWeight(.medium)
                            Text(place.detail).font(.callout).foregroundStyle(.secondary)
                            Text(tildePaths(place.url.path)).font(.caption.monospaced()).foregroundStyle(.tertiary)
                                .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                        }
                        Spacer()
                        Text(sizes[place.url] ?? "…").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([place.url]) }
                    }
                    .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 14)
            .background(CardStyle(), in: RoundedRectangle(cornerRadius: 10))
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(minWidth: 560, idealWidth: 680, minHeight: 360, idealHeight: 560)
        .onAppear {
            let prefixID = model.prefixID, paths = model.paths
            DispatchQueue.global().async {
                let found = macwinPlaces(prefixID: prefixID, paths: paths, app: Bundle.main.bundleURL)
                DispatchQueue.main.async { places = found }
                for place in found {
                    // du counts real disk use; games can take a few seconds.
                    let kb = run(["/usr/bin/du", "-sk", place.url.path]).output.split(separator: "\t").first.flatMap { Double($0) } ?? 0
                    let text = ByteCountFormatter.string(fromByteCount: Int64(kb * 1024), countStyle: .file)
                    DispatchQueue.main.async { sizes[place.url] = text }
                }
            }
        }
    }
}
