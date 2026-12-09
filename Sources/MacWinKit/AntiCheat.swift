import Foundation

/// The anti-cheat a game ships with, found by its files, such as "Easy Anti-Cheat".
/// Anti-cheat like this doesn't run under Wine on a Mac, so these games almost never start.
/// MacWin says so up front rather than letting people try and wonder. It looks four folders deep, far enough for Unreal games' Game/Binaries/Win64.
public func detectAntiCheat(in dir: URL) -> String? {
    let signs: [(String, [String])] = [
        ("Easy Anti-Cheat", ["easyanticheat", "easyanticheat_eos_setup.exe", "easyanticheat_setup.exe", "start_protected_game.exe"]),
        ("BattlEye", ["battleye", "beservice.exe", "beservice_x64.exe"]),
        ("nProtect GameGuard", ["gameguard"]),
        ("XIGNCODE3", ["xigncode"]),
    ]
    var folders = [(dir, 0)]
    while let (folder, depth) = folders.popLast() {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] {
            let lower = name.lowercased()
            if let found = signs.first(where: { $0.1.contains(lower) }) { return found.0 }
            let url = folder / name
            if depth < 3, url.isDirectory { folders.append((url, depth + 1)) }
        }
    }
    return nil
}
