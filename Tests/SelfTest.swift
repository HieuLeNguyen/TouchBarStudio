import Foundation
import SwiftUI

// Bộ kiểm thử Barlume. Chạy: ./Tests/run.sh
// Kiểm phần logic không cần Touch Bar: đọc tên bài, so khớp lời, đọc LRC, lọc thể loại,
// căn lời theo phụ đề (mô phỏng nhiều kiểu bản MV/live/remix), chọn nguồn phát, chọn chế độ, vuốt, tô màu code.

var passed = 0
var failures: [String] = []
var group = ""

func section(_ name: String) { group = name; print("▸ \(name)") }

func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { passed += 1 } else {
        let d = detail()
        failures.append("[\(group)] \(name)\(d.isEmpty ? "" : " — \(d)")")
        print("  ✗ \(name)\(d.isEmpty ? "" : " — \(d)")")
    }
}

// MARK: - Đọc tên video thành tên bài + ca sĩ

section("Đọc tên bài")
let yt = "https://www.youtube.com/watch?v=x"
let titleCases: [(String, String, String, String, String)] = [
    // (tên video, tên kênh, url, tên bài mong đợi, ca sĩ mong đợi)
    ("SƠN TÙNG M-TP | CHÚNG TA CỦA HIỆN TẠI | OFFICIAL MUSIC VIDEO", "Sơn Tùng M-TP Official", yt, "CHÚNG TA CỦA HIỆN TẠI", "SƠN TÙNG M-TP"),
    ("Đen ft. MIN - Bài Này Chill Phết (M/V)", "Đen Vâu Official", yt, "Bài Này Chill Phết", "Đen"),
    ("HOÀNG THÙY LINH - SEE TÌNH | OFFICIAL MV", "Hoàng Thùy Linh", yt, "SEE TÌNH", "HOÀNG THÙY LINH"),
    ("Thần Tượng『Oshi no Ko』by YOASOBI「アイドル / Aidoru / Idol」", "Ngô Bắp", yt, "Idol", "YOASOBI"),
    ("Alan Walker - “Faded” (Official Music Video)", "Alan Walker", yt, "Faded", "Alan Walker"),
    ("NGƯỢC LỐI YÊU (LIVE STAGE) - VICKY NHUNG x CHU THÚY QUỲNH | LIVE AT PHÒNG TRÀ BẾN THÀNH", "Phòng Trà Bến Thành", yt, "NGƯỢC LỐI YÊU", "VICKY NHUNG x CHU THÚY QUỲNH"),
    ("BTS (방탄소년단) 'Dynamite' Official MV", "HYBE LABELS", yt, "Dynamite", "BTS"),
    ("Ed Sheeran - Shape of You (Official Music Video)", "Ed Sheeran", yt, "Shape of You", "Ed Sheeran"),
    ("The Weeknd - Blinding Lights (Official Audio)", "TheWeekndVEVO", yt, "Blinding Lights", "The Weeknd"),
    ("Chúng Ta Không Thuộc Về Nhau (Remix) - Sơn Tùng M-TP | Nhạc Trẻ Remix 2024", "Nhạc Remix", yt, "Chúng Ta Không Thuộc Về Nhau (Remix)", "Sơn Tùng M-TP"),
    ("Despacito (Lyrics) - Luis Fonsi ft. Daddy Yankee", "7clouds", yt, "Despacito", "Luis Fonsi"),
    ("Có Chắc Yêu Là Đây [MP3 320kbps]", "Sơn Tùng", yt, "Có Chắc Yêu Là Đây", "Sơn Tùng"),
    ("Blinding Lights (sped up)", "The Weeknd", yt, "Blinding Lights (sped up)", "The Weeknd"),
    ("Bài Này Chill Phết - Đen x MIN", "Kênh Nhạc Chill", yt, "Bài Này Chill Phết", "Đen x MIN"),
    ("SlimV Remix - Waiting For You", "Nhạc Hay", yt, "Waiting For You", "SlimV Remix"),
    ("Lose Yourself", "Eminem", "https://open.spotify.com/track/x", "Lose Yourself", "Eminem"),
    ("(3) Faded - YouTube", "Alan Walker", yt, "Faded", "Alan Walker"),
    ("Kẻ Say Tình - Quốc Thiên | Sáng tác: Lê Cương, 89G Team", "Quốc Thiên Official", yt, "Kẻ Say Tình", "Quốc Thiên"),
    ("NƠI NÀY CÓ ANH | OFFICIAL MUSIC VIDEO | SƠN TÙNG M-TP", "Sơn Tùng M-TP Official", yt, "NƠI NÀY CÓ ANH", "SƠN TÙNG M-TP"),
    ("周杰倫 Jay Chou【告白氣球 Love Confession】Official MV", "周杰倫 Jay Chou", yt, "告白氣球", "周杰倫 Jay Chou"),
    ("YOASOBI「夜に駆ける」Official Music Video", "Ayase / YOASOBI", yt, "夜に駆ける", "YOASOBI"),
]
for (t, ch, u, et, ea) in titleCases {
    let r = TitleCleaner.clean(title: t, artist: ch, url: u)
    check(t, r.title == et && r.artist == ea, "được \"\(r.title)\" / \"\(r.artist)\"")
}

// MARK: - So khớp tên bài, ca sĩ, bản biến thể

section("So khớp lời")
check("trùng sau khi bỏ ngoặc", Match.title("Shape of You", "Shape Of You (Official Video)"))
check("không nhận chữ ngắn nằm trong tên dài", !Match.title("Video", "Trong video này"))
check("trùng phần lớn từ", Match.title("Chúng Ta Của Hiện Tại", "chung ta cua hien tai"))
check("khác bài", !Match.title("Faded", "Alone"))
check("ca sĩ trong nhóm 'x'", Match.artist("Vicky Nhung x Chu Thúy Quỳnh", "Vicky Nhung"))
check("ca sĩ feat", Match.artist("Luis Fonsi feat. Daddy Yankee", "Daddy Yankee"))
check("ca sĩ khác", !Match.artist("Ed Sheeran", "Taylor Swift"))
check("bản sped up cần lời sped up", !Match.sameVariant("Blinding Lights", as: "Blinding Lights (sped up)"))
check("lời sped up hợp bản sped up", Match.sameVariant("Blinding Lights - Sped Up", as: "Blinding Lights (sped up)"))
check("bài thường nhận lời bất kỳ", Match.sameVariant("Blinding Lights (Remix)", as: "Blinding Lights"))
check("bỏ bản acoustic khi nghe bản gốc", !Match.notVariant("Shape of You (Acoustic)", of: "Shape of You"))
check("nhận bản acoustic khi nghe acoustic", Match.notVariant("Shape of You (Acoustic)", of: "Shape of You (Acoustic)"))
check("bỏ bản Concert Edition", !Match.notVariant("See Tình (Vietnamese Concert Edition)", of: "See Tình"))
check("phồn thể khớp giản thể", Match.title("告白氣球", "告白气球") && Match.artist("周杰倫 Jay Chou", "周杰伦"))
check("chuyển phồn thể sang giản thể", Match.simplified("周杰倫") == "周杰伦")
check("chuỗi không có chữ Hán giữ nguyên", Match.simplified("Nơi Này Có Anh") == "Nơi Này Có Anh")
check("bỏ bản piano tiếng Trung", !Match.notVariant("告白氣球 (鋼琴版)", of: "告白氣球"))
check("bỏ bản nhạc nền tiếng Trung", !Match.notVariant("告白气球 (伴奏)", of: "告白气球"))
check("mashup là biến thể", Match.isVariant("Starboy x I Feel It Coming"))
check("bài thường không phải biến thể", !Match.isVariant("Shape of You"))

