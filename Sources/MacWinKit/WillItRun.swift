import Foundation

/// "Will it run?": check a Steam game before buying it, from Steam's store search,
/// MacWin's tested profiles and AreWeAntiCheatYet's list of games with anti-cheat (MIT licensed).

public struct StoreGame: Equatable, Identifiable {
    public let id: Int  // Steam app ID
    public let name: String
    public let hasMacVersion: Bool
    public let image: URL?
    public var storeURL: URL { URL(string: "https://store.steampowered.com/app/\(id)/")! }

    public init(id: Int, name: String, hasMacVersion: Bool, image: URL?) {
        self.id = id
        self.name = name
        self.hasMacVersion = hasMacVersion
        self.image = image
    }
}

public enum Verdict: Equatable {
    case macVersion                 // runs natively: use the Mac Steam app
    case works(tip: String?)        // tested in MacWin
    case doesntWork(note: String?)  // tested, and it doesn't run
    case antiCheat([String])        // ships anti-cheat: almost never runs
    case untested(Outlook?)         // not tested; the outlook guesses from the store details, when they loaded
}

/// For an untested game: a guess at its chances, and the reasons, from what its store page says.
public struct Outlook: Equatable {
    public enum Chance: Equatable { case good, fair, poor }
    public let chance: Chance
    public let reasons: [String]
}

/// What the Steam store says about a game that matters for running it in MacWin.
public struct GameDetails: Equatable {
    public var type: String          // "game", "dlc", "music", "demo"…
    public var isFree: Bool
    public var singlePlayer: Bool
    public var onlinePvP: Bool
    public var launcher: String?     // another company's launcher the game needs, such as "the EA app"
    public var directX: Int?
    public var antiCheat: [String]   // named on the store page, for games not on AreWeAntiCheatYet's list

    public init(type: String, isFree: Bool = false, singlePlayer: Bool = false, onlinePvP: Bool = false, launcher: String? = nil,
                directX: Int? = nil, antiCheat: [String] = []) {
        self.type = type
        self.isFree = isFree
        self.singlePlayer = singlePlayer
        self.onlinePvP = onlinePvP
        self.launcher = launcher
        self.directX = directX
        self.antiCheat = antiCheat
    }
}

public let storeSearchURL = "https://store.steampowered.com/api/storesearch/"
public let antiCheatListURL = URL(string: "https://raw.githubusercontent.com/AreWeAntiCheatYet/AreWeAntiCheatYet/master/games.json")!

/// The store search request for what someone typed. A pasted store link becomes an app-details request instead.
public func storeRequest(for query: String) -> URL? {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }
    if let appID = steamAppID(inLink: text) {
        return URL(string: "https://store.steampowered.com/api/appdetails?appids=\(appID)&filters=basic,platforms")
    }
    var url = URLComponents(string: storeSearchURL)!
    url.queryItems = [URLQueryItem(name: "term", value: text), URLQueryItem(name: "l", value: "english"), URLQueryItem(name: "cc", value: "us")]
    return url.url
}

/// 1966720 from "https://store.steampowered.com/app/1966720/Lethal_Company/".
public func steamAppID(inLink text: String) -> Int? {
    guard let range = text.range(of: #"store\.steampowered\.com/app/(\d+)"#, options: .regularExpression) else { return nil }
    return Int(text[range].split(separator: "/").last ?? "")
}

/// Games from a store search answer, or from an app-details answer for a pasted link.
public func parseStoreAnswer(_ data: Data) -> [StoreGame] {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
    if let items = json["items"] as? [[String: Any]] {
        return items.compactMap { item in
            guard (item["type"] as? String ?? "app") == "app", let id = item["id"] as? Int, let name = item["name"] as? String else { return nil }
            let mac = (item["platforms"] as? [String: Any])?["mac"] as? Bool ?? false
            return StoreGame(id: id, name: name, hasMacVersion: mac, image: (item["tiny_image"] as? String).flatMap(URL.init(string:)))
        }
    }
    // appdetails: {"1966720": {"success": true, "data": {...}}}
    return json.values.compactMap { value in
        guard let entry = value as? [String: Any], entry["success"] as? Bool == true, let game = entry["data"] as? [String: Any],
              let id = game["steam_appid"] as? Int, let name = game["name"] as? String else { return nil }
        let mac = (game["platforms"] as? [String: Any])?["mac"] as? Bool ?? false
        return StoreGame(id: id, name: name, hasMacVersion: mac, image: (game["capsule_imagev5"] as? String).flatMap(URL.init(string:)))
    }
}

/// Steam app ID → anti-cheat names, from AreWeAntiCheatYet's games.json.
public func parseAntiCheatList(_ data: Data) -> [Int: [String]] {
    guard let games = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [:] }
    var list: [Int: [String]] = [:]
    for game in games {
        guard let steam = (game["storeIds"] as? [String: Any])?["steam"], let id = Int("\(steam)"),
              let names = game["anticheats"] as? [String], !names.isEmpty else { continue }
        list[id] = names
    }
    return list
}

