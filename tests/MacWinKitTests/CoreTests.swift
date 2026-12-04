import Foundation
import Testing
@testable import MacWinKit

@Suite struct JSONTests {
    @Test func keepsKeyOrderAndDumpsLikePython() throws {
        let value = try JSONValue.parse(Data(#"{"b": 1, "a": [true, null, "é\n"], "c": {}}"#.utf8))
        #expect(value.objectPairs!.map(\.0) == ["b", "a", "c"])
        #expect(value.dumps() == "{\n  \"a\": [\n    true,\n    null,\n    \"\\u00e9\\n\"\n  ],\n  \"b\": 1,\n  \"c\": {}\n}")
        #expect(value.dumps(sortKeys: false).hasPrefix("{\n  \"b\": 1"))
    }

    @Test func shellQuoteMatchesShlex() {
        #expect(shellQuote("/usr/bin/wine") == "/usr/bin/wine")
        #expect(shellQuote("") == "''")
        #expect(shellQuote("Program Files (x86)") == "'Program Files (x86)'")
        #expect(shellQuote("it's") == "'it'\"'\"'s'")
    }
}

@Suite struct ACFTests {
    @Test func parsesNestedObject() throws {
        #expect(try parseACF(acf(250900, "Isaac"))["AppState"]?["appid"]?.string == "250900")
    }

    @Test func loadsAppManifest() throws {
        let temp = TempDir()
        let manifest = try loadAppManifest(temp.write("appmanifest_250900.acf", acf(250900, "The Binding of Isaac Rebirth")))
        #expect(manifest.appID == 250900)
        #expect(manifest.installDir == "The Binding of Isaac Rebirth")
    }
}

@Suite struct ProfileTests {
    let valid = #"{"id": "sample", "name": "Sample Game", "steam_app_ids": {"game": 123}, "platform_status": {"native_macos": false, "listed_windows_requirement": "Windows 10"}, "compatibility": {"preferred_backend": "wine", "graphics": ["dxvk"]}, "risk_notes": ["Needs testing."]}"#

    func load(_ json: String) throws -> GameProfile {
        let temp = TempDir()
        return try loadProfileFile(temp.write("sample.json", json))
    }

    func withFix(_ fix: String) -> String { String(valid.dropLast()) + #", "fixes": [\#(fix)]}"# }

    @Test func loadsProfileFile() throws {
        let profile = try load(valid)
        #expect(profile.id == "sample")
        #expect(profile.primaryAppID == 123)
        #expect(profile.graphics == [.string("dxvk")])
    }

    @Test func loadsDirectoryAndReportsValidIDs() throws {
        let temp = TempDir()
        temp.write("sample.json", valid)
        #expect(try loadProfiles(from: temp.url).map(\.id) == ["sample"])
    }

    @Test func invalidProfilesAreRejected() {
        #expect(throws: MacWinError.self) { try load(valid.replacingOccurrences(of: #"{"game": 123}"#, with: "{}")) }
        #expect(throws: MacWinError.self) { try load(valid.replacingOccurrences(of: #""graphics": ["dxvk"]"#, with: #""graphics": 1"#)) }
    }

    @Test(arguments: [
        (#"{"id": "x", "title": "X", "type": "run-script"}"#, "unknown type 'run-script'"),
        (#"{"id": "x", "title": "X", "type": "ini-set", "file": "{game}/a.ini"}"#, "needs 'key'"),
        (#"{"id": "x", "title": "X", "type": "ini-set", "file": "{home}/a.ini", "key": "k", "value": "v"}"#, "unknown placeholder {home}"),
        (#"{"id": "x", "title": "X", "type": "ini-set", "file": "a/{documents}/a.ini", "key": "k", "value": "v"}"#, "must start the path"),
    ])
    func invalidFixesAreRejected(fix: String, message: String) {
        do {
            _ = try load(withFix(fix))
            Issue.record("expected an error containing \(message)")
        } catch {
            #expect("\(error)".contains(message))
        }
    }

    static let lethal = """
    {
      "id": "lethal-company",
      "name": "Lethal Company",
      "steam_app_ids": { "game": 1966720 },
      "platform_status": { "native_macos": false, "listed_windows_requirement": "Windows 10 64-bit" },
      "compatibility": { "preferred_backend": "sikarugir", "graphics": ["d3dmetal"] },
      "status": { "rating": "experimental", "tested_on": "2026-12-03", "hardware": "Apple M4" },
      "launch": {
        "default_executable": "Lethal Company.exe",
        "renderer": "d3dmetal"
      }
    }
    """

    @Test(arguments: [
        ("\"name\": \"Lethal Company\",", "\"name\": \"Lethal Company\"", "add a comma at the end of line 3"),
        ("\"renderer\": \"d3dmetal\"", "\"renderer\": \"d3dmetal\",", "remove the comma at the end of line 10"),
        ("\"name\"", "“name”", "curly quotes"),
        ("1966720", "\"1966720\"", "plain number without quotes"),
        ("\"experimental\"", "\"Works\"", "in lowercase"),
        ("\"renderer\":", "\"renderr\":", "unknown launch setting 'renderr'"),
        ("2026-12-03", "12/3/2026", "year-month-day"),
        ("Lethal Company.exe", "Lethal Company", "should end in .exe"),
    ])
    func beginnerMistakesGetPlainFixes(find: String, replace: String, message: String) {
        do {
            _ = try load(Self.lethal.replacingOccurrences(of: find, with: replace))
            Issue.record("expected an error containing \(message)")
        } catch {
            #expect("\(error)".contains(message))
        }
    }

    @Test func yourProfilesMergeWithBuiltInOnes() {
        let builtIn = TempDir(), user = TempDir()
        builtIn.write("sample.json", valid)
        user.write("mine.json", valid.replacingOccurrences(of: #""id": "sample""#, with: #""id": "mine""#))
        user.write("override.json", valid.replacingOccurrences(of: "Sample Game", with: "Sample Game, my settings"))
        user.write("broken.json", "{ \"id\": \"oops\", ")
        let all = loadAllProfiles(builtIn: builtIn.url, user: user.url)
        #expect(all.profiles.map(\.id) == ["mine", "sample"])
        #expect(all.profiles.first { $0.id == "sample" }?.name == "Sample Game, my settings")
        #expect(all.problems.map(\.file) == ["broken.json"])
        #expect(all.problems[0].message.contains("ends too early"))
    }

    @Test func shippedProfilesAreValidAndRated() throws {
        let profiles = try loadProfiles(from: shippedProfiles)
        #expect(Set(profiles.map(\.id)).isSuperset(of: ["repentance", "meccha-chameleon"]))
        #expect(profiles.allSatisfy { $0.status?["rating"]?.string?.isEmpty == false })
    }
}

@Suite struct PrefixTests {
    @Test func missingPrefixStatus() throws {
        let status = try prefixStatus("steam-main", TempDir().paths)
        #expect(!status.exists && !status.ready)
    }

    @Test func createWritesMetadataAndAttachPointsAtWrapper() throws {
        let temp = TempDir()
        let record = try createPrefix("steam-main", temp.paths)
        #expect((record.path / "macwin-prefix.json").exists)
        let wrapper = temp.mkdir("MacWin.app")
        temp.write("MacWin.app/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam/steam.exe")
        let attached = try attachSikarugirWrapper("steam-main", wrapper: wrapper, temp.paths)
        #expect(attached.runnerID == "sikarugir")
        let reread = try #require(try readPrefixRecord(record.path))
        #expect(reread.wrapperPath?.path == wrapper.path && reread.wrapperPrefixPath?.path == attached.wrapperPrefixPath?.path)
        #expect(try prefixStatus("steam-main", temp.paths).ready)
        #expect(formatPrefixList(try listPrefixRecords(temp.paths)).contains("Windows Steam: found"))
    }

    @Test func readsRecordsWrittenByPython() throws {
        let temp = TempDir()
        temp.write("Library/Application Support/MacWin/prefixes/steam-main/macwin-prefix.json",
                   #"{"created_at": "2026-12-03T00:00:00+00:00", "id": "steam-main", "path": "/p", "purpose": "windows-steam-prefix", "runner_id": "sikarugir", "wrapper_path": "/W.app", "wrapper_prefix_path": "/W.app/Contents/SharedSupport/prefix"}"#)
        let record = try #require(try readPrefixRecord(prefixPath("steam-main", temp.paths)))
        #expect(record.wrapperPath?.path == "/W.app")
        #expect(record.effectivePath.path == "/W.app/Contents/SharedSupport/prefix")
    }

    @Test(arguments: ["", "Steam", "../x", "-a", "a-", "a--b"])
    func unsafePrefixIDsAreRejected(id: String) {
        #expect(throws: MacWinError.self) { try validatePrefixID(id) }
    }
}

@Suite struct SteamLibraryTests {
    @Test func appStatusReadsManifestAndInstallDir() throws {
        let temp = TempDir()
        temp.write("drive_c/Program Files (x86)/Steam/steamapps/appmanifest_250900.acf", acf(250900, "Isaac", name: "Isaac"))
        let status = try appStatus(prefix: temp.url, appID: 250900)
        #expect(status.installed)
        #expect(status.installDir?.lastPathComponent == "Isaac")
        #expect(!(try appStatus(prefix: temp.url, appID: 1).installed))
        let text = try formatSteamApps(prefixID: "steam-main", prefix: temp.url, profiles: [profile(ids: [("base_game", 250900), ("dlc", 2)])])
        #expect(text.contains("base_game (250900): installed\n  Name: Isaac"))
        #expect(text.contains("dlc (2): missing"))
    }
}

@Suite struct LibraryTests {
    @Test func installedGamesSkipSteamRuntime() {
        let temp = TempDir()
        temp.write("drive_c/Program Files (x86)/Steam/steamapps/appmanifest_250900.acf", acf(250900, "Isaac", name: "Isaac"))
        temp.write("drive_c/Program Files (x86)/Steam/steamapps/appmanifest_228980.acf", acf(228980, "Redist", name: "Redist"))
        #expect(installedGames(prefix: temp.url).map(\.appID) == [250900])
    }

    @Test func artworkIsFoundInSteamsLocalCache() {
        let temp = TempDir()
        let cache = "drive_c/Program Files (x86)/Steam/appcache/librarycache"
        let cover = temp.write("\(cache)/4704690/ac3c/library_capsule.jpg")
        let hero = temp.write("\(cache)/250900/library_hero.jpg")
        #expect(artwork(prefix: temp.url, appID: 4704690, .cover)?.path == cover.path)
        #expect(artwork(prefix: temp.url, appID: 250900, .hero)?.path == hero.path)
        #expect(artwork(prefix: temp.url, appID: 250900, .logo) == nil)
    }

    @Test func untestedGamesLaunchThroughSteam() throws {
        let game = untestedProfile(appID: 620, name: "")
        #expect(game.name == "App 620" && game.primaryAppID == 620 && game.defaultExecutable == nil && game.steamRequired)
    }
}

@Suite struct DiagnoseTests {
    let d3dmetal = #"""
    0024:trace:loaddll:build_module Loaded L"C:\\windows\\system32\\d3d12.dll" at 00006FFFFB660000: builtin
    0024:trace:loaddll:build_module Loaded L"C:\\windows\\system32\\dxgi.dll" at 00006FFFFD690000: builtin
    0024:trace:loaddll:build_module Loaded L"C:\\windows\\system32\\XINPUT1_4.dll" at 00006FFFFA360000: builtin
    [D3DMetal:LOG:3336B4][EncodeDispatch_block_invoke:2277] Unsupported API
    """#

    @Test func d3dmetalActive() {
        let diagnosis = analyzeLog(d3dmetal, renderer: "d3dmetal")
        #expect(Set(diagnosis.loaded.keys) == ["d3d12", "dxgi"])
        #expect(diagnosis.loaded["d3d12"]!.contains(#"C:\windows\system32\d3d12.dll"#))
        #expect(diagnosis.verdict == "D3DMetal loaded and is rendering.")
        let text = formatDiagnosis("MECCHA", diagnosis, log: nil)
        #expect(text.contains("Fell back to wined3d: no") && text.contains("  d3d12      builtin"))
    }

    @Test func wined3dFallbackIsFlagged() {
        let diagnosis = analyzeLog(#"Loaded L"C:\\windows\\system32\\wined3d.dll" at 0: builtin"#, renderer: "d3dmetal")
        #expect(diagnosis.wined3dFallback && !diagnosis.d3dmetalActive)
        #expect(diagnosis.verdict.contains("wined3d"))
        #expect(analyzeLog("nothing", renderer: nil).verdict.contains("No Direct3D DLLs loaded"))
    }

    @Test func doctorFormats() {
        let diagnostics = [Diagnostic(name: "macOS", status: "info", detail: "15.0")]
        #expect(formatDiagnostics(diagnostics) == "System doctor\n=============\nmacOS: info (15.0)")
        #expect(diagnosticsJSON(diagnostics).contains("\"detail\": \"15.0\""))
    }
}