// MARK: - Đọc file LRC

section("Đọc LRC")
let lrc = """
[ti:Test]
[00:01.00]作词 : Ai đó
[00:12.50]Câu một
[01:02.00][01:30.00]Điệp khúc
[00:05]Câu không có phần lẻ
Composer: X
[00:20.00]
"""
let parsed = LyricsService.parse(lrc)
check("bỏ dòng ghi công", !parsed.contains { $0.text.contains("Ai đó") })
check("một dòng nhiều mốc thành nhiều câu", parsed.filter { $0.text == "Điệp khúc" }.map(\.time) == [62, 90])
check("mốc không có phần lẻ", parsed.contains { $0.time == 5 && $0.text == "Câu không có phần lẻ" })
check("sắp theo thời gian", parsed.map(\.time) == parsed.map(\.time).sorted())
check("giữ dòng trống làm nhạc chờ", parsed.contains { $0.time == 20 && $0.text.isEmpty })

// MARK: - Lọc thể loại YouTube

section("Lọc thể loại")
check("Music là nhạc", MediaSources.isMusic(genre: "Music", url: yt) == true)
check("People & Blogs chưa chắc (kênh remix hay đăng mục này)", MediaSources.isMusic(genre: "People & Blogs", url: yt) == nil)
check("Entertainment chưa chắc", MediaSources.isMusic(genre: "Entertainment", url: yt) == nil)
check("Gaming không phải nhạc", MediaSources.isMusic(genre: "Gaming", url: yt) == false)
check("News không phải nhạc", MediaSources.isMusic(genre: "News & Politics", url: yt) == false)
check("YouTube Music luôn là nhạc", MediaSources.isMusic(genre: "Gaming", url: "https://music.youtube.com/watch?v=x") == true)
check("không có thể loại thì chưa chắc", MediaSources.isMusic(genre: "", url: yt) == nil)
check("trang khác không xét", MediaSources.isMusic(genre: "Gaming", url: "https://zingmp3.vn/x") == nil)

// MARK: - Căn lời theo phụ đề (mô phỏng)

section("Căn lời theo phụ đề")

/// Bộ sinh số giả cố định để lần chạy nào cũng ra cùng kết quả.
struct RNG {
    var s: UInt64
    mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) }
    mutating func gauss(_ sd: Double) -> Double { (next() + next() + next() + next() - 2) * sd * 1.7 }
    mutating func pick<T>(_ a: [T]) -> T { a[Int(next() * Double(a.count)) % a.count] }
}

let vocab = ("mưa rơi ngoài hiên vắng anh ngồi nhớ em từng ngày tháng trôi qua phố cũ đèn vàng góc quen "
    + "giấc mơ xa xôi bàn tay lạnh giá con đường về nhà khói sương mờ cánh chim bay ngang trời ánh trăng "
    + "lời hứa năm xưa giọt nước mắt rơi trái tim đau nụ cười ai kia bóng dáng thân thương mùa thu lá vàng").split(separator: " ").map(String.init)

/// Bài mẫu: `n` câu cách nhau ~4–7 giây, có điệp khúc lặp 3 lần.
func makeSong(_ rng: inout RNG, n: Int = 44) -> [LyricLine] {
    let chorus = (0..<4).map { _ in (0..<7).map { _ in rng.pick(vocab) }.joined(separator: " ") }
    var t = 14.0, out: [LyricLine] = []
    var i = 0
    while out.count < n {
        let isChorus = (i / 6) % 2 == 1 && (i % 6) < 4
        let text = isChorus ? chorus[i % 6] : (0..<7).map { _ in rng.pick(vocab) }.joined(separator: " ")
        out.append(LyricLine(time: t, text: text))
        t += 4 + rng.next() * 3
        i += 1
    }
    return out
}

/// Phụ đề tự động: sai ~20% chữ, thỉnh thoảng một câu rác.
func autoCaption(_ text: String, _ rng: inout RNG, wordError: Double = 0.2) -> String {
    text.split(separator: " ").map { rng.next() < wordError ? rng.pick(["à", "ừ", "thì", "là", "ơi"]) : String($0) }.joined(separator: " ")
}

struct SimResult { var locked = false; var lockError = 0.0; var adjusts = 0; var unstable = false; var inSync = 0; var total = 0 }

/// Chạy mô phỏng: `sung(t)` = lúc ca sĩ hát câu có mốc t trong file lời (nil = câu bị bỏ).
/// Thêm `extra` câu phụ đề (thời điểm, chữ) cho đoạn hát lại/ngoài lời.
/// Đo: sau khi khoá, câu lời hiện cách giọng hát bao nhiêu (≤ 1,2 giây là khớp).
func simulate(_ lines: [LyricLine], follow: Bool, seed: UInt64, jitter: Double = 0.35, wordError: Double = 0.2,
              garbage: Double = 0.1, extra: [(Double, String)] = [], sung: (Double) -> Double?) -> SimResult {
    var rng = RNG(s: seed)
    var a = LyricAligner(lines: lines, follow: follow)
    var map = LyricAligner.Mapping(offset: 0, stretch: 1), r = SimResult()
    var cues: [(Double, String, Double?)] = []   // (thời điểm, chữ, lúc đúng của câu lời này trong lời)
    for ln in lines { if let v = sung(ln.time) { cues.append((v + abs(rng.gauss(jitter)), autoCaption(ln.text, &rng, wordError: wordError), v)) } }
    for (t, txt) in extra { cues.append((t + abs(rng.gauss(jitter)), autoCaption(txt, &rng, wordError: wordError), t)) }
    // Câu rác (tiếng nói, "[Âm nhạc]", nhận dạng sai hẳn)
    let end = (cues.map(\.0).max() ?? 0)
    for _ in 0..<Int(Double(cues.count) * garbage) {
        cues.append((rng.next() * end, (0..<5).map { _ in rng.pick(["ok", "yeah", "âm", "nhạc", "cảm", "ơn", "các", "bạn"]) }.joined(separator: " "), nil))
    }
    cues.sort { $0.0 < $1.0 }
    for (t, txt, truth) in cues {
        switch a.feed(cueTime: t, text: txt) {
        case .lock(let m): map = m; r.locked = true
        case .adjust(let m): map = m; r.adjusts += 1
        case .unstable: r.unstable = true
        case .none: break
        }
        // Đo câu thật (không đo câu rác): câu lời gần nhất có cùng chữ đang hiện lệch bao nhiêu
        if r.locked, let truth {
            let same = lines.filter { lineMatches($0.text, txt) }
            if let best = same.map({ map.time($0.time) - truth }).min(by: { abs($0) < abs($1) }) {
                r.total += 1
                if abs(best) <= 1.2 { r.inSync += 1 }
            }
        }
    }
    if r.locked, let first = lines.first, let v = sung(first.time) { r.lockError = abs(map.time(first.time) - v) }
    return r
}

func lineMatches(_ line: String, _ cue: String) -> Bool {
    let a = LyricAligner.tokens(line), b = Set(LyricAligner.tokens(cue))
    return Double(a.filter { b.contains($0) }.count) / Double(max(1, a.count)) >= 0.6
}

func pct(_ r: SimResult) -> Double { r.total == 0 ? 0 : Double(r.inSync) / Double(r.total) }

