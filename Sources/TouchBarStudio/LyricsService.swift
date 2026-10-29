import Foundation

struct LyricLine: Equatable, Codable {
    let time: Double
    let text: String
}

/// Lấy lời có mốc thời gian lúc đang phát, từ hai nguồn:
/// - LRCLIB (lrclib.net): mạnh với nhạc US-UK, đôi khi quá tải.
/// - NetEase Music: có nhiều nhạc Việt và châu Á, dùng khi LRCLIB không có hoặc lỗi.
/// Lời tìm được lưu vào ~/Library/Caches để lần sau mở lại không phải tải.
actor LyricsService {
    private struct Entry: Codable { var lines: [LyricLine]; var swapped: Bool; var duration: Double? }
    private var cache: [String: Entry] = [:]
    private var lrclibPausedUntil = Date.distantPast
    private let session: URLSession = {
        // Không giữ cookie: NetEase thấy cookie cũ thì trả danh sách mặc định thay vì kết quả tìm
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieAcceptPolicy = .never
        c.httpShouldSetCookies = false
        c.httpAdditionalHeaders = ["User-Agent": "TouchBarStudio/0.1 (macOS Touch Bar lyrics)"]
        c.timeoutIntervalForRequest = 8
        return URLSession(configuration: c)
    }()

    struct Result {
        var lines: [LyricLine]
        /// Máy chủ lỗi/quá tải: nên thử lại sau, khác với "không có lời".
        var failed: Bool
        /// Bản lời khớp khi đảo tên bài và ca sĩ: tên đang hiện bị ngược, cần đổi lại.
        var swapped = false
        /// Độ dài của bản lời được chọn, để biết có khớp với video không.
        var matchedDuration: Double? = nil
    }

    /// Một bản lời ứng viên: biết độ dài trước, lời có thể phải tải thêm (NetEase).
    private struct Candidate {
        let source: String
        let name: String
        let artist: String
        let duration: Double
        let load: () async -> String?
    }

    /// Chỉ nhận bản có tên bài khớp (bỏ dấu, bỏ phần trong ngoặc), ưu tiên bản đúng ca sĩ,
    /// rồi tới bản có độ dài gần bài đang phát nhất. Video MV có thể dài hơn bản audio cả phút
    /// (đoạn mở đầu), nên vẫn nhận nếu lệch dưới 2 phút; người dùng kéo trên đồng hồ để chỉnh lệch.
    func lyrics(title: String, artist: String, duration: Double) async -> Result {
        let key = "\(artist.lowercased())|\(title.lowercased())|\(Int(duration / 5))"
        if let hit = cache[key] ?? readDisk(key) {
            cache[key] = hit
            return Result(lines: hit.lines, failed: false, swapped: hit.swapped, matchedDuration: hit.duration)
        }

        var candidates: [Candidate] = []
        let lrclib = await lrclibCandidates(title: title, artist: artist, duration: duration)
        candidates += lrclib ?? []

        // Chưa có bản khớp sát thì hỏi thêm NetEase
        var neteaseFailed = false
        let closeMatch = candidates.contains { c in
            abs(c.duration - duration) <= 3 && (Match.title(title, c.name) || (!artist.isEmpty && Match.title(artist, c.name)))
        }
        if !closeMatch {
            if let n = await neteaseCandidates(title: title, artist: artist) { candidates += n } else { neteaseFailed = true }
        }
        // Vẫn chưa có bản khớp sát (hoặc LRCLIB đang quá tải): hỏi thêm Kugou
        let closeNow = candidates.contains { c in
            abs(c.duration - duration) <= 3 && (Match.title(title, c.name) || (!artist.isEmpty && Match.title(artist, c.name)))
        }
        if !closeNow || lrclib == nil { candidates += await kugouCandidates(title: title, artist: artist, duration: duration) }

        var lines: [LyricLine] = []
        var swapped = false
        var matched: Double?
        var used = "-"
        // Video Việt hay đặt "TÊN BÀI - CA SĨ" nên chấp nhận cả khi tên bài và ca sĩ bị đảo
        func fits(_ c: Candidate) -> (ok: Bool, artistOK: Bool) {
            if Match.title(title, c.name) { return (true, Match.artist(artist, c.artist)) }
            if !artist.isEmpty, Match.title(artist, c.name) { return (true, Match.artist(title, c.artist)) }
            return (false, false)
        }
        // Bản remix / sped up / nightcore đã đổi nhịp: chỉ nhận lời khi độ dài gần như trùng,
        // nếu không thà hiện tên bài còn hơn hiện lời lệch dần
        let variant = Match.isVariant(title)
        let ranked = candidates
            .filter { (duration <= 0 || abs($0.duration - duration) < (variant ? 3 : 120)) && fits($0).ok }
            // Bản ghép tên bằng " x " không có chữ "remix" nên chỉ bắt buộc cùng loại với các từ khoá rõ ràng
            .filter { !variant || Match.sameVariant($0.name, as: title) || Match.variantWords(title).isEmpty }
            .sorted { a, b in
                let fa = fits(a).artistOK, fb = fits(b).artistOK
                if fa != fb { return fa }
                // Ưu tiên bản ghi đúng chiều tên bài/ca sĩ (trên LRCLIB có bản người đăng ghi ngược)
                let na = Match.title(title, a.name), nb = Match.title(title, b.name)
                if na != nb && abs(abs(a.duration - duration) - abs(b.duration - duration)) <= 2 { return na }
                return abs(a.duration - duration) < abs(b.duration - duration)
            }
        Log.write("  xếp hạng: " + ranked.prefix(3).map { "\($0.source) \(Int($0.duration))s \"\($0.name)\"" }.joined(separator: " ; "))
        for c in ranked.prefix(3) {
            let lrc = await c.load()
            if lrc == nil { Log.write("  không tải được lời \(c.source) \"\(c.name)\"") }
            if let lrc {
                lines = Self.parse(lrc)
                if lines.count >= 4 {
                    used = "\(c.source) \(Int(c.duration))s \"\(c.name)\" / \(c.artist)"
                    swapped = !Match.title(title, c.name) && Match.title(artist, c.name)
                    matched = c.duration
                    break
                }
            }
        }
        if lines.count < 4 { lines = [] }

        // Chỉ thử lại khi không nguồn nào trả lời được, không phải khi bài thật sự không có lời
        // LRCLIB (nguồn lớn nhất) không trả lời được mà chưa có lời: báo để thử lại sau, máy chủ có thể hồi
        let failed = lines.isEmpty && lrclib == nil
        _ = neteaseFailed
        Log.write("lyrics '\(artist)' / '\(title)' dur=\(Int(duration)) candidates=\(candidates.count) dùng=\(used) lines=\(lines.count)\(failed ? " (server lỗi, sẽ thử lại)" : "")")
        if !lines.isEmpty {
            let entry = Entry(lines: lines, swapped: swapped, duration: matched)
            cache[key] = entry
            writeDisk(key, entry)
        }
        return Result(lines: lines, failed: failed, swapped: swapped, matchedDuration: matched)
    }

    // MARK: LRCLIB

    private struct LrclibRecord: Decodable {
        let trackName: String?
        let artistName: String?
        let syncedLyrics: String?
        let duration: Double?
    }

    /// nil nghĩa là LRCLIB lỗi/quá tải.
    private func lrclibCandidates(title: String, artist: String, duration: Double) async -> [Candidate]? {
        // Đang tạm nghỉ tìm kiếm (quá tải): vẫn thử lấy thẳng theo tên bài + ca sĩ
        guard Date() > lrclibPausedUntil else { return await lrclibDirect(title: title, artist: artist, duration: duration) }
        var queries: [[URLQueryItem]] = [[.init(name: "q", value: artist.isEmpty ? title : "\(artist) \(title)")]]
        if !artist.isEmpty {
            queries.append([.init(name: "track_name", value: title), .init(name: "artist_name", value: artist)])
            // Video Việt hay đặt "TÊN BÀI - CA SĨ" nên thử cả thứ tự ngược
            queries.append([.init(name: "track_name", value: artist), .init(name: "artist_name", value: title)])
        }

        var out: [Candidate] = []
        var anyOK = false
        for q in queries {
            guard let recs = await lrclibSearch(q) else {
                // Tìm kiếm quá tải nhưng lấy thẳng theo tên bài + ca sĩ thường vẫn chạy
                if let direct = await lrclibDirect(title: title, artist: artist, duration: duration) { out += direct; anyOK = true }
                break
            }
            anyOK = true
            for r in recs {
                guard let lrc = r.syncedLyrics, !lrc.isEmpty, Match.notVariant(r.trackName ?? "", of: title) else { continue }
                out.append(Candidate(source: "lrclib", name: r.trackName ?? "", artist: r.artistName ?? "",
                                     duration: r.duration ?? 0, load: { lrc }))
            }
            // Đã có bản đúng tên, đúng ca sĩ, đúng độ dài thì thôi khỏi hỏi thêm
            if out.contains(where: { abs($0.duration - duration) <= 3 && Match.title(title, $0.name) && Match.artist(artist, $0.artist) }) { break }
        }
        return anyOK ? out : nil
    }

    /// Lấy thẳng (cả hai chiều tên bài / ca sĩ). nil nếu không lấy được bản nào.
    private func lrclibDirect(title: String, artist: String, duration: Double) async -> [Candidate]? {
        guard !artist.isEmpty else { return nil }
        for (t, a) in [(title, artist), (artist, title)] {
            if let r = await lrclibGet(title: t, artist: a, duration: duration), let lrc = r.syncedLyrics, !lrc.isEmpty {
                return [Candidate(source: "lrclib", name: r.trackName ?? t, artist: r.artistName ?? a, duration: r.duration ?? 0, load: { lrc })]
            }
        }
        return nil
    }

    /// Lấy một bản lời theo đúng tên bài, ca sĩ, độ dài (đường khác với tìm kiếm, ít bị quá tải hơn).
    private func lrclibGet(title: String, artist: String, duration: Double) async -> LrclibRecord? {
        var c = URLComponents(string: "https://lrclib.net/api/get")!
        c.queryItems = [.init(name: "track_name", value: title), .init(name: "artist_name", value: artist),
                        .init(name: "duration", value: String(Int(duration.rounded())))]
        guard let url = c.url, let (data, resp) = try? await session.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(LrclibRecord.self, from: data)
    }

    // MARK: Kugou

    private struct KugouSearch: Decodable {
        struct C: Decodable { let id: String; let accesskey: String; let song: String?; let singer: String?; let duration: Double? }
        let candidates: [C]?
    }

    private struct KugouLyric: Decodable { let content: String? }

    /// Kugou: mạnh về nhạc Hoa, Anh, có một phần nhạc Việt. Tìm theo "Ca sĩ - Tên bài" (kiểu khác thường trả rỗng).
    private func kugouCandidates(title: String, artist: String, duration: Double) async -> [Candidate] {
        var out: [Candidate] = []
        let keywords = artist.isEmpty ? [title] : ["\(artist) - \(title)", "\(title) - \(artist)", title]
        for k in keywords {
            var c = URLComponents(string: "https://lyrics.kugou.com/search")!
            c.queryItems = [.init(name: "ver", value: "1"), .init(name: "man", value: "yes"), .init(name: "client", value: "pc"),
                            .init(name: "keyword", value: k.precomposedStringWithCanonicalMapping),
                            .init(name: "duration", value: String(Int(duration * 1000))), .init(name: "hash", value: "")]
            guard let url = c.url, let (data, _) = try? await session.data(from: url),
                  let res = try? JSONDecoder().decode(KugouSearch.self, from: data) else { continue }
            for r in res.candidates ?? [] where Match.notVariant(r.song ?? "", of: title) {
                out.append(Candidate(source: "kugou", name: r.song ?? "", artist: r.singer ?? "", duration: (r.duration ?? 0) / 1000,
                                     load: { [session] in
                    var d = URLComponents(string: "https://lyrics.kugou.com/download")!
                    d.queryItems = [.init(name: "ver", value: "1"), .init(name: "client", value: "pc"), .init(name: "id", value: r.id),
                                    .init(name: "accesskey", value: r.accesskey), .init(name: "fmt", value: "lrc"), .init(name: "charset", value: "utf8")]
                    guard let u = d.url, let (data, _) = try? await session.data(from: u),
                          let l = try? JSONDecoder().decode(KugouLyric.self, from: data), let b64 = l.content,
                          let raw = Data(base64Encoded: b64) else { return nil }
                    return String(data: raw, encoding: .utf8)
                }))
            }
            if !out.isEmpty { break }
        }
        return out
    }

    private func lrclibSearch(_ items: [URLQueryItem]) async -> [LrclibRecord]? {
        var c = URLComponents(string: "https://lrclib.net/api/search")!
        c.queryItems = items
        guard let url = c.url else { return [] }
        for attempt in 0..<2 {
            do {
                let (data, resp) = try await session.data(from: url)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if code == 200 { return try JSONDecoder().decode([LrclibRecord].self, from: data) }
                Log.write("lrclib HTTP \(code)")
                if code != 503 && code != 429 && code < 500 { return [] }
            } catch {
                Log.write("lrclib error: \(error.localizedDescription)")
            }
            try? await Task.sleep(for: .seconds(1.5))
        }
        // Quá tải liên tục: nghỉ 2 phút cho đỡ dồn yêu cầu, trong lúc đó dùng NetEase
        lrclibPausedUntil = Date().addingTimeInterval(120)
        Log.write("LRCLIB quá tải, tạm nghỉ 2 phút")
        return nil
    }

    // MARK: NetEase

    private struct NeteaseSearch: Decodable {
        struct Result: Decodable { let songs: [Song]? }
        struct Artist: Decodable { let name: String }
        struct Song: Decodable { let id: Int; let name: String; let duration: Double; let artists: [Artist]? }
        let result: Result?
    }

    private struct NeteaseLyric: Decodable {
        struct L: Decodable { let lyric: String? }
        let lrc: L?
    }

    /// NetEase tìm kém khi chuỗi dài (nhiều ca sĩ, chữ hoa), nên thử lần lượt:
    /// tên bài + ca sĩ đầu tiên, chỉ tên bài, rồi thứ tự đảo (video "TÊN BÀI - CA SĨ").
    private func neteaseCandidates(title: String, artist: String) async -> [Candidate]? {
        let firstArtist = artist.components(separatedBy: CharacterSet(charactersIn: ",&/"))
            .first?.replacingOccurrences(of: #"(?i)\s+(x|feat\.?|ft\.?)\s+.*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces) ?? ""
        var queries = [title + " " + firstArtist, title]
        if !firstArtist.isEmpty { queries.append(firstArtist + " " + title.components(separatedBy: CharacterSet(charactersIn: ",&/")).first!) }
        // NetEase dùng chữ giản thể: tên phồn thể (YouTube Đài Loan, Hồng Kông) tìm thêm bằng giản thể
        let simplified = queries.map(Match.simplified).filter { !queries.contains($0) }
        queries = simplified + queries

        var out: [Candidate] = []
        var anyOK = false
        for q in queries {
            guard let songs = await neteaseSearch(q.trimmingCharacters(in: .whitespaces)) else { continue }
            anyOK = true
            out += songs
            if songs.contains(where: { Match.title(title, $0.name) || Match.title(artist, $0.name) }) { break }
        }
        return anyOK ? out : nil
    }

    private func neteaseSearch(_ query: String) async -> [Candidate]? {
        var c = URLComponents(string: "https://music.163.com/api/search/get")!
        // Chữ Việt dạng tách dấu (NFD) làm NetEase trả kết quả sai, nên dựng lại dạng NFC
        c.queryItems = [.init(name: "s", value: query.precomposedStringWithCanonicalMapping),
                        .init(name: "type", value: "1"), .init(name: "limit", value: "8")]
        guard let url = c.url else { return [] }
        var req = URLRequest(url: url)
        req.setValue("https://music.163.com", forHTTPHeaderField: "Referer")
        do {
            let (data, _) = try await session.data(for: req)
            let songs = try JSONDecoder().decode(NeteaseSearch.self, from: data).result?.songs ?? []
            let plain = songs.filter { Match.notVariant($0.name, of: query) }
            return plain.map { s in
                Candidate(source: "netease", name: s.name, artist: (s.artists ?? []).map(\.name).joined(separator: ", "),
                          duration: s.duration / 1000, load: { [session] in
                    guard let u = URL(string: "https://music.163.com/api/song/lyric?id=\(s.id)&lv=1"),
                          let (d, _) = try? await session.data(from: u),
                          let l = try? JSONDecoder().decode(NeteaseLyric.self, from: d) else { return nil }
                    return l.lrc?.lyric
                })
            }
        } catch {
            Log.write("netease error: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: Lưu trên đĩa

    private var cacheDir: URL {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("TouchBarStudio/lyrics-v3")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private func file(_ key: String) -> URL {
        let safe = Data(key.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_")
        return cacheDir.appendingPathComponent(String(safe.prefix(200)) + ".json")
    }

    private func readDisk(_ key: String) -> Entry? {
        guard let d = try? Data(contentsOf: file(key)) else { return nil }
        if let e = try? JSONDecoder().decode(Entry.self, from: d) { return e }
        // File lưu bởi bản cũ chỉ có danh sách câu
        return (try? JSONDecoder().decode([LyricLine].self, from: d)).map { Entry(lines: $0, swapped: false, duration: nil) }
    }

    private func writeDisk(_ key: String, _ entry: Entry) {
        try? JSONEncoder().encode(entry).write(to: file(key))
    }

    // MARK: Đọc file LRC

    /// Dòng ghi công (作词/作曲…) ở đầu file NetEase không phải lời hát.
    private static let credit = try! NSRegularExpression(
        pattern: #"^(作词|作曲|编曲|制作人|混音|母带|词|曲|lyricist|composer|arranger|producer|lyrics|music)\s*[:：]"#,
        options: .caseInsensitive)

    static func parse(_ lrc: String) -> [LyricLine] {
        let tag = try! NSRegularExpression(pattern: #"\[(\d+):(\d+(?:\.\d+)?)\]"#)
        var out: [LyricLine] = []
        for raw in lrc.split(separator: "\n") {
            let line = String(raw)
            let ns = line as NSString
            let matches = tag.matches(in: line, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.upperBound).trimmingCharacters(in: .whitespaces)
            let tns = text as NSString
            if credit.firstMatch(in: text, range: NSRange(location: 0, length: tns.length)) != nil { continue }
            for m in matches {
                let t = Double(ns.substring(with: m.range(at: 1)))! * 60 + Double(ns.substring(with: m.range(at: 2)))!
                out.append(LyricLine(time: t, text: text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }
}
