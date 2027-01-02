import EditCore
import Foundation
import ImageIO

/// A picture or a piece of music that may be used, changed and sold in a video, and who made it.
struct Found: Codable {
    var id: String, title: String, maker: String, license: String, page: String, file: String, about: String
    var small: String?
}

/// Only public domain, CC0 and CC BY. Share-alike would bind the whole video, NC and ND forbid too much.
func allowed(_ license: String) -> Bool {
    let l = license.lowercased().replacingOccurrences(of: "-", with: " ")
    if l.contains("sa") || l.contains("nc") || l.contains("nd") && !l.contains("domain") { return false }
    return l.hasPrefix("cc0") || l.hasPrefix("pd") || l.contains("public domain") || l.hasPrefix("cc by") || l.hasPrefix("by")
}

private func fetch(_ address: String, _ query: [String: String]) async throws -> Data {
    var c = URLComponents(string: address)!
    c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
    return try await fetch(c.url!)
}
private func fetch(_ url: URL) async throws -> Data {
    guard url.scheme == "https" else { throw Failure("only https links are fetched") }
    var r = URLRequest(url: url, timeoutInterval: 60)
    r.setValue("editlikeme/0.2", forHTTPHeaderField: "User-Agent")
    let (data, answer) = try await URLSession(configuration: .ephemeral).data(for: r)
    let code = (answer as? HTTPURLResponse)?.statusCode ?? 0
    if code == 429 { throw Failure("\(url.host ?? "the site") says: enough for now. Try again later.") }
    guard code == 200 else { throw Failure("\(url.host ?? "the site") answered \(code)") }
    return data
}

private func clean(_ html: String) -> String {
    html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression).replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&#039;", with: "'").replacingOccurrences(of: "&quot;", with: "\"")
        .split(whereSeparator: \.isWhitespace).joined(separator: " ")
}

/// Wikimedia Commons, which needs no key.
private func commons(_ words: String, music: Bool) async throws -> [Found] {
    struct Answer: Decodable {
        struct Query: Decodable { var pages: [Page] }
        struct Page: Decodable { var index: Int; var title: String; var imageinfo: [Info]? }
        struct Info: Decodable { var url: String; var thumburl: String?; var descriptionurl: String; var width: Int?; var height: Int?; var duration: Double?; var mime: String; var extmetadata: [String: Value]? }
        struct Value: Decodable { var text: String
            init(from d: Decoder) throws { let c = try d.container(keyedBy: Name.self); text = (try? c.decode(String.self, forKey: Name("value"))) ?? "" } }
        struct Trouble: Decodable { var info: String }
        var query: Query?
        var error: Trouble?
    }
    let data = try await fetch("https://commons.wikimedia.org/w/api.php", [
        "action": "query", "format": "json", "formatversion": "2", "generator": "search", "gsrnamespace": "6", "gsrlimit": "40",
        "gsrsearch": words + (music ? " filetype:audio" : " filetype:bitmap") + " haslicense:attribution|unrestricted", "prop": "imageinfo", "iiprop": "url|size|mime|extmetadata", "iiurlwidth": "1920", "iiextmetadatafilter": "LicenseShortName|Artist|ImageDescription"])
    let answer = try JSONDecoder().decode(Answer.self, from: data)
    if let e = answer.error { throw Failure(e.info) }
    let pages = answer.query?.pages.sorted { $0.index < $1.index } ?? []
    return pages.compactMap { p in
        guard let i = p.imageinfo?.first, let l = i.extmetadata?["LicenseShortName"]?.text, allowed(l) else { return nil }
        // macOS cannot open Ogg, and Commons makes an MP3 of every such file.
        var file = music ? i.url : i.thumburl ?? i.url
        if music, !["audio/mpeg", "audio/wav", "audio/x-wav", "audio/flac", "audio/x-flac"].contains(i.mime) {
            guard let r = i.url.range(of: "/wikipedia/commons/") else { return nil }
            file = i.url[..<r.upperBound] + "transcoded/" + i.url[r.upperBound...] + "/" + (i.url.split(separator: "/").last ?? "") + ".mp3"
        }
        if !music, min(i.width ?? 0, i.height ?? 0) < 600 { return nil }
        if music, (i.duration ?? 0) < 20 { return nil }
        let title = (p.title.replacingOccurrences(of: "File:", with: "") as NSString).deletingPathExtension
        let text = clean(i.extmetadata?["ImageDescription"]?.text ?? "")
        return Found(id: "", title: title, maker: clean(i.extmetadata?["Artist"]?.text ?? "unknown"), license: l, page: i.descriptionurl, file: file,
                     about: (music ? String(format: "%.0f s  ", i.duration ?? 0) : "\(i.width ?? 0)x\(i.height ?? 0)  ") + String(text.prefix(110)),
                     small: music ? nil : i.thumburl?.replacingOccurrences(of: "/1920px-", with: "/330px-"))
    }
}

