import Foundation

/// So khớp tên bài / ca sĩ giữa video đang phát và bản lời tìm được.
enum Match {
    /// Chữ thường, bỏ dấu (kể cả đ), bỏ phần trong ngoặc, chỉ giữ chữ và số.
    static func norm(_ s: String) -> String {
        var t = simplified(s).lowercased().replacingOccurrences(of: "đ", with: "d")
        t = t.replacingOccurrences(of: #"[\(\[【].*?[\)\]】]"#, with: " ", options: .regularExpression)
        t = t.folding(options: .diacriticInsensitive, locale: nil)
        t = t.replacingOccurrences(of: #"[^a-z0-9\p{L}]+"#, with: " ", options: .regularExpression)
        return t.split(separator: " ").joined(separator: " ")
    }

    /// Chữ Hán phồn thể → giản thể (告白氣球 → 告白气球), để so với kho lời dùng giản thể. Chuỗi không có chữ Hán giữ nguyên.
    static func simplified(_ s: String) -> String {
        guard s.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) else { return s }
        return s.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? s
    }

    private static func tokens(_ s: String) -> Set<String> {
        Set(norm(s).split(separator: " ").map(String.init))
    }

    /// Tên bài khớp: trùng sau khi chuẩn hoá, chứa nhau, hoặc trùng phần lớn từ.
    static func title(_ query: String, _ candidate: String) -> Bool {
        let q = norm(query), c = norm(candidate)
        guard !q.isEmpty, !c.isEmpty else { return false }
        if q == c { return true }
        // Chứa nhau chỉ tính khi phần ngắn dài ít nhất 60% phần dài
        // (tránh "video" khớp với "trong video nay")
        let shorter = min(q.count, c.count), longer = max(q.count, c.count)
        if shorter >= 4 && Double(shorter) >= Double(longer) * 0.6 && (q.contains(c) || c.contains(q)) { return true }
        let a = tokens(query), b = tokens(candidate)
        let common = Double(a.intersection(b).count)
        return common / Double(max(a.count, b.count)) >= 0.7
    }

    /// Ca sĩ khớp nếu có chung ít nhất một tên (tách theo dấu phẩy, &, x, feat).
    static func artist(_ query: String, _ candidate: String) -> Bool {
        let split: (String) -> [String] = { s in
            norm(s.replacingOccurrences(of: #"(?i)\s+(x|feat\.?|ft\.?|and|với)\s+|[,&/]"#, with: "|", options: .regularExpression))
                .isEmpty ? [] : s.replacingOccurrences(of: #"(?i)\s+(x|feat\.?|ft\.?|and|với)\s+|[,&/]"#, with: "|", options: .regularExpression)
                    .split(separator: "|").map { norm(String($0)) }.filter { !$0.isEmpty }
        }
        let a = split(query), b = split(candidate)
        guard !a.isEmpty, !b.isEmpty else { return false }
        return a.contains { x in b.contains { y in x == y || x.contains(y) || y.contains(x) } }
    }

    /// Tên bài là bản đã đổi nhịp/độ dài so với bản gốc.
    static func isVariant(_ title: String) -> Bool {
        let t = title.lowercased()
        // " x " giữa hai tên bài là bản ghép (mashup), ví dụ "Starboy x I Feel It Coming"
        return ["remix", "sped up", "speed up", "slowed", "nightcore", "tik tok", "tiktok", "mashup"].contains { t.contains($0) }
            || t.range(of: #"\s+x\s+"#, options: .regularExpression) != nil
    }

    /// Các từ cho biết bản đã đổi nhịp có trong tên.
    static func variantWords(_ title: String) -> Set<String> {
        let t = title.lowercased()
        var out = Set(["remix", "sped up", "speed up", "slowed", "nightcore", "mashup"].filter { t.contains($0) })
        if t.contains("tik tok") || t.contains("tiktok") { out.insert("tiktok") }
        return out
    }

    /// Bản lời có cùng loại biến thể với bài đang phát (remix thì lời cũng phải của bản remix).
    static func sameVariant(_ candidate: String, as query: String) -> Bool {
        let q = variantWords(query)
        guard !q.isEmpty else { return true }
        let c = variantWords(candidate.replacingOccurrences(of: "TikTok", with: "tiktok"))
        return !q.intersection(c).isEmpty
    }

    /// Bỏ bản remix/cover/beat… khi bài đang phát không phải bản đó.
    static func notVariant(_ candidate: String, of query: String) -> Bool {
        let c = simplified(candidate).lowercased(), q = simplified(query).lowercased()
        return ["remix", "cover", "instrumental", "beat", "karaoke", "sped up", "slowed", "acoustic", "live", "lofi", "lo-fi",
                "concert", "edition", "piano", "guitar", "orchestra", "unplugged",
                // Bản biến thể ghi bằng chữ Hán (đã chuyển giản thể): piano, nhạc nền, không lời, live, cover, DJ, nữ/nam
                "钢琴", "伴奏", "纯音乐", "现场", "翻唱", "dj版", "女版", "男版", "吉他"]
            .allSatisfy { !c.contains($0) || q.contains($0) }
    }
}