for seed: UInt64 in [1, 2, 3, 4, 5] {
    var rng = RNG(s: seed * 977)
    let song = makeSong(&rng)
    let last = song.last!.time

    // 1. MV có đoạn mở đầu 12 giây, cùng nhịp: khoá một lần là đủ
    var r = simulate(song, follow: false, seed: seed) { $0 + 12 }
    check("MV mở đầu 12s (seed \(seed)): khoá đúng", r.locked && r.lockError < 0.8, "khoá=\(r.locked) sai \(String(format: "%.2f", r.lockError))s")

    // 2. Lời sớm hơn giọng 25 giây (MV dài): vẫn khoá đúng dù điệp khúc lặp
    r = simulate(song, follow: false, seed: seed) { $0 + 25 }
    check("MV mở đầu 25s, điệp khúc lặp (seed \(seed))", r.locked && r.lockError < 0.8, "khoá=\(r.locked) sai \(String(format: "%.2f", r.lockError))s")

    // 3. Bản live cùng độ dài nhưng theo dõi: không được chỉnh qua lại vô cớ
    r = simulate(song, follow: true, seed: seed) { $0 + 3 }
    check("theo dõi, không lệch thêm (seed \(seed)): ít chỉnh", r.locked && r.adjusts <= 2 && pct(r) >= 0.85,
          "chỉnh \(r.adjusts) lần, khớp \(Int(pct(r) * 100))%")

    // 4. Bản live hát chậm hơn 12%: lệch tăng dần, phải bám theo
    r = simulate(song, follow: true, seed: seed) { 6 + $0 * 1.12 }
    check("live chậm 12% (seed \(seed)): bám theo", pct(r) >= 0.75, "khớp \(Int(pct(r) * 100))% (\(r.inSync)/\(r.total)), chỉnh \(r.adjusts)")

    // 5. Bản live có đoạn nói chuyện 22 giây giữa bài
    let mid = song[song.count / 2].time
    r = simulate(song, follow: true, seed: seed) { $0 < mid ? $0 + 4 : $0 + 26 }
    check("live có đoạn nói 22s giữa bài (seed \(seed))", pct(r) >= 0.75, "khớp \(Int(pct(r) * 100))% (\(r.inSync)/\(r.total))")

    // 6. Hết lời rồi ca sĩ hát lại điệp khúc (bản live): lời phải quay về điệp khúc
    let chorus = Array(song[6..<10])
    let replay = chorus.enumerated().map { (last + 3 + 25 + Double($0.offset) * 5.5, $0.element.text) }
    r = simulate(song, follow: true, seed: seed, extra: replay) { $0 + 3 }
    check("hát lại điệp khúc sau khi hết lời (seed \(seed))", pct(r) >= 0.8, "khớp \(Int(pct(r) * 100))% (\(r.inSync)/\(r.total))")

    // 7. Phụ đề rất nhiễu: sai 35% chữ, 30% câu rác
    r = simulate(song, follow: false, seed: seed, wordError: 0.35, garbage: 0.3) { $0 + 9 }
    check("phụ đề nhiễu (seed \(seed)): không khoá sai", !r.locked || r.lockError < 0.8, "sai \(String(format: "%.2f", r.lockError))s")

    // 8. Phụ đề khác ngôn ngữ: không được khoá
    var other = RNG(s: seed * 31)
    let english = (0..<40).map { i in LyricLine(time: 10 + Double(i) * 5, text: (0..<6).map { _ in other.pick(["the", "night", "you", "love", "baby", "dance", "fire", "heart", "tonight", "never"]) }.joined(separator: " ")) }
    var a = LyricAligner(lines: song, follow: false)
    let wrongLock = english.contains { if case .lock = a.feed(cueTime: $0.time, text: $0.text) { return true }; return false }
    check("phụ đề tiếng Anh, lời tiếng Việt (seed \(seed)): không khoá", !wrongLock)

    // 9. Phụ đề của bài khác cùng kiểu chữ (cùng bộ từ phổ biến): không được khoá sai
    var rng2 = RNG(s: seed * 7919)
    let otherSong = makeSong(&rng2)
    var b = LyricAligner(lines: song, follow: false)
    var wrong = false
    for ln in otherSong { if case .lock(let m) = b.feed(cueTime: ln.time + 5, text: ln.text) { wrong = abs(m.offset - 5) > 1 } }
    check("phụ đề bài khác (seed \(seed)): không khoá sai", !wrong)
}

// Bản live nhanh hơn 8% và bản remix chậm 20% (giới hạn trên)
for seed: UInt64 in [11, 12, 13] {
    var rng = RNG(s: seed * 977)
    let song = makeSong(&rng)
    var r = simulate(song, follow: true, seed: seed) { 2 + $0 * 0.92 }
    check("live nhanh 8% (seed \(seed))", pct(r) >= 0.75, "khớp \(Int(pct(r) * 100))% (\(r.inSync)/\(r.total))")
    r = simulate(song, follow: true, seed: seed) { 8 + $0 * 1.2 }
    check("remix chậm 20% (seed \(seed))", pct(r) >= 0.7, "khớp \(Int(pct(r) * 100))% (\(r.inSync)/\(r.total))")
    // Bản thu âm đúng nhịp nhưng đánh dấu theo dõi: không được tự đổi tốc độ
    r = simulate(song, follow: true, seed: seed, jitter: 0.6) { $0 + 1 }
    check("đúng nhịp, phụ đề xê dịch nhiều (seed \(seed)): vẫn khớp", pct(r) >= 0.85, "khớp \(Int(pct(r) * 100))%, chỉnh \(r.adjusts)")
}

// Ngôn ngữ không có dấu cách: tiếng Trung, Nhật, Hàn
let cjkSongs: [(String, [String])] = [
    ("tiếng Trung", ["我们的爱情像天空一样", "你说过永远不离开", "月亮代表我的心", "风吹过城市的夜晚", "眼泪落在你的手心", "回忆是一首老歌", "我在等你回来", "时间带走了一切"]),
    ("tiếng Nhật", ["君の名前を呼んでいた", "夜空に光る星のように", "忘れないでこの気持ち", "あの日の約束を胸に", "涙が止まらないよ", "明日へ走り出そう", "風の中で歌っている", "さよならは言わないで"]),
    ("tiếng Hàn", ["너를 사랑해 영원히", "밤하늘의 별처럼 빛나", "다시 만날 그날까지", "눈물이 흘러내려", "기억 속의 너의 미소", "함께 걷던 그 길에서", "내 마음을 알아줘", "꿈속에서 너를 봤어"]),
]
for (name, texts) in cjkSongs {
    let song = texts.enumerated().map { LyricLine(time: 10 + Double($0.offset) * 6, text: $0.element) }
    check("\(name): tách được chữ để so", LyricAligner.tokens(texts[0]).count >= 5)
    var al = LyricAligner(lines: song, follow: false)
    var got: LyricAligner.Mapping?
    for ln in song { if case .lock(let m) = al.feed(cueTime: ln.time + 7.5, text: ln.text) { got = m } }
    check("\(name): căn được lời", got.map { abs($0.offset - 7.5) < 0.3 } ?? false, "được \(String(describing: got))")
}