/// Openverse searches many collections at once. Without a key it allows ten searches a day.
private func openverse(_ words: String, music: Bool) async throws -> [Found] {
    struct Answer: Decodable { var results: [One] }
    struct One: Decodable { var title: String?; var creator: String?; var license: String; var license_version: String?; var foreign_landing_url: String; var url: String; var duration: Int?; var width: Int?; var height: Int?; var thumbnail: String?; var tags: [Tag]? }
    struct Tag: Decodable { var name: String }
    var query = ["q": words, "license": "by,cc0,pdm", "page_size": "20"]
    if music { query["category"] = "music" }
    let data = try await fetch("https://api.openverse.org/v1/\(music ? "audio" : "images")/", query)
    return try JSONDecoder().decode(Answer.self, from: data).results.filter { allowed($0.license) && (music ? ($0.duration ?? 0) >= 20_000 : min($0.width ?? 0, $0.height ?? 0) >= 600) }.map {
        let l = $0.license == "by" ? "CC BY \($0.license_version ?? "")" : $0.license == "cc0" ? "CC0" : "Public domain"
        return Found(id: "", title: $0.title ?? "untitled", maker: $0.creator ?? "unknown", license: l, page: $0.foreign_landing_url, file: $0.url.replacingOccurrences(of: "http://", with: "https://"),
                     about: (music ? "\(($0.duration ?? 0) / 1000) s  " : "\($0.width ?? 0)x\($0.height ?? 0)  ") + ($0.tags ?? []).prefix(8).map(\.name).joined(separator: ", "), small: music ? nil : $0.thumbnail)
    }
}

/// The last search is remembered, so `get 3` knows what 3 was.
private let lastSearch = styleFile.deletingLastPathComponent().appendingPathComponent("found.json")

func find(_ words: String, music: Bool) async throws {
    var all: [Found] = [], troubles: [String] = []
    // Commons is strong in pictures, Openverse in music. The second is asked only when the first has little.
    for first in [true, false] where all.count < 6 {
        let site = first == music ? "Openverse" : "Wikimedia Commons"
        do { all += try await first == music ? openverse(words, music: music) : commons(words, music: music) } catch { troubles.append("\(site): \(error)") }
    }
    for t in troubles { note(t) }
    if all.isEmpty, troubles.count == 2 { throw Failure("neither place could be searched. Try again in a while, or use pictures and music of your own") }
    all = Array(all.prefix(12))
    for i in all.indices { all[i].id = String(i + 1) }
    if all.isEmpty { print("Nothing free was found for \"\(words)\". Fewer or English words find more."); return }
    try FileManager.default.createDirectory(at: lastSearch.deletingLastPathComponent(), withIntermediateDirectories: true)
    try save(all, lastSearch)
    for f in all { print("\(f.id). \(f.title)\n   \(f.about)\n   \(f.maker), \(f.license), \(f.page)") }
    if !music {
        // A title says little: whoever chooses should see them.
        var seen: [(CGImage, String)] = []
        for f in all {
            guard let s = f.small.flatMap(URL.init(string:)), let d = try? await fetch(s), let source = CGImageSourceCreateWithData(d as CFData, nil),
                  let i = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 320] as CFDictionary) else { continue }
            seen.append((i, f.id))
        }
        let page = lastSearch.deletingLastPathComponent().appendingPathComponent("found.jpg")
        if !seen.isEmpty { try writeSheet(seen, to: page); print("\nSee them: \(page.path)" + (seen.count < all.count ? "  (only \(seen.map(\.1).joined(separator: ", ")) could be opened)" : "")) }
    }
    print("\nFetch one with: editlikeme get <number> <video.edit.json>")
}

