import AppKit
import MacWinKit
import SwiftUI

struct AboutView: View {
    let model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("MacWin").font(.largeTitle.weight(.bold))
                        Text("Version \(MacWinKit.version) · Play the Windows Steam games you own on Apple Silicon.")
                            .foregroundStyle(.secondary)
                        Button("Check for Updates…") { model.checkForUpdates() }.controlSize(.small).padding(.top, 4)
                    }
                }

                Section(title: "Play only games you own", icon: "checkmark.shield.fill", color: .green) {
                    Text("""
                    MacWin is a launcher. It does not include, download or share any game, ROM, crack or way around \
                    copy protection. Every game runs through the official Windows Steam client, signed in with your own \
                    Steam account, and you must own each game on that account. MacWin does not change how Steam checks \
                    ownership, and it is not a way to play games you haven't bought.
                    """)
                }

                Section(title: "Privacy", icon: "lock.fill", color: .blue) {
                    Text("""
                    No accounts, analytics or telemetry. MacWin never sees your Steam password: you sign in in Steam's \
                    own window. MacWin itself only goes online to download Sikarugir's Wine engine from GitHub and \
                    Steam's installer from Valve during Setup, and to check GitHub when you click Check for Updates. \
                    Game artwork is read from Steam's cache on your Mac, and logs stay in ~/Library/Logs/MacWin.
                    """)
                }

                Section(title: "Credits", icon: "heart.fill", color: .pink) {
                    VStack(alignment: .leading, spacing: 6) {
                        Credit(name: "Sikarugir", detail: "the Wine wrapper and engine MacWin builds on", link: sikarugirReleases)
                        Credit(name: "Wine", detail: "runs Windows programs on macOS", link: "https://www.winehq.org")
                        Credit(name: "D3DMetal, DXMT and DXVK", detail: "translate Direct3D to Metal, shipped with Sikarugir", link: nil)
                        Credit(name: "Rosetta 2", detail: "Apple's translation for Intel code", link: nil)
                        Credit(name: "Made by Framor81", detail: "with contributions from the community", link: repoURL)
                    }
                }

                Section(title: "License and trademarks", icon: "doc.text.fill", color: .secondary) {
                    Text("""
                    MacWin is free and open source under the MIT License. Wine, Sikarugir and the graphics layers keep \
                    their own licenses. Steam is a trademark of Valve Corporation; game names and artwork belong to \
                    their owners. MacWin is not affiliated with or endorsed by Valve, Apple, Sikarugir or any game publisher.
                    """)
                    HStack(spacing: 16) {
                        Link("MIT License", destination: URL(string: repoURL + "/blob/main/LICENSE")!)
                        Link("Source code", destination: URL(string: repoURL)!)
                        Link("Report a result", destination: URL(string: reportURL)!)
                    }
                    .font(.callout)
                }
            }
            .padding(32)
            .frame(maxWidth: 720, alignment: .leading)
        }
    }
}

private struct Section<Content: View>: View {
    let title: String
    let icon: String
    let color: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.headline).foregroundStyle(color == .secondary ? .primary : color)
            content().font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardStyle(), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct Credit: View {
    let name: String
    let detail: String
    let link: String?

    var body: some View {
        HStack(spacing: 4) {
            if let link { Link(name, destination: URL(string: link)!).fontWeight(.medium) } else { Text(name).fontWeight(.medium) }
            Text("· \(detail)").foregroundStyle(.secondary)
        }
    }
}
