// Fills the App Store page of ClamStop Lite through the App Store Connect API: subtitle and
// privacy policy URL, description, keywords, promotional text and support URL in every language
// of docs/app-store-metadata.md, the screenshots, the version string, copyright, manual release
// and the build. It never submits for review (the person does, in App Store Connect).
// Idempotent: run it again after a change; the screenshots of each language are replaced.
//
// Usage: swift scripts/appstore-metadata.swift --metadata docs/app-store-metadata.md
//            --version 1.0.0 [--build 81] [--screenshots <folder>/<lang>/*.png] [--dry-run]
// Environment (not with --dry-run): APPSTORE_API_KEY_P8_BASE64, APPSTORE_API_KEY_ID,
// APPSTORE_API_ISSUER_ID: a team key with the App Manager role.

import CryptoKit
import Foundation

let bundleID = "io.github.chanoj.clamstop.appstore"
let site = "https://chanoj.github.io/ClamStop/"
let copyright = "2026 MACH 73"
/// Headings of docs/app-store-metadata.md, App Store Connect locales, folders of the screenshots
/// (scripts/screenshots.sh) and of the website.
let languages: [(heading: String, locale: String, folder: String, sitePath: String)] = [
    ("English (U.S.)", "en-US", "en", ""),
    ("French", "fr-FR", "fr", "fr/"),
    ("German", "de-DE", "de", "de/"),
    ("Spanish (Spain)", "es-ES", "es", "es/"),
    ("Japanese", "ja", "ja", "ja/"),
    ("Chinese (Simplified)", "zh-Hans", "zh-Hans", "zh-Hans/"),
]
/// Order on the product page.
let screenshotOrder = ["general", "journal", "rules", "awake", "safety", "welcome-1"]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func log(_ message: String) {
    FileHandle.standardError.write(Data("==> \(message)\n".utf8))
}

// MARK: Arguments and metadata

var options: [String: String] = [:]
var dryRun = false
do {
    var arguments = Array(CommandLine.arguments.dropFirst())
    while let first = arguments.first {
        arguments.removeFirst()
        if first == "--dry-run" { dryRun = true; continue }
        guard first.hasPrefix("--"), let value = arguments.first else { fail("unexpected \(first)") }
        arguments.removeFirst()
        options[String(first.dropFirst(2))] = value
    }
}
if let build = options["build"], build.isEmpty || !build.allSatisfy(\.isNumber) { fail("--build takes a number") }
guard let metadataPath = options["metadata"], let version = options["version"] else {
    fail("usage: appstore-metadata.swift --metadata <file> --version <x.y.z> [--build <n>] [--screenshots <folder>] [--dry-run]")
}

struct Texts {
    var subtitle = "", promotionalText = "", keywords = "", description = ""
}

/// Reads the sections of the metadata file: "Subtitle: `…`", "Promotional text: `…`",
/// "Keywords: `…`" and the first ```text block (the description).
func readMetadata(_ path: String) -> [String: Texts] {
    guard let content = try? String(contentsOfFile: path, encoding: .utf8) else { fail("cannot read \(path)") }
    var result: [String: Texts] = [:]
    var heading: String?
    var inBlock = false
    var block: [String] = []
    func inline(_ line: String, _ label: String) -> String? {
        guard line.hasPrefix(label + ": `"), line.hasSuffix("`") else { return nil }
        return String(line.dropFirst(label.count + 3).dropLast())
    }
    for line in content.components(separatedBy: "\n") {
        if inBlock {
            if line == "```" {
                inBlock = false
                if let heading, result[heading]?.description.isEmpty == true {
                    result[heading]?.description = block.joined(separator: "\n")
                }
                block = []
            } else {
                block.append(line)
            }
            continue
        }
        if line.hasPrefix("## ") {
            heading = String(line.dropFirst(3))
            result[heading!] = Texts()
        } else if let heading {
            if line == "```text" { inBlock = true }
            else if let value = inline(line, "Subtitle") { result[heading]?.subtitle = value }
            else if let value = inline(line, "Promotional text") { result[heading]?.promotionalText = value }
            else if let value = inline(line, "Keywords") { result[heading]?.keywords = value }
        }
    }
    return result
}

