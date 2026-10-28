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
    private var cache: [String: [LyricLine]] = [:]
    private var lrclibPausedUntil = Date.distantPast
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.httpAdditionalHeaders = ["User-Agent": "TouchBarStudio/0.1 (macOS Touch Bar lyrics)"]
        c.timeoutIntervalForRequest = 8
        return URLSession(configuration: c)
    }()

    struct Result {
        var lines: [LyricLine]
        /// Máy chủ lỗi/quá tải: nên thử lại sau, khác với "không có lời".
        var failed: Bool
    }

    /// Một bản lời ứng viên: biết độ dài trước, lời có thể phải tải thêm (NetEase).
    private struct Candidate {
        let source: String
        let duration: Double
        let load: () async -> String?
    }

    /// Chọn bản có độ dài gần bài đang phát nhất. Video MV có thể dài hơn bản audio cả phút
    /// (đoạn mở đầu), nên vẫn nhận nếu lệch dưới 2 phút; người dùng vuốt trên Touch Bar để chỉnh lệch.
    func lyrics(title: String, artist: String, duration: Double) async -> Result {
        let key = "\(artist.lowercased())|\(title.lowercased())"
        if let hit = cache[key] ?? readDisk(key) {
            cache[key] = hit
            return Result(lines: hit, failed: false)
        }

        var candidates: [Candidate] = []
        let lrclib = await lrclibCandidates(title: title, artist: artist, duration: duration)
        candidates += lrclib ?? []

        // Chưa có bản khớp sát thì hỏi thêm NetEase
        var neteaseFailed = false
        if !candidates.contains(where: { abs($0.duration - duration) <= 3 }) {
            if let n = await neteaseCandidates(title: title, artist: artist) { candidates += n } else { neteaseFailed = true }
        }

        var lines: [LyricLine] = []
        var used = "-"
        let ranked = candidates
            .filter { duration <= 0 || abs($0.duration - duration) < 120 }
            .sorted { abs($0.duration - duration) < abs($1.duration - duration) }
        for c in ranked.prefix(3) {
            if let lrc = await c.load() {
                lines = Self.parse(lrc)
                if lines.count >= 4 { used = "\(c.source) \(Int(c.duration))s"; break }
            }
        }
        if lines.count < 4 { lines = [] }

        // Chỉ thử lại khi không nguồn nào trả lời được, không phải khi bài thật sự không có lời
        let failed = lines.isEmpty && lrclib == nil && (neteaseFailed || candidates.isEmpty)
        Log.write("lyrics '\(artist)' / '\(title)' dur=\(Int(duration)) candidates=\(candidates.count) dùng=\(used) lines=\(lines.count)\(failed ? " (server lỗi, sẽ thử lại)" : "")")
        if !lines.isEmpty {
            cache[key] = lines
            writeDisk(key, lines)
        }
        return Result(lines: lines, failed: failed)
    }

    // MARK: LRCLIB

    private struct LrclibRecord: Decodable {
        let syncedLyrics: String?
        let duration: Double?
    }

    /// nil nghĩa là LRCLIB lỗi/quá tải.
    private func lrclibCandidates(title: String, artist: String, duration: Double) async -> [Candidate]? {
        guard Date() > lrclibPausedUntil else { return nil }
        var queries: [[URLQueryItem]] = [[.init(name: "q", value: artist.isEmpty ? title : "\(artist) \(title)")]]
        if !artist.isEmpty {
            queries.append([.init(name: "track_name", value: title), .init(name: "artist_name", value: artist)])
            // Video Việt hay đặt "TÊN BÀI - CA SĨ" nên thử cả thứ tự ngược
            queries.append([.init(name: "track_name", value: artist), .init(name: "artist_name", value: title)])
        }

        var out: [Candidate] = []
        var anyOK = false
        for q in queries {
            guard let recs = await lrclibSearch(q) else { break }
            anyOK = true
            for r in recs {
                guard let lrc = r.syncedLyrics, !lrc.isEmpty else { continue }
                out.append(Candidate(source: "lrclib", duration: r.duration ?? 0, load: { lrc }))
            }
            if out.contains(where: { abs($0.duration - duration) <= 3 }) { break }
        }
        return anyOK ? out : nil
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
        struct Song: Decodable { let id: Int; let name: String; let duration: Double }
        let result: Result?
    }

    private struct NeteaseLyric: Decodable {
        struct L: Decodable { let lyric: String? }
        let lrc: L?
    }

    private func neteaseCandidates(title: String, artist: String) async -> [Candidate]? {
        var c = URLComponents(string: "https://music.163.com/api/search/get")!
        c.queryItems = [.init(name: "s", value: "\(title) \(artist)"), .init(name: "type", value: "1"), .init(name: "limit", value: "8")]
        guard let url = c.url else { return [] }
        var req = URLRequest(url: url)
        req.setValue("https://music.163.com", forHTTPHeaderField: "Referer")
        do {
            let (data, _) = try await session.data(for: req)
            let songs = try JSONDecoder().decode(NeteaseSearch.self, from: data).result?.songs ?? []
            // Bỏ bản remix/cover nếu tên bài gốc không có chữ đó
            let plain = songs.filter { s in
                let n = s.name.lowercased()
                return ["remix", "cover", "instrumental", "beat", "karaoke"].allSatisfy { !n.contains($0) || title.lowercased().contains($0) }
            }
            return plain.map { s in
                Candidate(source: "netease", duration: s.duration / 1000, load: { [session] in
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
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("TouchBarStudio/lyrics")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private func file(_ key: String) -> URL {
        let safe = Data(key.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_")
        return cacheDir.appendingPathComponent(String(safe.prefix(200)) + ".json")
    }

    private func readDisk(_ key: String) -> [LyricLine]? {
        guard let d = try? Data(contentsOf: file(key)) else { return nil }
        return try? JSONDecoder().decode([LyricLine].self, from: d)
    }

    private func writeDisk(_ key: String, _ lines: [LyricLine]) {
        try? JSONEncoder().encode(lines).write(to: file(key))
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