section("Chọn bản phụ đề theo ngôn ngữ lời")
func lines(_ t: [String]) -> [LyricLine] { t.enumerated().map { LyricLine(time: Double($0.offset) * 5, text: $0.element) } }
check("lời tiếng Việt", LyricAligner.captionNames(for: lines(["Mưa rơi ngoài hiên vắng", "anh ngồi nhớ em từng ngày"])).first == "tiếng việt")
check("lời tiếng Anh", LyricAligner.captionNames(for: lines(["the night is young", "we dance until the morning"])).first == "tiếng anh")
check("lời tiếng Anh có vài chữ có dấu (café)", LyricAligner.captionNames(for: lines(["meet me at the café tonight", "we talk until the morning light"])).first == "tiếng anh")
check("lời tiếng Nhật (có kana)", LyricAligner.captionNames(for: lines(["夜空に光る星のように"])).first == "tiếng nhật")
check("lời tiếng Trung", LyricAligner.captionNames(for: lines(["月亮代表我的心"])).first == "tiếng trung")
check("lời tiếng Hàn", LyricAligner.captionNames(for: lines(["너를 사랑해 영원히"])).first == "tiếng hàn")
check("K-pop lẫn tiếng Anh vẫn là tiếng Hàn", LyricAligner.captionNames(for: lines(["baby you know", "너를 사랑해"])).first == "tiếng hàn")

section("Ước lượng tốc độ")
typealias Pair = (lyric: Double, video: Double)
func pairs(_ f: (Double) -> Double) -> [Pair] {
    (0..<6).map { (i: Int) -> Pair in let l = 20 + Double(i) * 6; return (l, f(l)) }
}
let straight = pairs { 5 + $0 * 1.1 }
let fit = LyricAligner.fitLine(straight)
check("đường thẳng đúng", fit.map { abs($0.stretch - 1.1) < 0.01 && abs($0.offset - 5) < 0.3 } ?? false, "\(String(describing: fit))")
var bent = straight; bent[4].video += 15
check("một câu ghép nhầm không làm lệch", LyricAligner.fitLine(bent).map { abs($0.stretch - 1.1) < 0.02 } ?? false)
let jump = pairs { $0 < 36 ? $0 : $0 + 20 }
check("có cú nhảy thì không coi là đường thẳng", LyricAligner.fitLine(jump) == nil)
check("tốc độ vô lý bị loại", LyricAligner.fitLine(pairs { $0 * 2 }) == nil)
check("quá ít câu", LyricAligner.fitLine(Array(straight.prefix(3))) == nil)

// MARK: - Chọn nguồn khi nhiều nơi cùng phát

section("Chọn nguồn phát")
func snap(_ title: String, url: String, playing: Bool, music: Bool? = nil, tab: Int = 1) -> MediaSnapshot {
    MediaSnapshot(title: title, artist: "", duration: 200, position: 10, isPlaying: playing, artworkURL: nil, nextTitle: nil,
                  source: .chrome(bundleID: "com.google.Chrome", window: 1, tab: tab), isMusic: music, url: url)
}
func spotify(_ playing: Bool) -> MediaSnapshot {
    MediaSnapshot(title: "Spotify bài", artist: "", duration: 200, position: 0, isPlaying: playing, artworkURL: nil, nextTitle: nil, source: .spotify)
}
func key(_ p: SourcePicker.Pick) -> String {
    switch p { case .use(let s): return s.title; case .keep: return "giữ"; case .none: return "không" }
}
let t0 = Date()
var sp = SourcePicker()
let A = snap("A", url: "https://www.youtube.com/watch?v=a", playing: true, tab: 1)
let B = snap("B", url: "https://www.youtube.com/watch?v=b", playing: true, tab: 2)
let Bp = snap("B", url: "https://www.youtube.com/watch?v=b", playing: false, tab: 2)
let G = snap("Game", url: "https://www.youtube.com/watch?v=g", playing: true, music: false, tab: 3)
check("một nguồn", key(sp.pick([A], now: t0, showing: false, lastSeen: t0)) == "A")
check("nguồn mới bật thắng", key(sp.pick([A, B], now: t0 + 10, showing: true, lastSeen: t0)) == "B")
check("không nhảy lại nguồn cũ", key(sp.pick([A, B], now: t0 + 12, showing: true, lastSeen: t0 + 10)) == "B")
check("đọc nhanh một tab không đổi danh sách", { _ = sp.pick([B], now: t0 + 12.5, showing: true, lastSeen: t0 + 12); return sp.playing.count == 2 }())
check("nguồn đang hiện dừng → về nguồn còn phát", key(sp.pick([A, Bp], now: t0 + 14, showing: true, lastSeen: t0 + 12)) == "A")
check("danh sách menu chỉ gồm nguồn đang phát", sp.playing.map(\.key).count == 1)
var sp2 = SourcePicker()
check("bật cùng lúc: app nhạc thắng video", key(sp2.pick([A, spotify(true)], now: t0, showing: false, lastSeen: t0)) == "Spotify bài")
var sp3 = SourcePicker()
check("video game bị bỏ qua", key(sp3.pick([G], now: t0, showing: false, lastSeen: t0)) == "không")
check("video game không cướp nhạc", key(sp3.pick([A, G], now: t0 + 1, showing: false, lastSeen: t0)) == "A")
var sp4 = SourcePicker()
_ = sp4.pick([A, B], now: t0, showing: false, lastSeen: t0)
sp4.pinnedKey = A.key
check("nguồn ghim luôn thắng", key(sp4.pick([A, B], now: t0 + 5, showing: true, lastSeen: t0)) == "A")
check("nguồn ghim đã đóng → tự chọn", key(sp4.pick([B], now: t0 + 6, showing: true, lastSeen: t0 + 5)) == "B" && sp4.pinnedKey == nil)
var sp5 = SourcePicker()
_ = sp5.pick([A], now: t0, showing: false, lastSeen: t0)
check("tải lại trang: giữ vài giây", key(sp5.pick([Bp], now: t0 + 3, showing: true, lastSeen: t0)) == "giữ")
check("không nhảy sang tab đang dừng khi đang hiện", key(sp5.pick([Bp], now: t0 + 8, showing: true, lastSeen: t0)) == "không")
check("chưa hiện gì thì nhận tab đang dừng", key(sp5.pick([Bp], now: t0 + 9, showing: false, lastSeen: t0)) == "B")
var sp6 = SourcePicker()
check("không có gì", key(sp6.pick([], now: t0, showing: false, lastSeen: t0)) == "không")

// MARK: - Chọn chế độ và vuốt

section("Chọn chế độ và vuốt")
let order: [DisplayMode] = [.lyrics, .code, .clock]
check("nghe nhạc + gõ code → theo thứ tự ưu tiên",
      ModeRules.auto(order: order, disabled: [], codeActive: true, musicOn: true, clockWhenIdle: false) == .lyrics)
check("đổi thứ tự → code trước",
      ModeRules.auto(order: [.code, .lyrics, .clock], disabled: [], codeActive: true, musicOn: true, clockWhenIdle: false) == .code)
check("tắt lời bài hát → code",
      ModeRules.auto(order: order, disabled: [.lyrics], codeActive: true, musicOn: true, clockWhenIdle: false) == .code)
check("không có gì → trả Touch Bar",
      ModeRules.auto(order: order, disabled: [], codeActive: false, musicOn: false, clockWhenIdle: false) == nil)
check("giữ đồng hồ khi rảnh",
      ModeRules.auto(order: order, disabled: [], codeActive: false, musicOn: false, clockWhenIdle: true) == .clock)
check("giữ đồng hồ nhưng đồng hồ tắt → trả Touch Bar",
      ModeRules.auto(order: order, disabled: [.clock], codeActive: false, musicOn: false, clockWhenIdle: true) == nil)