let metadata = readMetadata(metadataPath)
for language in languages {
    guard let texts = metadata[language.heading] else { fail("no section \"## \(language.heading)\"") }
    guard !texts.subtitle.isEmpty, !texts.promotionalText.isEmpty, !texts.keywords.isEmpty,
          !texts.description.isEmpty else { fail("\(language.heading): a text is missing") }
    // App Store Connect limits.
    guard texts.subtitle.count <= 30 else { fail("\(language.heading): subtitle over 30 characters") }
    guard texts.promotionalText.count <= 170 else { fail("\(language.heading): promotional text over 170 characters") }
    guard texts.keywords.utf8.count <= 100 else { fail("\(language.heading): keywords over 100 bytes") }
    guard texts.description.count <= 4000 else { fail("\(language.heading): description over 4000 characters") }
}

/// The screenshots of each language, in page order.
func screenshots(_ folder: String?, _ language: String) -> [URL] {
    guard let folder else { return [] }
    let directory = URL(fileURLWithPath: folder).appendingPathComponent(language)
    let files = screenshotOrder.map { directory.appendingPathComponent("\($0)-light.png") }
    for file in files where !FileManager.default.fileExists(atPath: file.path) { fail("missing \(file.path)") }
    return files
}

if dryRun {
    for language in languages {
        let texts = metadata[language.heading]!
        print("\(language.locale): subtitle \(texts.subtitle.count) characters, promotional text "
              + "\(texts.promotionalText.count), keywords \(texts.keywords.utf8.count) bytes, description "
              + "\(texts.description.count), screenshots \(screenshots(options["screenshots"], language.folder).count), "
              + "privacy \(site)\(language.sitePath)privacy/, support \(site)\(language.sitePath)help/")
    }
    print("version \(version), build \(options["build"] ?? "not changed"), copyright \(copyright), manual release")
    exit(0)
}

// MARK: API

let environment = ProcessInfo.processInfo.environment
guard let keyBase64 = environment["APPSTORE_API_KEY_P8_BASE64"], let keyID = environment["APPSTORE_API_KEY_ID"],
      let issuer = environment["APPSTORE_API_ISSUER_ID"], !keyID.isEmpty, !issuer.isEmpty,
      let keyData = Data(base64Encoded: keyBase64, options: .ignoreUnknownCharacters),
      let pem = String(data: keyData, encoding: .utf8),
      let privateKey = try? P256.Signing.PrivateKey(pemRepresentation: pem) else {
    fail("set APPSTORE_API_KEY_P8_BASE64, APPSTORE_API_KEY_ID and APPSTORE_API_ISSUER_ID (an App Manager key)")
}

func base64URL(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

/// A token for 15 minutes; a new one for each request keeps long uploads valid.
func token() -> String {
    let header = #"{"alg":"ES256","kid":"\#(keyID)","typ":"JWT"}"#
    let now = Int(Date().timeIntervalSince1970)
    let payload = #"{"iss":"\#(issuer)","iat":\#(now),"exp":\#(now + 900),"aud":"appstoreconnect-v1"}"#
    let input = base64URL(Data(header.utf8)) + "." + base64URL(Data(payload.utf8))
    guard let signature = try? privateKey.signature(for: Data(input.utf8)) else { fail("cannot sign the token") }
    return input + "." + base64URL(signature.rawRepresentation)
}

typealias JSON = [String: Any]

/// One request, retried on network errors and 5xx answers. Fails on any other error, with
/// Apple's message.
@discardableResult
func request(_ method: String, _ path: String, _ body: JSON? = nil) -> JSON {
    let url = path.hasPrefix("https://") ? URL(string: path)! : URL(string: "https://api.appstoreconnect.apple.com" + path)!
    for attempt in 1...4 {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token())", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try! JSONSerialization.data(withJSONObject: body)
        }
        let (data, status) = send(request)
        if let status, status < 300 {
            return (data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? JSON) ?? [:]
        }
        if status == nil || status! >= 500, attempt < 4 {
            Thread.sleep(forTimeInterval: Double(attempt * 5))
            continue
        }
        fail("\(method) \(path): HTTP \(status ?? 0) \(data.map { String(decoding: $0, as: UTF8.self) } ?? "")")
    }
    fail("\(method) \(path): no answer")
}

func send(_ request: URLRequest) -> (Data?, Int?) {
    let done = DispatchSemaphore(value: 0)
    var result: (Data?, Int?) = (nil, nil)
    URLSession.shared.dataTask(with: request) { data, response, _ in
        result = (data, (response as? HTTPURLResponse)?.statusCode)
        done.signal()
    }.resume()
    done.wait()
    return result
}

func data(_ json: JSON) -> [JSON] { json["data"] as? [JSON] ?? [] }
func attributes(_ item: JSON) -> JSON { item["attributes"] as? JSON ?? [:] }
func id(_ item: JSON) -> String { item["id"] as? String ?? "" }