/// Saves it in `me.assets` beside the edit and writes down whom to thank.
func get(_ id: String, for edit: String) async throws {
    guard let data = try? Data(contentsOf: lastSearch), let f = try JSONDecoder().decode([Found].self, from: data).first(where: { $0.id == id }) else { throw Failure("there is no result \(id), search first with editlikeme find") }
    guard let url = URL(string: f.file) else { throw Failure("the link of \(id) is broken") }
    let content = try await fetch(url)
    // The first bytes say what it is, whatever the name claims.
    let head = [UInt8](content.prefix(12)), kinds: [([UInt8], String)] = [([0xFF, 0xD8], "jpg"), ([0x89, 0x50], "png"), ([0x49, 0x44, 0x33], "mp3"), ([0x52, 0x49, 0x46, 0x46], "wav"), ([0x66, 0x4C, 0x61, 0x43], "flac"), ([0x49, 0x49], "tiff"), ([0x4D, 0x4D], "tiff")]
    guard head.count == 12, let end = kinds.first(where: { head.starts(with: $0.0) })?.1 ?? (head[0] == 0xFF && head[1] & 0xE0 == 0xE0 ? "mp3" : nil) else { throw Failure("\(url.host ?? "the site") did not send a picture or music") }
    let base = URL(fileURLWithPath: edit.hasSuffix(".edit.json") ? String(edit.dropLast(10)) : edit), folder = base.deletingLastPathComponent().appendingPathComponent(base.lastPathComponent + ".assets")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let plain = f.title.folding(options: .diacriticInsensitive, locale: nil).lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? String($0) : "-" }.joined().split(separator: "-").joined(separator: "-").prefix(40)
    let list = folder.appendingPathComponent("credits.json")
    var credits = (try? JSONDecoder().decode([String: Found].self, from: Data(contentsOf: list))) ?? [:]
    // Two pictures can have one title. Nothing that lies there is replaced, or the wrong person would be thanked.
    var file = folder.appendingPathComponent("\(plain.isEmpty ? "found" : String(plain)).\(end)"), n = 1
    while FileManager.default.fileExists(atPath: file.path), credits[file.lastPathComponent]?.file != f.file { n += 1; file = folder.appendingPathComponent("\(plain)-\(n).\(end)") }
    if !FileManager.default.fileExists(atPath: file.path) { try content.write(to: file) }
    credits[file.lastPathComponent] = f
    try save(credits, list)
    print("\(folder.lastPathComponent)/\(file.lastPathComponent)\n\(f.title), \(f.maker), \(f.license)")
}

/// Whom the finished video has to name: one line for every fetched file it really uses.
func credits(_ edit: Edit, _ folder: URL) -> [String] {
    var out: [String] = []
    for name in edit.shots.map(\.file) + edit.music.map(\.file) {
        guard let url = try? locate(name, folder), let data = try? Data(contentsOf: url.deletingLastPathComponent().appendingPathComponent("credits.json")),
              let f = (try? JSONDecoder().decode([String: Found].self, from: data))?[url.lastPathComponent] else { continue }
        let line = "\"\(f.title)\", \(f.maker), \(f.license), \(f.page)"
        if !out.contains(line) { out.append(line) }
    }
    return out
}
