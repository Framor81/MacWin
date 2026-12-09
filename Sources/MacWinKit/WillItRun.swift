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
    case untested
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
public func verdict(for game: StoreGame, profiles: [GameProfile], antiCheat: [Int: [String]]) -> Verdict {
    if game.hasMacVersion { return .macVersion }
    if let profile = profiles.first(where: { $0.steamAppIDs.contains { $0.1 == game.id } }) {
        switch profile.status?["rating"]?.string {
        case "works", "tweaks-required": return .works(tip: profile.notes.first)
        case "broken": return .doesntWork(note: profile.notes.first)
        default: break
        }
    }
    if let names = antiCheat[game.id] { return .antiCheat(names) }
    return .untested
}

/// Results that might be DLC: their name starts with another result's name, like "ELDEN RING Shadow of the Erdtree".
/// Only these need a second look, since the store search doesn't say what's a game and what's DLC.
public func possibleDLC(_ games: [StoreGame]) -> [StoreGame] {
    games.filter { game in games.contains { $0.id != game.id && game.name.lowercased().hasPrefix($0.name.lowercased() + " ") } }
}

public func appDetailsURL(_ appID: Int) -> URL {
    URL(string: "https://store.steampowered.com/api/appdetails?appids=\(appID)&filters=basic")!
}

/// "game", "dlc", "music"… from an app-details answer.
public func appType(_ data: Data) -> String? {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    return json.values.lazy.compactMap { (($0 as? [String: Any])?["data"] as? [String: Any])?["type"] as? String }.first
}