func resource(_ type: String, _ id: String? = nil, _ attributes: JSON, _ relationships: JSON? = nil) -> JSON {
    var data: JSON = ["type": type, "attributes": attributes]
    if let id { data["id"] = id }
    if let relationships { data["relationships"] = relationships }
    return ["data": data]
}

func relation(_ name: String, _ type: String, _ id: String) -> JSON {
    [name: ["data": ["type": type, "id": id]]]
}

/// The states in which App Store Connect lets a version or app information be edited.
let editable: Set<String> = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED",
                             "INVALID_BINARY", "WAITING_FOR_REVIEW"]

// MARK: App, app information, version

let encodedBundleID = bundleID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
guard let app = data(request("GET", "/v1/apps?filter[bundleId]=\(encodedBundleID)")).first else {
    fail("no app with bundle ID \(bundleID)")
}
let appID = id(app)
log("App \(attributes(app)["name"] ?? "") (\(appID))")

let appInfos = data(request("GET", "/v1/apps/\(appID)/appInfos"))
guard let appInfo = appInfos.first(where: { editable.contains(attributes($0)["state"] as? String ?? "") })
        ?? appInfos.first(where: { editable.contains(attributes($0)["appStoreState"] as? String ?? "") }) else {
    fail("no editable app information (states: \(appInfos.map { attributes($0)["state"] ?? "?" }))")
}
let appInfoID = id(appInfo)

let versions = data(request("GET", "/v1/apps/\(appID)/appStoreVersions?filter[platform]=MAC_OS"))
guard let appVersion = versions.first(where: {
    editable.contains(attributes($0)["appStoreState"] as? String ?? "")
}) else { fail("no editable macOS version (create one in App Store Connect)") }
let versionID = id(appVersion)
log("Version \(attributes(appVersion)["versionString"] ?? "") (\(attributes(appVersion)["appStoreState"] ?? ""))")
request("PATCH", "/v1/appStoreVersions/\(versionID)", resource("appStoreVersions", versionID, [
    "versionString": version, "copyright": copyright, "releaseType": "MANUAL",
]))
log("Version \(version), copyright, manual release")

// MARK: Texts

let infoLocalizations = data(request("GET", "/v1/appInfos/\(appInfoID)/appInfoLocalizations"))
let versionLocalizations = data(request("GET", "/v1/appStoreVersions/\(versionID)/appStoreVersionLocalizations"))
var versionLocalizationIDs: [String: String] = [:]

for language in languages {
    let texts = metadata[language.heading]!
    let info: JSON = ["name": "ClamStop Lite", "subtitle": texts.subtitle,
                      "privacyPolicyUrl": "\(site)\(language.sitePath)privacy/"]
    if let existing = infoLocalizations.first(where: { attributes($0)["locale"] as? String == language.locale }) {
        request("PATCH", "/v1/appInfoLocalizations/\(id(existing))",
                resource("appInfoLocalizations", id(existing), info))
    } else {
        request("POST", "/v1/appInfoLocalizations", resource("appInfoLocalizations", nil,
                info.merging(["locale": language.locale]) { $1 }, relation("appInfo", "appInfos", appInfoID)))
    }
    let page: JSON = ["description": texts.description, "keywords": texts.keywords,
                      "promotionalText": texts.promotionalText, "supportUrl": "\(site)\(language.sitePath)help/"]
    if let existing = versionLocalizations.first(where: { attributes($0)["locale"] as? String == language.locale }) {
        request("PATCH", "/v1/appStoreVersionLocalizations/\(id(existing))",
                resource("appStoreVersionLocalizations", id(existing), page))
        versionLocalizationIDs[language.locale] = id(existing)
    } else {
        let created = request("POST", "/v1/appStoreVersionLocalizations", resource("appStoreVersionLocalizations",
            nil, page.merging(["locale": language.locale]) { $1 },
            relation("appStoreVersion", "appStoreVersions", versionID)))
        versionLocalizationIDs[language.locale] = id(created["data"] as? JSON ?? [:])
    }
    log("\(language.locale): texts")
}

// MARK: Screenshots