check("chỉ nhạc tắt hết → không hiện",
      ModeRules.auto(order: order, disabled: [.lyrics], codeActive: false, musicOn: true, clockWhenIdle: false) == nil)
let all = ModeRules.available(order: order, disabled: [])
check("danh sách vuốt gồm mọi chế độ đang bật", all == order)
check("danh sách vuốt bỏ chế độ tắt", ModeRules.available(order: order, disabled: [.code]) == [.lyrics, .clock])
check("chọn tay được giữ", ModeRules.shown(manual: .code, auto: .lyrics, available: all) == .code)
check("chọn tay đã tắt → tự động", ModeRules.shown(manual: .code, auto: .lyrics, available: [.lyrics, .clock]) == .lyrics)
check("mở tay lúc rảnh → đồng hồ", ModeRules.shown(manual: nil, auto: nil, available: all) == .clock)
check("mở tay lúc rảnh, đồng hồ tắt → chế độ đầu", ModeRules.shown(manual: nil, auto: nil, available: [.lyrics, .code]) == .lyrics)
check("vuốt trái quay vòng", ModeRules.step(all, from: .clock, by: 1) == .lyrics)
check("vuốt phải quay vòng", ModeRules.step(all, from: .lyrics, by: -1) == .clock)
check("một chế độ thì không vuốt", ModeRules.step([.clock], from: .clock, by: 1) == nil)

typealias L = Settings.SwipeLeftAction
typealias R = Settings.SwipeRightAction
let swipeCases: [(Bool, DisplayMode, Bool, L, R, ModeRules.Swipe)] = [
    (false, .lyrics, true, .switchMode, .previousTrack, .previousTrack),
    (true, .lyrics, true, .switchMode, .previousTrack, .mode(.code)),
    (true, .lyrics, true, .nextTrack, .previousTrack, .nextTrack),
    (false, .lyrics, true, .switchMode, .switchMode, .mode(.clock)),
    (false, .lyrics, false, .switchMode, .previousTrack, .mode(.clock)),   // chưa có bài: vuốt đổi chế độ
    (true, .lyrics, false, .nextTrack, .previousTrack, .mode(.code)),
    (false, .clock, true, .switchMode, .previousTrack, .mode(.code)),      // đồng hồ: vuốt phải về chế độ trước
    (true, .clock, true, .nextTrack, .previousTrack, .mode(.lyrics)),      // đồng hồ: không điều khiển bài
    (true, .code, true, .switchMode, .previousTrack, .mode(.clock)),
    (false, .code, true, .switchMode, .previousTrack, .mode(.lyrics)),
]
for (left, mode, has, la, ra, want) in swipeCases {
    let got = ModeRules.swipe(left: left, mode: mode, hasTrack: has, leftAction: la, rightAction: ra, list: all)
    check("vuốt \(left ? "trái" : "phải") ở \(mode.rawValue)\(has ? "" : " (chưa có bài)") [\(la.rawValue)/\(ra.rawValue)]", got == want, "được \(got)")
}

// MARK: - Claude

section("Linh vật Claude")
/// Chạy chuỗi mẫu CPU (mỗi mẫu cách 0,5 giây), trả về trạng thái sau từng mẫu.
func runClaude(_ cpu: [Double]) -> (ClaudeActivity, [ClaudeActivity.State]) {
    var c = ClaudeActivity(), out: [ClaudeActivity.State] = []
    for (i, v) in cpu.enumerated() { c.feed(cpu: v, at: t0 + Double(i) * 0.5); out.append(c.state) }
    return (c, out)
}
check("rảnh thì nghỉ", runClaude(Array(repeating: 2, count: 20)).1.allSatisfy { $0 == .idle })
check("một cú giật CPU lẻ không bật", !runClaude([2, 2, 60, 2, 2, 2, 2, 2]).1.contains(.thinking))
let reply = Array(repeating: 1.0, count: 4) + Array(repeating: 30.0, count: 20) + Array(repeating: 1.0, count: 12)
let (cr, states) = runClaude(reply)
check("đang trả lời → nghĩ", states[8] == .thinking, "\(states[8])")
check("bật trong ~1,5 giây", states.firstIndex(of: .thinking).map { $0 <= 8 } ?? false, "mẫu \(String(describing: states.firstIndex(of: .thinking)))")
check("trả lời xong → xong", states.contains(.done))
check("không tắt giữa chừng khi CPU dao động", { () -> Bool in
    let wobble = (0..<30).map { i -> Double in i < 4 ? 1 : (i % 3 == 0 ? 6 : 25) }
    let st = runClaude(wobble).1
    guard let f = st.firstIndex(of: .thinking) else { return false }
    return st[f...].allSatisfy { $0 == .thinking }
}())
check("thời gian đã nghĩ hợp lý", { let e = cr.elapsed(at: t0 + 100); return e > 9 && e < 13 }(), "\(cr.elapsed(at: t0 + 100))")
check("xong một lúc thì về nghỉ", runClaude(reply + Array(repeating: 1.0, count: 12)).1.last == .idle)
check("hỏi tiếp ngay khi đang mừng xong → nghĩ lại", runClaude(reply + Array(repeating: 30.0, count: 6)).1.last == .thinking)
check("Claude đang trả lời chen trước lời bài hát (mặc định)",
      ModeRules.auto(order: [.claude, .lyrics, .code, .clock], disabled: [], codeActive: false, musicOn: true, clockWhenIdle: false, claudeActive: true) == .claude)
check("Claude xếp sau lời bài hát thì không chen",
      ModeRules.auto(order: [.lyrics, .claude, .code, .clock], disabled: [], codeActive: false, musicOn: true, clockWhenIdle: false, claudeActive: true) == .lyrics)
check("tắt chế độ Claude", ModeRules.auto(order: [.claude, .lyrics], disabled: [.claude], codeActive: false, musicOn: false, clockWhenIdle: false, claudeActive: true) == nil)
check("Claude chỉ hiện khi đang trả lời", ModeRules.auto(order: [.claude, .lyrics], disabled: [], codeActive: false, musicOn: true, clockWhenIdle: false, claudeActive: false) == .lyrics)
check("nhận tiến trình Claude Code", ClaudeWatcher.isClaude("/Users/x/Library/Application Support/Claude/claude-code/2.1/claude.app/Contents/MacOS/claude"))
check("nhận phần hiển thị chat của app Claude", ClaudeWatcher.isClaude("/Applications/Claude.app/Contents/Frameworks/Claude Helper (Renderer).app/Contents/MacOS/Claude Helper (Renderer)"))
check("bỏ tiến trình phụ của Claude", !ClaudeWatcher.isClaude("/Applications/Claude.app/Contents/Frameworks/Electron Framework.framework/Helpers/chrome_crashpad_handler"))
check("bỏ app khác", !ClaudeWatcher.isClaude("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"))

// MARK: - Chữ chạy tên bài

section("Chữ chạy tên bài")
check("tên vừa chỗ thì đứng yên", Marquee.shift(textWidth: 300, available: 500, time: 12.3) == 0)
let longW: CGFloat = 900, room: CGFloat = 500
let cycle = Marquee.pause + Double((longW + Marquee.gap) / Marquee.speed)
check("tên dài: dừng ở đầu để đọc", Marquee.shift(textWidth: longW, available: room, time: cycle * 3 + 1) == 0)
check("tên dài: sau đó chạy sang trái", Marquee.shift(textWidth: longW, available: room, time: cycle * 3 + Marquee.pause + 2) > 50)
check("chạy đều theo thời gian", abs(Marquee.shift(textWidth: longW, available: room, time: Marquee.pause + 3) - Marquee.speed * 3) < 0.01)
check("hết vòng nối liền đầu tên (không giật)", abs(Marquee.shift(textWidth: longW, available: room, time: cycle - 0.0001) - (longW + Marquee.gap)) < 0.1)
check("vòng mới bắt đầu lại từ đầu tên", Marquee.shift(textWidth: longW, available: room, time: cycle + 0.01) == 0)

