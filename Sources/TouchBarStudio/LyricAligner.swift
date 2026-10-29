import Foundation

/// Căn lời theo phụ đề YouTube (tự động hoặc do kênh đăng). Không phụ thuộc giao diện để kiểm thử được.
///
/// Lời được đặt lên video theo một ánh xạ: câu có mốc L trong file lời được hát lúc `stretch * L + offset`.
/// Mỗi câu phụ đề mới được ghép với câu lời trùng chữ nhiều nhất (gần chỗ dự đoán nhất nếu điệp khúc lặp),
/// ra một "độ lệch" so với dự đoán. Hai chế độ:
/// - Một lần: đủ 4 độ lệch gần nhau thì khoá lại (bản thu âm, MV chỉ thêm đoạn mở đầu).
/// - Theo dõi cả bài: sau khi khoá vẫn nghe tiếp và chỉnh cả độ lệch lẫn tốc độ
///   (bản live / remix / MV dài khác bản lời: hát chậm hơn, thêm đoạn nói, hát lại điệp khúc).
struct LyricAligner {
    struct Mapping: Equatable {
        var offset: Double
        var stretch: Double
        func time(_ lyricTime: Double) -> Double { stretch * lyricTime + offset }
    }

    enum Event: Equatable {
        case none
        /// Khoá lần đầu với ánh xạ mới.
        case lock(Mapping)
        /// Đang theo dõi: đổi sang ánh xạ mới.
        case adjust(Mapping)
        /// Phụ đề không ăn khớp với lời (sai bài, khác ngôn ngữ): nên dừng.
        case unstable
    }

    let follow: Bool
    private(set) var locked = false
    private(set) var mapping: Mapping
    private let lines: [(time: Double, tokens: [String])]
    private var matches = 0
    /// Các cặp (mốc trong lời, lúc hát trong video) gần đây, dùng để ước lượng lại ánh xạ.
    private var pairs: [(lyric: Double, video: Double)] = []

    init(lines: [LyricLine], follow: Bool, offset: Double = 0) {
        self.follow = follow
        mapping = Mapping(offset: offset, stretch: 1)
        self.lines = lines.map { ($0.time, Self.tokens($0.text)) }.filter { $0.tokens.count >= 3 }
    }

    /// Câu lời khớp với câu phụ đề: (mốc trong lời, độ lệch so với dự đoán). nil nếu không ghép được.
    func match(cueTime: Double, text: String) -> (lyric: Double, delta: Double)? {
        let ct = Set(Self.tokens(text))
        guard ct.count >= 2 else { return nil }
        var best: (Double, Double)?
        for ln in lines {
            let hit = Double(ln.tokens.filter { ct.contains($0) }.count) / Double(ln.tokens.count)
            // Phụ đề tự động hay sai chữ: câu dài chỉ cần trùng nửa số từ; ghép nhầm lẻ tẻ
            // không làm hỏng kết quả vì các độ lệch phải ăn khớp với nhau mới được dùng
            guard hit >= (ln.tokens.count >= 4 ? 0.5 : 0.6) else { continue }
            let d = mapping.time(ln.time) - cueTime
            if abs(d) < 90, best.map({ abs(d) < abs($0.1) }) ?? true { best = (ln.time, d) }
        }
        return best
    }

    mutating func feed(cueTime: Double, text: String) -> Event {
        guard let m = match(cueTime: cueTime, text: text) else { return .none }
        matches += 1
        pairs.append((m.lyric, cueTime))

        if !locked {
            guard pairs.count >= 4 else { return .none }
            // Bản cùng nhịp: các độ lệch gần nhau. Bản theo dõi còn chấp nhận lệch tăng đều (hát chậm/nhanh hơn).
            let deltas = pairs.map { mapping.time($0.lyric) - $0.video }
            let (med, spread) = Self.medianSpread(deltas)
            if spread < 0.7 {
                locked = true
                mapping.offset -= med
                pairs = Array(pairs.suffix(6))
                return .lock(mapping)
            }
            if follow, let fit = Self.fitLine(Array(pairs.suffix(6))) {
                locked = true
                mapping = fit
                return .lock(mapping)
            }
            return matches > 12 ? .unstable : .none
        }
        guard follow else { return .none }

        // Chỉ giữ các câu trong 60 giây gần đây: chỗ lệch có thể đổi giữa bài
        pairs = pairs.filter { cueTime - $0.video < 60 }.suffix(8)
        let deltas = pairs.map { mapping.time($0.lyric) - $0.video }
        guard deltas.count >= 3 else { return .none }
        let last3 = Array(deltas.suffix(3))
        let med3 = Self.median(last3)
        // 3 câu gần nhất cùng lệch quanh một giá trị (phụ đề tự động xê dịch ~1 giây)
        guard last3.allSatisfy({ abs($0 - med3) <= 1.2 }), abs(med3) > 0.5 else { return .none }

        // Các câu gần đây nằm trên một đường thẳng: chỉnh cả tốc độ (hát chậm/nhanh dần đều)
        if pairs.count >= 5, let fit = Self.fitLine(Array(pairs.suffix(6))) {
            mapping = fit
        } else {
            // Nhảy đột ngột (đoạn nói chuyện, hát lại điệp khúc): chỉ dời, giữ tốc độ
            mapping.offset -= med3
            pairs = Array(pairs.suffix(3))
        }
        return .adjust(mapping)
    }