@discardableResult
func upload(_ file: URL, to setID: String) -> String {
    guard let bytes = try? Data(contentsOf: file) else { fail("cannot read \(file.path)") }
    let created = request("POST", "/v1/appScreenshots", resource("appScreenshots", nil,
        ["fileName": file.lastPathComponent, "fileSize": bytes.count],
        relation("appScreenshotSet", "appScreenshotSets", setID)))
    let screenshot = created["data"] as? JSON ?? [:]
    for operation in attributes(screenshot)["uploadOperations"] as? [JSON] ?? [] {
        guard let url = URL(string: operation["url"] as? String ?? ""),
              let offset = operation["offset"] as? Int, let length = operation["length"] as? Int else {
            fail("unexpected upload operation for \(file.lastPathComponent)")
        }
        var put = URLRequest(url: url)
        put.httpMethod = operation["method"] as? String ?? "PUT"
        for header in operation["requestHeaders"] as? [JSON] ?? [] {
            if let name = header["name"] as? String, let value = header["value"] as? String {
                put.setValue(value, forHTTPHeaderField: name)
            }
        }
        put.httpBody = bytes.subdata(in: offset..<(offset + length))
        var status: Int?
        for attempt in 1...4 {
            status = send(put).1
            if let status, status < 300 { break }
            Thread.sleep(forTimeInterval: Double(attempt * 5))
        }
        guard let status, status < 300 else { fail("upload of \(file.lastPathComponent): HTTP \(status ?? 0)") }
    }
    let checksum = Insecure.MD5.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    request("PATCH", "/v1/appScreenshots/\(id(screenshot))", resource("appScreenshots", id(screenshot),
        ["uploaded": true, "sourceFileChecksum": checksum]))
    return id(screenshot)
}

/// App Store Connect shows the screenshots in the order they finish processing unless the set's
/// order is given.
func order(_ setID: String, _ screenshotIDs: [String]) {
    request("PATCH", "/v1/appScreenshotSets/\(setID)/relationships/appScreenshots",
            ["data": screenshotIDs.map { ["type": "appScreenshots", "id": $0] }])
}

if let folder = options["screenshots"] {
    for language in languages {
        let files = screenshots(folder, language.folder)
        guard let localizationID = versionLocalizationIDs[language.locale] else { continue }
        let sets = data(request("GET", "/v1/appStoreVersionLocalizations/\(localizationID)/appScreenshotSets"))
        let setID: String
        if let existing = sets.first(where: { attributes($0)["screenshotDisplayType"] as? String == "APP_DESKTOP" }) {
            setID = id(existing)
            for old in data(request("GET", "/v1/appScreenshotSets/\(setID)/appScreenshots")) {
                request("DELETE", "/v1/appScreenshots/\(id(old))")
            }
        } else {
            let created = request("POST", "/v1/appScreenshotSets", resource("appScreenshotSets", nil,
                ["screenshotDisplayType": "APP_DESKTOP"],
                relation("appStoreVersionLocalization", "appStoreVersionLocalizations", localizationID)))
            setID = id(created["data"] as? JSON ?? [:])
        }
        order(setID, files.map { upload($0, to: setID) })
        log("\(language.locale): \(files.count) screenshots, in page order")
    }
}

// Without new screenshots, put the ones already uploaded in page order (by file name).
if options["screenshots"] == nil {
    for language in languages {
        guard let localizationID = versionLocalizationIDs[language.locale] else { continue }
        let sets = data(request("GET", "/v1/appStoreVersionLocalizations/\(localizationID)/appScreenshotSets"))
        guard let set = sets.first(where: { attributes($0)["screenshotDisplayType"] as? String == "APP_DESKTOP" })
        else { continue }
        let shots = data(request("GET", "/v1/appScreenshotSets/\(id(set))/appScreenshots"))
        func rank(_ shot: JSON) -> Int {
            let name = attributes(shot)["fileName"] as? String ?? ""
            return screenshotOrder.firstIndex { name.hasPrefix($0 + "-") } ?? screenshotOrder.count
        }
        order(id(set), shots.sorted { rank($0) < rank($1) }.map(id))
        log("\(language.locale): \(shots.count) screenshots put in page order")
    }
}

// MARK: Build

if let build = options["build"] {
    let builds = data(request("GET", "/v1/builds?filter[app]=\(appID)&filter[version]=\(build)"
                                + "&filter[preReleaseVersion.version]=\(version)"))
    guard let chosen = builds.first else { fail("no build \(build) of version \(version) (still processing?)") }
    let state = attributes(chosen)["processingState"] as? String ?? ""
    guard state == "VALID" else { fail("build \(build) is \(state), not VALID yet") }
    request("PATCH", "/v1/appStoreVersions/\(versionID)/relationships/build",
            ["data": ["type": "builds", "id": id(chosen)]])
    log("Build \(build) selected")
}

log("Done. Review the page in App Store Connect, then Add for Review and Submit for Review there.")