// MARK: - Tập trung & nghỉ

section("Tập trung (Pomodoro)")
var fc = FocusClock()
fc.work = 25 * 60; fc.shortBreak = 5 * 60; fc.longBreak = 15 * 60; fc.rounds = 2
check("chưa bắt đầu", !fc.running && fc.remaining(at: t0) == 0)
fc.start(at: t0)
check("bắt đầu: tập trung 25 phút", fc.phase == .work && fc.remaining(at: t0) == 1500)
check("đếm lùi đúng", abs(fc.remaining(at: t0 + 600) - 900) < 0.01 && abs(fc.progress(at: t0 + 750) - 0.5) < 0.001)
fc.togglePause(at: t0 + 600)
check("tạm dừng giữ nguyên giờ còn lại", fc.paused && fc.remaining(at: t0 + 5000) == 900)
check("đang dừng thì không tự sang giai đoạn", fc.tick(at: t0 + 9000) == nil)
fc.togglePause(at: t0 + 700)
check("tiếp tục từ chỗ dừng", !fc.paused && abs(fc.remaining(at: t0 + 700) - 900) < 0.01)
// Tạm dừng 100 giây nên giờ kết thúc lùi tới t0 + 1600; máy kiểm tra trễ 50 giây (t0 + 1650)
check("hết giờ → nghỉ ngắn", fc.tick(at: t0 + 1650) == .shortBreak && fc.round == 1)
check("không trôi giờ: nghỉ tính từ lúc hết giờ, không từ lúc kiểm tra", abs(fc.remaining(at: t0 + 1650) - 250) < 0.01)
check("hết nghỉ → lượt 2", fc.tick(at: t0 + 1900) == .work && fc.round == 2)
fc.skip(at: t0 + 2000)
check("đủ lượt → nghỉ dài", fc.phase == .longBreak && fc.remaining(at: t0 + 2000) == 900)
fc.skip(at: t0 + 2100)
check("sau nghỉ dài → vòng mới", fc.phase == .work && fc.round == 1)
fc.stop()
check("dừng hẳn", !fc.running && fc.endsAt == nil)
var fc2 = FocusClock()
fc2.togglePause(at: t0)
check("chạm khi chưa chạy → bắt đầu", fc2.phase == .work)
check("Tập trung đang chạy được ưu tiên trước nhạc",
      ModeRules.auto(order: [.claude, .focus, .lyrics, .code, .clock], disabled: [], codeActive: false, musicOn: true, clockWhenIdle: false, focusActive: true) == .focus)
check("Claude đang trả lời vẫn trước Tập trung (mặc định)",
      ModeRules.auto(order: [.claude, .focus, .lyrics], disabled: [], codeActive: false, musicOn: false, clockWhenIdle: false, claudeActive: true, focusActive: true) == .claude)

section("Độ hợp lý của bộ thời gian tập trung")
for p in FocusPlan.presets {
    let r = p.plan.evaluate()
    check("mẫu \(p.name) không bị chê nặng (\(r.score)%)", r.score >= 75 && !r.issues.contains { $0.penalty >= 20 })
}
check("Pomodoro chuẩn: rất hợp lý", FocusPlan(work: 25, shortBreak: 5, longBreak: 15, rounds: 4).evaluate().score >= 95)
let marathon = FocusPlan(work: 150, shortBreak: 5, longBreak: 10, rounds: 4).evaluate()
check("làm 150 phút, nghỉ 5: chưa hợp lý", marathon.score < 65 && marathon.issues.contains { $0.kind == .tooLong } && marathon.issues.contains { $0.kind == .restTooLittle })
let lazy = FocusPlan(work: 20, shortBreak: 20, longBreak: 30, rounds: 4).evaluate()
check("nghỉ bằng thời gian làm: báo nghỉ quá nhiều", lazy.score < 65 && lazy.issues.contains { $0.kind == .restTooMuch })
let choppy = FocusPlan(work: 8, shortBreak: 2, longBreak: 10, rounds: 6).evaluate()
check("phiên 8 phút: báo quá ngắn, dễ gián đoạn", choppy.issues.contains { $0.kind == .tooShort && $0.penalty >= 20 })
check("nghỉ dài ngắn hơn 2 lần nghỉ ngắn: báo", FocusPlan(work: 50, shortBreak: 10, longBreak: 15, rounds: 3).evaluate().issues.contains { $0.kind == .longBreak })
check("điểm trong 0–100", FocusPlan(work: 5, shortBreak: 45, longBreak: 5, rounds: 8).evaluate().score >= 0)
for w in stride(from: 5, through: 180, by: 15) {
    let sug = FocusPlan(work: w, shortBreak: 1, longBreak: 5, rounds: 8).suggested()
    check("tự tính từ \(w) phút → \(sug.work)/\(sug.shortBreak)/\(sug.longBreak)×\(sug.rounds) hợp lý", sug.evaluate().score >= 85, "\(sug.evaluate().score)%")
}
check("tự tính giữ gần độ dài người dùng muốn", FocusPlan(work: 45, shortBreak: 1, longBreak: 5, rounds: 8).suggested().work == 45)
let cyc = FocusPlan(work: 25, shortBreak: 5, longBreak: 15, rounds: 4)
check("một vòng Pomodoro = 130 phút, làm 77%", cyc.cycleMinutes == 130 && abs(cyc.workShare - 100.0 / 130) < 1e-9)

section("Thống kê tập trung hôm nay")
var day = FocusDay(); day.workSeconds = 3600; day.pauses = 6
check("tạm dừng nhiều: báo gián đoạn", day.notes().contains { $0.contains("gián đoạn") })
var day2 = FocusDay(); day2.workSeconds = 3 * 3600; day2.restSeconds = 600
check("làm 3 giờ nghỉ 10 phút: nhắc nghỉ", day2.notes().contains { $0.contains("nghỉ chưa tới 10%") })
var day3 = FocusDay(); day3.workSeconds = 3000; day3.restSeconds = 600; day3.pauses = 1
check("dùng hợp lý: không nhắc gì", day3.notes().isEmpty)
check("lưu và đọc lại", FocusDay(day.array) == day)

section("Băng chuyền ảnh nền")
check("1 ảnh phủ cả thanh", Carousel.tileWidth(count: 1, barWidth: 1004) == 1004)
check("2 ảnh mỗi ảnh nửa thanh", Carousel.tileWidth(count: 2, barWidth: 1004) == 502)
check("nhiều ảnh không hẹp hơn 240 điểm", Carousel.tileWidth(count: 12, barWidth: 1004) == 240)
let tile: CGFloat = 251
check("chạy đều theo thời gian", abs(Carousel.shift(count: 4, tile: tile, speed: 20, time: 3) - 60) < 1e-6)
check("hết vòng nối liền về đầu", Carousel.shift(count: 4, tile: tile, speed: 20, time: Double(4 * tile) / 20) < 1e-6)
check("không có ảnh thì đứng yên", Carousel.shift(count: 0, tile: tile, speed: 20, time: 5) == 0)