    /// Đường thẳng video = stretch * lời + offset qua các cặp, nếu chúng thật sự thẳng hàng
    /// (sai lệch tối đa 1 giây) và tốc độ hợp lý (bản live/remix chậm/nhanh không quá ~25%).
    static func fitLine(_ p: [(lyric: Double, video: Double)]) -> Mapping? {
        guard p.count >= 4 else { return nil }
        let span = (p.map(\.lyric).max() ?? 0) - (p.map(\.lyric).min() ?? 0)
        guard span >= 12 else { return nil }
        // Theil–Sen: trung vị độ dốc giữa các cặp, không bị một câu ghép nhầm kéo lệch
        var slopes: [Double] = []
        for i in 0..<p.count { for j in (i + 1)..<p.count where abs(p[j].lyric - p[i].lyric) > 2 {
            slopes.append((p[j].video - p[i].video) / (p[j].lyric - p[i].lyric))
        } }
        guard !slopes.isEmpty else { return nil }
        let s = median(slopes)
        guard (0.8...1.3).contains(s) else { return nil }
        let o = median(p.map { $0.video - s * $0.lyric })
        let residuals = p.map { abs(s * $0.lyric + o - $0.video) }
        guard residuals.filter({ $0 <= 1.0 }).count >= p.count - 1 else { return nil }
        return Mapping(offset: o, stretch: s)
    }

    /// Tên ngôn ngữ của lời theo cách YouTube ghi trong menu Phụ đề (giao diện tiếng Việt và tiếng Anh),
    /// để chọn đúng bản phụ đề khi căn.
    static func captionNames(for lines: [LyricLine]) -> [String] {
        let text = lines.map(\.text).joined(separator: " ")
        var kana = 0, hangul = 0, han = 0, viet = 0, letters = 0
        for u in text.unicodeScalars {
            switch u.value {
            case 0x3040...0x30FF: kana += 1
            case 0xAC00...0xD7AF: hangul += 1
            case 0x4E00...0x9FFF: han += 1
            default: break
            }
            if CharacterSet.letters.contains(u) { letters += 1 }
        }
        let vietMarks = CharacterSet(charactersIn: "ăâđêôơưàảãáạằẳẵắặầẩẫấậèẻẽéẹềểễếệìỉĩíịòỏõóọồổỗốộờởỡớợùủũúụừửữứựỳỷỹýỵ")
        for u in text.lowercased().unicodeScalars where vietMarks.contains(u) { viet += 1 }
        if kana > 0 { return ["tiếng nhật", "japanese", "日本語"] }
        if hangul > 0 { return ["tiếng hàn", "korean", "한국어"] }
        if han > 0 { return ["tiếng trung", "chinese", "中文"] }
        if letters > 0 && Double(viet) / Double(letters) > 0.05 { return ["tiếng việt", "vietnamese"] }
        return ["tiếng anh", "english"]
    }

    /// Tách từ để so: tiếng Việt/Anh theo dấu cách; chữ Hán, kana, Hangul không có dấu cách nên tách từng chữ.
    static func tokens(_ s: String) -> [String] {
        Match.norm(s).split(separator: " ").flatMap { w -> [String] in
            w.unicodeScalars.contains(where: isCJK) ? w.map(String.init) : [String(w)]
        }
    }

    private static func isCJK(_ u: Unicode.Scalar) -> Bool {
        switch u.value {
        case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF: return true
        default: return false
        }
    }

    static func median(_ v: [Double]) -> Double {
        let s = v.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    /// Trung vị và độ phân tán (trung vị của khoảng cách tới trung vị).
    static func medianSpread(_ v: [Double]) -> (Double, Double) {
        let m = median(v)
        return (m, median(v.map { abs($0 - m) }))
    }
}