/// What MacWin can say about a game before you buy it. A tested profile wins over the anti-cheat list,
/// since some games only use anti-cheat online.
public func verdict(for game: StoreGame, profiles: [GameProfile], antiCheat: [Int: [String]], details: GameDetails? = nil) -> Verdict {
    if game.hasMacVersion { return .macVersion }
    if let profile = profiles.first(where: { $0.steamAppIDs.contains { $0.1 == game.id } }) {
        switch profile.status?["rating"]?.string {
        case "works", "tweaks-required": return .works(tip: profile.notes.first)
        case "broken": return .doesntWork(note: profile.notes.first)
        default: break
        }
    }
    if let names = antiCheat[game.id] { return .antiCheat(names) }
    if let named = details?.antiCheat, !named.isEmpty { return .antiCheat(named) }
    return .untested(details.map(outlook))
}

/// A guess for an untested game. Single-player games with no extra launcher run most often; games that need
/// another company's launcher rarely do; online PvP games often carry anti-cheat not yet on the list.
public func outlook(_ game: GameDetails) -> Outlook {
    var reasons: [String] = []
    var chance = Outlook.Chance.fair
    if let launcher = game.launcher {
        chance = .poor
        reasons.append("Needs \(launcher) too, and other launchers rarely run under Wine.")
    } else if game.onlinePvP && game.isFree {
        chance = .poor
        reasons.append("Free online PvP games nearly always use anti-cheat.")
    } else if game.onlinePvP {
        reasons.append(game.singlePlayer ? "Online PvP often brings anti-cheat; single-player has a better chance."
                                         : "Online PvP games often use anti-cheat that isn't on the list yet.")
    } else if game.singlePlayer {
        chance = .good
        reasons.append("Single-player games like this run most often.")
    }
    switch game.directX {
    case let version? where version >= 12: reasons.append("Uses DirectX 12, which MacWin's D3DMetal supports.")
    case let version? where version >= 9: reasons.append("Uses DirectX \(version), which runs well under Wine.")
    default: break
    }
    if game.isFree && chance != .poor { reasons.append("It's free, so trying it costs nothing.") }
    return Outlook(chance: chance, reasons: reasons)
}

/// Store details for one game; the store's search can't say what's DLC or a soundtrack.
public func gameDetailsURL(_ appID: Int) -> URL {
    URL(string: "https://store.steampowered.com/api/appdetails?appids=\(appID)&filters=basic,categories&l=english")!
}

public func parseGameDetails(_ data: Data) -> GameDetails? {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let game = json.values.lazy.compactMap({ ($0 as? [String: Any])?["data"] as? [String: Any] }).first,
          let type = game["type"] as? String else { return nil }
    let categories = Set((game["categories"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? Int })
    func string(_ key: String) -> String { game[key] as? String ?? "" }
    let minimum = (game["pc_requirements"] as? [String: Any])?["minimum"] as? String ?? ""
    // DRM and account notices name required launchers; the legal notice is mostly copyright lines, which name
    // publishers like Ubisoft on games that need no launcher, so only an account requirement counts there.
    let notices = string("drm_notice") + " " + string("ext_user_account_notice")
    let legal = string("legal_notice")
    let requirements = notices + " " + legal + " " + minimum
    let text = requirements + " " + string("detailed_description")
    // Anti-cheat the store page names. Words that are also ordinary words (a vanguard, a javelin) count only
    // next to "anti-cheat". Secure Boot or TPM in the requirements means kernel anti-cheat.
    var named: [String] = []
    func note(_ pattern: String, in source: String, _ name: String) {
        if source.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil, !named.contains(name) { named.append(name) }
    }
    note(#"easy ?anti-?cheat"#, in: text, "Easy Anti-Cheat")
    note(#"battleye"#, in: text, "BattlEye")
    note(#"riot vanguard|vanguard anti-?cheat"#, in: text, "Vanguard")
    note(#"javelin anti-?cheat"#, in: text, "Javelin anti-cheat")
    note(#"ricochet anti-?cheat"#, in: text, "Ricochet")
    note(#"nprotect|gameguard"#, in: text, "nProtect GameGuard")
    note(#"secure boot"#, in: requirements, "kernel anti-cheat (it needs Secure Boot)")
    note(#"tpm ?2"#, in: requirements, "kernel anti-cheat (it needs TPM 2.0)")
    func mentions(_ pattern: String, in source: String) -> Bool {
        source.range(of: #"\b"# + pattern + #"\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
    let launchers = [("EA app", "the EA app"), ("Ubisoft", "Ubisoft Connect"), ("Rockstar", "the Rockstar Games Launcher"),
                     (#"Battle\.net"#, "Battle.net")]
    let launcher = launchers.first { mentions($0.0, in: notices) }?.1 ?? (mentions("EA Account", in: legal) ? "the EA app" : nil)
    let plain = minimum.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
    var directX: Int?
    if let range = plain.range(of: #"DirectX\D{0,12}?(\d+)"#, options: .regularExpression) {
        directX = Int(plain[range].components(separatedBy: CharacterSet.decimalDigits.inverted).first { !$0.isEmpty } ?? "")
    }
    return GameDetails(type: type, isFree: game["is_free"] as? Bool ?? false,
                       singlePlayer: categories.contains(2), onlinePvP: categories.contains(36) || categories.contains(49),
                       launcher: launcher, directX: directX, antiCheat: named)
}