// MARK: - Vùng cắt nền

section("Vùng cắt nền")
let bar = CGSize(width: Bar.width, height: Bar.height)
let photo = CGSize(width: 4000, height: 3000)
let r0 = Crop.rect(media: photo, bar: bar, crop: Crop())
check("đúng tỉ lệ Touch Bar", abs((r0.width * photo.width) / (r0.height * photo.height) - bar.width / bar.height) < 0.01)
check("phóng 1 lấy hết chiều ngang, ở giữa", abs(r0.width - 1) < 1e-6 && abs(r0.midY - 0.5) < 1e-6)
let top = Crop.rect(media: photo, bar: bar, crop: Crop(x: 0.5, y: 0, zoom: 1))
check("kéo lên sát mép trên không ra ngoài ảnh", abs(top.minY) < 1e-6)
let z = Crop.rect(media: photo, bar: bar, crop: Crop(x: 0.9, y: 0.9, zoom: 3))
check("phóng 3: khung nhỏ lại 3 lần", abs(z.width - 1.0 / 3) < 1e-6)
check("phóng to vẫn nằm trong ảnh", z.maxX <= 1 + 1e-6 && z.maxY <= 1 + 1e-6 && z.minX >= 0 && z.minY >= 0)
let strip = Crop.rect(media: CGSize(width: 2170, height: 60), bar: bar, crop: Crop())
check("nền dải sẵn (dẹt hơn Touch Bar một chút): lấy hết chiều cao, gần hết chiều ngang", abs(strip.height - 1) < 1e-6 && strip.width > 0.9)
let ultraWide = Crop.rect(media: CGSize(width: 8000, height: 100), bar: bar, crop: Crop())
check("ảnh còn dẹt hơn Touch Bar: lấy hết chiều cao", abs(ultraWide.height - 1) < 1e-6 && ultraWide.width < 1)

// MARK: - Linh vật, sticker

section("Linh vật và sticker")
for m in Mascot.all {
    check("\(m.name): hình 14×8 ô", m.rows.count == 8 && m.rows.allSatisfy { $0.count == Mascot.cols })
}
check("15 linh vật có sẵn, id khác nhau", Mascot.all.count == 15 && Set(Mascot.all.map(\.id)).count == 15)
for m in Mascot.all {
    let used = Set(m.rows.joined()).subtracting(".obh")
    check("\(m.name): ký hiệu riêng đều có màu", used.isSubset(of: Set(m.extra.keys)), "\(used)")
    check("\(m.name): mắt, chân nằm trong khung", m.eyeX.allSatisfy { (0..<Mascot.cols).contains($0) } && (0...6).contains(m.eyeY)
          && (m.legX ?? [0, 1]).allSatisfy { (0..<Mascot.cols).contains($0) })
}
check("id lạ → Mochi", Mascot.find("không có").id == "mochi")

/// Ảnh thử: hình tròn đỏ trên nền trong suốt.
func circleImage(_ w: Int, _ h: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: w, height: h))
    return ctx.makeImage()!
}
let grid = PhotoMascot.pixelGrid(circleImage(200, 200), cols: 14, rows: 10)
check("linh vật từ ảnh: lưới 14×10", grid?.count == 10 && grid?.first?.count == 14)
check("góc ngoài hình tròn bỏ trống, giữa có màu", grid.map { $0[0][0] == nil && $0[5][7] != nil } ?? false)
check("đặt sát đáy, căn giữa ngang", grid.map { $0[9][7] != nil && $0[5][0] == nil } ?? false)
let st = Sticker.render(circleImage(120, 160), border: 3, borderColor: .white, text: "Hi", textColor: .systemPink)
check("sticker cao đúng 60 px", st?.height == 60)
let stNoText = Sticker.render(circleImage(120, 160), border: 0, borderColor: .white, text: "", textColor: .white)
check("có chữ thì sticker rộng hơn", (st?.width ?? 0) > (stNoText?.width ?? 0) + 20)
check("không viền, không chữ: chỉ rộng bằng chủ thể", stNoText.map { $0.width < 50 } ?? false)

// MARK: - Code

section("Code")
check("nhận ngôn ngữ theo đuôi file", Language(fileName: "App.swift") == .swift && Language(fileName: "x.tsx") == .ts && Language(fileName: "README") == .plain)
let toks = Highlighter.tokens("let total = price * 2 // tổng", .swift)
check("từ khoá có màu", toks.contains { $0.0 == "let" && $0.1 == CodeColor.keyword })
check("số có màu", toks.contains { $0.0 == "2" && $0.1 == CodeColor.number })
check("chú thích tới hết dòng", toks.last?.0 == "// tổng")
let strToks = Highlighter.tokens(#"print("a \"b\" c")"#, .swift)
check("chuỗi có dấu nháy thoát", strToks.contains { $0.0 == #""a \"b\" c""# && $0.1 == CodeColor.string })
check("dòng trống", Highlighter.tokens("", .swift).isEmpty)

// MARK: - Nền theo chế độ

section("Nền theo từng chế độ")
do {
    let have: Set<String> = ["bundled:aurora", "/u/a.jpg"]
    func pick(_ o: String?, show: Bool = true, bg: String = "bundled:aurora", mode: Settings.BackgroundMode = .single) -> Settings.BackdropChoice {
        Settings.resolveBackdrop(override: o, showBackground: show, background: bg, backgroundMode: mode) { have.contains($0) }
    }
    check("không đặt riêng: theo nền chung", pick(nil) == .media("bundled:aurora") && pick("") == .media("bundled:aurora"))
    check("nền chung là băng chuyền", pick(nil, mode: .carousel) == .carousel)
    check("nền chung đen", pick(nil, bg: "") == .none)
    check("chế độ tắt nền", pick("none") == .none && pick("none", mode: .carousel) == .none)
    check("chế độ dùng nền riêng", pick("/u/a.jpg") == .media("/u/a.jpg"))
    check("chế độ dùng băng chuyền dù nền chung là một ảnh", pick("carousel") == .carousel)
    check("nền riêng đã xoá: quay về nền chung", pick("/u/deleted.jpg") == .media("bundled:aurora"))
    check("nền chung đã xoá: đen", pick(nil, bg: "/u/gone.png") == .none)
    check("công tắc Hiện nền tắt: mọi chế độ đen", pick("/u/a.jpg", show: false) == .none && pick("carousel", show: false) == .none)
}

// MARK: - Hiệu năng

section("Hiệu năng ảnh và chữ")
do {
    // Ảnh lớn 4000×3000: kết quả phải đúng cỡ thanh, không giữ ảnh gốc
    let big = CGContext(data: nil, width: 4000, height: 3000, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    big.setFillColor(NSColor.red.cgColor); big.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000))
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("tbs-big-\(getpid()).png")
    try! NSBitmapImageRep(cgImage: big.makeImage()!).representation(using: .png, properties: [:])!.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    check("đọc cỡ ảnh không cần giải mã", ImageLoad.pixelSize(url) == CGSize(width: 4000, height: 3000))
    let bar = ImageLoad.cropped(url, crop: Crop(), pixels: CGSize(width: 2008, height: 60))
    check("ảnh nền cắt sẵn đúng cỡ thanh 2008×60", bar?.width == 2008 && bar?.height == 60)
    let zoomed = ImageLoad.cropped(url, crop: Crop(x: 0.9, y: 0.1, zoom: 3), pixels: CGSize(width: 2008, height: 60))
    check("phóng to, lệch góc vẫn đúng cỡ", zoomed?.width == 2008 && zoomed?.height == 60)
    let thumb = ImageLoad.thumbnail(url, maxPixel: 720)
    check("ảnh xem trước thu nhỏ còn 720 px", thumb.map { max($0.width, $0.height) == 720 } ?? false)
    check("ảnh hỏng trả về nil", ImageLoad.cropped(URL(fileURLWithPath: "/nonexistent.png"), crop: Crop(), pixels: CGSize(width: 10, height: 10)) == nil)
}
let e1 = TextCache.entry("Claude đang suy nghĩ", BarFont(size: 14, weight: .semibold), .white)
let e2 = TextCache.entry("Claude đang suy nghĩ", BarFont(size: 14, weight: .semibold), .white)
let e3 = TextCache.entry("Claude đang suy nghĩ...", BarFont(size: 14, weight: .semibold), .white)
check("chữ đệm có độ rộng", e1.size.width > 50 && e1.size.height > 10)
check("cùng chữ dùng lại bản đệm", e1.size == e2.size)
check("thêm dấu chấm thì rộng hơn", e3.size.width > e1.size.width)
check("số đều nhau: 11:11 rộng bằng 00:00",
      TextCache.entry("11:11", BarFont(size: 19, weight: .semibold, design: .rounded, monoDigits: true), .white).size.width
      == TextCache.entry("00:00", BarFont(size: 19, weight: .semibold, design: .rounded, monoDigits: true), .white).size.width)

// MARK: - Bảo mật

section("Chạm và vuốt trên thanh")
do {
    let W: CGFloat = 1004, edge = W - 10
    func run(_ xs: [CGFloat], scrub: Bool = true) -> [BarGesture.Action] {
        var g = BarGesture(width: W, hideWidth: 30)
        g.begin(at: xs[0], scrubEnabled: scrub)
        var out = xs.dropFirst().compactMap { g.move(to: $0) }
        if let e = g.end() { out.append(e) }
        return out
    }
    check("chạm › rồi nhấc tay: ẩn thanh", run([edge]) == [.hide])
    check("chạm › trượt nhẹ (< 12 điểm): vẫn là bấm ›", run([edge, edge - 6]) == [.hide])
    check("vuốt trái bắt đầu từ ›: đổi chế độ, không ẩn thanh", run([edge, edge - 20, edge - 60, edge - 120], scrub: false) == [.swipeLeft])
    check("vuốt trái từ › khi đang hiện lời: không ẩn thanh", !run([edge, edge - 20, edge - 60, edge - 120]).contains(.hide))
    check("chạm vùng nhạc: tap", run([200]) == [.tap])
    check("vuốt phải vùng nhạc", run([200, 260]) == [.swipeRight])
    check("vuốt trái vùng nhạc", run([300, 240]) == [.swipeLeft])
    check("kéo vùng đồng hồ: chỉnh lệch", run([800, 830]) == [.scrub(2)])
    check("vùng đồng hồ khi không hiện lời: vuốt như vùng nhạc", run([800, 740], scrub: false) == [.swipeLeft])
}

section("Nền có sẵn")
for (file, name) in Backdrop.bundledNames {
    let dir = URL(fileURLWithPath: "Resources/Backgrounds")
    check("\(name): có video", FileManager.default.fileExists(atPath: dir.appendingPathComponent(file + ".mp4").path))
    check("\(name): có ảnh xem trước", FileManager.default.fileExists(atPath: dir.appendingPathComponent(file + ".jpg").path))
}
check("13 nền có sẵn, tên tệp khác nhau", Backdrop.bundledNames.count == 13 && Set(Backdrop.bundledNames.map(\.0)).count == 13)

section("Xoá thứ người dùng thêm")
MainActor.assumeIsolated {
    let d = UserDefaults.standard
    let before = NowPlaying.savedOffsetCount
    d.set(1.5, forKey: "offset.test-a"); d.set(-2.0, forKey: "offset.test-b")
    check("đếm độ lệch đã lưu", NowPlaying.savedOffsetCount == before + 2)
    let np = NowPlaying()
    np.clearAllOffsets()
    check("xoá hết độ lệch đã lưu", NowPlaying.savedOffsetCount == 0)
    check("bài đang phát về khớp nhạc", np.lyricOffset == 0)
}

section("Bảo mật")
check("ảnh bìa https ngoài được nhận", TitleCleaner.safeArtwork("https://i.ytimg.com/vi/x/mq.jpg") != nil)
for bad in ["file:///etc/passwd", "http://example.com/a.jpg", "https://localhost/a.png", "https://127.0.0.1/a",
            "https://192.168.1.1/a", "https://10.0.0.5/a", "https://172.20.0.1/a", "https://169.254.169.254/latest",
            "https://[::1]/a", "https://router/a", "https://printer.local/a", "javascript:alert(1)", "data:image/png;base64,AA", ""] {
    check("chặn ảnh bìa \(bad)", TitleCleaner.safeArtwork(bad) == nil)
}
check("tên sticker có ../ bị bỏ", Sticker.url(named: "../../Backgrounds/x.png") == nil && Sticker.url(named: "/etc/hosts") == nil)
check("tên sticker không phải png bị bỏ", Sticker.url(named: "a.txt") == nil && Sticker.url(named: "") == nil)

// MARK: - Cắm / rút sạc

section("Cắm và rút sạc")
let now0 = Date()
let onBattery = PowerRules.Reading(onAC: false, percent: 64, charging: false)
let onAC = PowerRules.Reading(onAC: true, percent: 64, charging: true)
check("lần đọc đầu không báo", PowerRules.event(from: nil, to: onAC, at: now0) == nil)
check("cắm sạc thì báo cắm", PowerRules.event(from: onBattery, to: onAC, at: now0)?.plugged == true)
check("rút sạc thì báo rút", PowerRules.event(from: onAC, to: onBattery, at: now0).map { !$0.plugged && $0.percent == 64 } == true)
check("pin nhích lên không báo", PowerRules.event(from: onAC, to: PowerRules.Reading(onAC: true, percent: 65, charging: true), at: now0) == nil)
check("máy không có pin không báo",
      PowerRules.event(from: PowerRules.Reading(onAC: false, percent: nil, charging: false),
                       to: PowerRules.Reading(onAC: true, percent: nil, charging: false), at: now0) == nil)
check("mức pin ngoài 0…100 được kẹp lại",
      PowerRules.event(from: onBattery, to: PowerRules.Reading(onAC: true, percent: 104, charging: false), at: now0)?.percent == 100)
check("đọc được nguồn điện của máy này", PowerWatcher.read() != nil)

section("Cài từ file .dmg")
check("chạy trong ổ .dmg bị nhận ra", Permissions.runningFromDiskImage("/Volumes/Barlume 0.3/Barlume.app"))
check("bản macOS chép tạm bị nhận ra",
      Permissions.runningFromDiskImage("/private/var/folders/x/T/AppTranslocation/ABC/d/Barlume.app"))
check("chạy từ Applications là đúng chỗ", !Permissions.runningFromDiskImage("/Applications/Barlume.app"))

// MARK: - Kết quả

print("")
if failures.isEmpty {
    print("✅ \(passed) kiểm tra đều đạt")
    exit(0)
} else {
    print("❌ \(failures.count) lỗi / \(passed + failures.count) kiểm tra")
    for f in failures { print("  - \(f)") }
    exit(1)
}
