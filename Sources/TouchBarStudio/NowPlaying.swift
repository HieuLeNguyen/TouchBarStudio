import Foundation
import Combine

extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) }
}

/// Trạng thái bài đang phát, dùng chung cho Touch Bar và cửa sổ xem trước.
@MainActor
final class NowPlaying: ObservableObject {
    @Published private(set) var title = ""
    @Published private(set) var artist = ""
    @Published private(set) var duration: Double = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var artworkURL: URL?
    @Published private(set) var nextTitle: String?
    @Published private(set) var lyrics: [LyricLine] = []
    @Published private(set) var lyricsLoading = false
    @Published private(set) var hasTrack = false

    private(set) var source: MediaSource?
    private(set) var url: String?
    private var anchorPosition: Double = 0
    private var anchorDate = Date()
    private(set) var lastPlayingDate = Date.distantPast

    private let lyricsService = LyricsService()
    private let pollQueue = DispatchQueue(label: "nowplaying.poll", qos: .userInitiated)
    private var timer: Timer?
    private var polling = false
    private var trackKey = ""

    /// Tốc độ phát (YouTube cho chỉnh 0,25x–2x).
    private var rate: Double = 1
    /// Hệ số kéo dần cho khớp (1 = không kéo). Lệch nhỏ thì chạy nhanh/chậm hơn 1 chút
    /// trong khoảng 1 giây thay vì nhảy cóc, nên chữ không bị khựng.
    private var slew: Double = 1

    /// Vị trí phát hiện tại, nội suy giữa các lần đọc để chữ chạy mượt.
    func position(at date: Date = Date()) -> Double {
        guard isPlaying else { return anchorPosition }
        return min(duration > 0 ? duration : .infinity, anchorPosition + date.timeIntervalSince(anchorDate) * rate * slew)
    }

    /// Chế độ demo (--demo): bài giả với lời mẫu để xem hiệu ứng mà không cần mở nhạc.
    func startDemo() {
        let sample = ["Đây là câu demo đầu tiên trên Touch Bar", "Chữ trắng sáng dần theo từng nhịp",
                      "Câu mới lật lên từ mặt dưới khối hộp", "",
                      "Một câu thật dài để thử chữ tự trượt sang trái khi hát quá chỗ trống còn lại trên thanh",
                      "Sắp hết bài thì thẻ tiếp theo hiện ra", "Cảm ơn bạn đã xem bản demo"]
        title = "Bản demo"; artist = "TouchBar Studio"; duration = 26
        lyrics = sample.enumerated().map { LyricLine(time: 1 + Double($0.offset) * 3.4, text: $0.element) }
        nextTitle = "Bài tiếp theo (demo)"
        hasTrack = true; isPlaying = true; lastPlayingDate = .distantFuture
        anchorPosition = 0; anchorDate = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isPlaying, self.position() >= self.duration else { return }
                self.anchorPosition = 0; self.anchorDate = Date()
            }
        }
    }

    var isDemo: Bool { source == nil && hasTrack }

    private var tick = 0
    private var lastSeenSource = Date.distantPast

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        poll()
    }

    /// Mỗi 0,5 giây đọc nhanh đúng tab đang phát (bắt kịp khi tua);
    /// cứ 2 giây, hoặc khi tab đó biến mất, mới quét lại mọi nguồn.
    private func poll() {
        guard !polling else { return }
        polling = true
        tick += 1
        let started = Date()
        let current = tick % 4 == 0 ? nil : source
        pollQueue.async {
            var snaps: [MediaSnapshot] = []
            if let current, let one = MediaSources.pollOne(current) { snaps = [one] } else { snaps = MediaSources.poll() }
            let latency = Date().timeIntervalSince(started) / 2
            Task { @MainActor in
                self.polling = false
                switch self.pick(snaps) {
                case .use(let s): self.apply(s, latency: latency)
                case .keep: break
                case .none: self.apply(nil, latency: latency)
                }
            }
        }
    }

    private enum Pick { case use(MediaSnapshot), keep, none }

    // MARK: Chọn nguồn khi nhiều nguồn cùng phát

    /// Mỗi nguồn bắt đầu phát từ lúc nào (chỉ cập nhật khi quét toàn bộ).
    private var playingSince: [String: Date] = [:]
    private var currentKey: String?
    /// Nguồn người dùng ghim từ menu; nil = tự chọn.
    @Published private(set) var pinnedKey: String?
    /// Các nguồn đang phát, để hiện trong menu.
    @Published private(set) var playingSources: [(key: String, label: String)] = []

    func pin(_ key: String?) { pinnedKey = key }

    /// Quy tắc giống "Đang phát" của macOS:
    /// 1. Nguồn ghim trên menu luôn thắng (khi còn mở).
    /// 2. Nguồn bắt đầu phát gần nhất thắng; nguồn đang hiện giữ nguyên nếu không có nguồn nào mới bật.
    /// 3. Bắt đầu gần như cùng lúc (< 2 giây) thì ưu tiên app/trang nhạc, rồi YouTube Music, rồi video khác.
    private func pick(_ snaps: [MediaSnapshot]) -> Pick {
        // Bỏ video chắc chắn không phải nhạc (YouTube báo thể loại khác Music)
        let music = snaps.filter { $0.isMusic != false }
        let now = Date()
        let fullScan = snaps.count != 1 || snaps.first?.key != currentKey
        if fullScan {
            let playingKeys = Set(music.filter(\.isPlaying).map(\.key))
            playingSince = playingSince.filter { playingKeys.contains($0.key) }
            for k in playingKeys where playingSince[k] == nil { playingSince[k] = now }
            playingSources = music.filter(\.isPlaying).map { ($0.key, $0.label) }
        }

        if let pinned = pinnedKey {
            if let s = music.first(where: { $0.key == pinned }) { return use(s) }
            if fullScan { pinnedKey = nil }   // nguồn ghim đã đóng: quay về tự chọn
        }

        let playing = music.filter(\.isPlaying)
        if !playing.isEmpty {
            let since = { (s: MediaSnapshot) in self.playingSince[s.key] ?? .distantPast }
            let best = playing.max { a, b in
                let ta = since(a), tb = since(b)
                if abs(ta.timeIntervalSince(tb)) < 2 {
                    if a.priority != b.priority { return a.priority < b.priority }
                    return b.key == currentKey   // hoà: giữ nguồn đang hiện
                }
                return ta < tb
            }!
            // Nguồn đang hiện vẫn phát và không có nguồn nào bật sau nó: giữ nguyên, khỏi nhảy qua lại
            if let cur = playing.first(where: { $0.key == currentKey }), since(best) <= since(cur) || best.key == cur.key {
                return use(cur)
            }
            return use(best)
        }
        if let same = music.first(where: { $0.key == currentKey }) { return use(same) }
        // Tab đang phát tạm mất video (tải lại trang, chuyển bài): giữ nguyên vài giây,
        // không nhảy sang video đang dừng ở tab khác
        if source != nil && Date().timeIntervalSince(lastSeenSource) < 6 { return .keep }
        // Video đang dừng ở tab khác chỉ được nhận khi chưa hiện gì
        if source == nil, let first = music.first { return use(first) }
        return .none
    }

    private func use(_ s: MediaSnapshot) -> Pick {
        currentKey = s.key
        return .use(s)
    }

    private func apply(_ s: MediaSnapshot?, latency: Double) {
        guard let s else {
            if hasTrack { hasTrack = false; isPlaying = false }
            source = nil
            return
        }
        hasTrack = true
        source = s.source
        url = s.url
        lastSeenSource = Date()
        if s.isPlaying { lastPlayingDate = Date() }

        // Gồm cả độ dài: cùng tên bài nhưng đổi từ video tổng hợp sang MV thì phải tìm lại
        let key = "\(s.artist)|\(s.title)|\(Int(s.duration / 5))"
        if key != trackKey {
            trackKey = key
            title = s.title
            artist = s.artist
            lyrics = []
            loadLyrics(title: s.title, artist: s.artist, duration: s.duration, key: key)
        }
        duration = s.duration
        artworkURL = s.artworkURL
        nextTitle = s.nextTitle

        // Trình duyệt cho biết đúng thời điểm đọc vị trí, nên mốc gần như không lệch;
        // Music/Spotify thì đoán độ trễ bằng nửa thời gian chạy AppleScript.
        let now = Date()
        let sampled = s.sampledAt ?? now.addingTimeInterval(-latency)
        let newRate = s.isPlaying ? s.rate : 1
        let measured = s.position + (s.isPlaying ? now.timeIntervalSince(sampled) * newRate : 0)
        let current = position(at: now)
        let err = measured - current
        if s.isPlaying != isPlaying || abs(err) > 0.6 || newRate != rate {
            // Tua, dừng/phát, đổi tốc độ: nhảy thẳng tới vị trí đúng
            anchorPosition = measured
            slew = 1
        } else {
            // Lệch nhỏ: giữ nguyên vị trí đang hiện, chỉ đổi tốc độ một chút để bắt kịp trong ~1 giây
            anchorPosition = current
            slew = abs(err) < 0.02 ? 1 : 1 + max(-0.15, min(0.15, err))
        }
        anchorDate = now
        rate = newRate
        isPlaying = s.isPlaying
        if calibrating { feedCues(s.cues) }
    }

    private func loadLyrics(title: String, artist: String, duration: Double, key: String, attempt: Int = 0) {
        lyricOffset = UserDefaults.standard.double(forKey: "offset." + key)
        // Livestream, video tổng hợp dài hàng giờ, hay đoạn Shorts cắt ngắn thì không khớp lời được
        guard duration.isFinite, duration >= 75, duration <= 15 * 60 else {
            Log.write("bỏ qua tìm lời '\(title)': video dài \(Int(duration.isFinite ? duration : -1))s")
            lyricsLoading = false
            return
        }
        lyricsLoading = true
        Task {
            let result = await lyricsService.lyrics(title: title, artist: artist, duration: duration)
            guard key == trackKey else { return }
            lyrics = result.lines
            Self.writeDebugLyrics(result.lines)
            maybeCalibrate(lyricsDuration: result.matchedDuration)
            // Lời khớp theo thứ tự đảo: tên bài và ca sĩ đang hiện bị ngược, đổi lại cho đúng
            if result.swapped && self.title == title { (self.title, self.artist) = (artist, title) }
            if result.failed && attempt < 4 {
                // LRCLIB quá tải: thử lại sau, vẫn giữ trạng thái "đang tìm lời"
                try? await Task.sleep(for: .seconds(15))
                guard key == trackKey else { return }
                loadLyrics(title: title, artist: artist, duration: duration, key: key, attempt: attempt + 1)
                return
            }
            lyricsLoading = false
        }
    }

    /// Trạng thái để kiểm tra tự động (không chứa lời bài hát): ghi ra
    /// ~/Library/Caches/TouchBarStudio/state.json mỗi giây.
    func debugState() -> [String: Any] {
        let pos = lyricsPosition(at: Date())
        let idx = lyrics.lastIndex(where: { $0.time <= pos + 0.1 }) ?? -1
        return [
            "title": title, "artist": artist, "source": source?.label ?? (isDemo ? "demo" : "-"),
            "playing": isPlaying, "duration": duration, "position": position(), "offset": lyricOffset,
            "lyricsCount": lyrics.count, "loading": lyricsLoading, "lineIndex": idx,
            "lineStart": idx >= 0 ? lyrics[idx].time : -1,
            "nextLineStart": idx + 1 < lyrics.count ? lyrics[idx + 1].time : -1,
            "firstLine": lyrics.first?.time ?? -1, "next": nextTitle ?? "",
            "calibrating": calibrating, "autoOffset": autoOffset,
        ]
    }

    /// Lời đang dùng, ghi ra máy để công cụ kiểm thử đo độ lệch với phụ đề (chỉ nằm trên máy).
    private static func writeDebugLyrics(_ lines: [LyricLine]) {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("TouchBarStudio")
        try? JSONEncoder().encode(lines).write(to: dir.appendingPathComponent("current-lyrics.json"))
    }

    // MARK: Tự căn lời bằng phụ đề YouTube (ẩn)

    /// Đang bật phụ đề ẩn để đo độ lệch giữa lời và giọng hát.
    @Published private(set) var calibrating = false
    /// Độ lệch đã tự căn được cho bài hiện tại (nil = chưa căn).
    @Published private(set) var autoOffset: Double?
    private var calibrationStart = Date.distantPast
    private var calibrationDeltas: [Double] = []
    private var calibrationKey = ""

    /// Video YouTube và người dùng chưa tự chỉnh độ lệch: bật phụ đề ẩn để đo.
    /// Không dựa vào độ dài: trên LRCLIB có bản lời dài đúng bằng MV nhưng vẫn canh theo bản thu âm.
    private func maybeCalibrate(lyricsDuration: Double?) {
        autoOffset = nil
        guard let src = source, case .chrome = src, !lyrics.isEmpty, url?.contains("youtube.com/watch") == true,
              UserDefaults.standard.object(forKey: "offset." + trackKey) == nil else { return }
        let ld = lyricsDuration ?? 0
        calibrating = true
        calibrationStart = Date()
        calibrationDeltas = []
        calibrationKey = trackKey
        Log.write("tự căn lời: bắt đầu (lời \(Int(ld))s, video \(Int(duration))s)")
        send(.calibrateStart)
    }

    /// Thoát app giữa chừng: trả phụ đề YouTube về như cũ ngay (chạy đồng bộ).
    func endCalibrationOnQuit() {
        guard calibrating, let src = source else { return }
        calibrating = false
        MediaSources.send(.calibrateStop, to: src)
    }

    private func stopCalibration(_ reason: String) {
        guard calibrating else { return }
        calibrating = false
        Log.write("tự căn lời: dừng — \(reason)")
        send(.calibrateStop)
    }

    /// Mỗi câu phụ đề mới: tìm câu lời khớp chữ nhất (gần nhất về thời gian nếu điệp khúc lặp),
    /// ghi độ lệch. Đủ 4 câu và các độ lệch gần nhau thì đặt độ lệch cho bài.
    private func feedCues(_ cues: [(time: Double, text: String)]) {
        guard trackKey == calibrationKey else { stopCalibration("đổi bài"); return }
        if Date().timeIntervalSince(calibrationStart) > 120 { stopCalibration("hết 120 giây chưa khớp được"); return }
        for cue in cues {
            let ct = Set(Match.norm(cue.text).split(separator: " ").map(String.init))
            guard ct.count >= 2 else { continue }
            var best: Double?
            for ln in lyrics {
                let lt = Match.norm(ln.text).split(separator: " ").map(String.init)
                guard lt.count >= 3 else { continue }
                let hit = Double(lt.filter { ct.contains($0) }.count) / Double(lt.count)
                // Phụ đề tự động (nhận dạng giọng hát) hay sai chữ: câu dài chỉ cần trùng nửa số từ;
                // các độ lệch vẫn phải gần nhau mới được dùng nên ghép nhầm lẻ tẻ không làm hỏng kết quả
                guard hit >= (lt.count >= 4 ? 0.5 : 0.6) else { continue }
                let d = ln.time + lyricOffset - cue.time
                if abs(d) < 90, best.map({ abs(d) < abs($0) }) ?? true { best = d }
            }
            if let best { calibrationDeltas.append(best) }
        }
        guard calibrationDeltas.count >= 4 else { return }
        let sorted = calibrationDeltas.sorted()
        let median = sorted[sorted.count / 2]
        let spread = sorted.map { abs($0 - median) }.sorted()[sorted.count / 2]
        guard spread < 0.7 else {
            if calibrationDeltas.count > 12 { stopCalibration("độ lệch không ổn định") }
            return
        }
        // Lời đang sớm `median` giây so với giọng hát → cho lời chạy trễ đúng chừng đó
        let newOffset = lyricOffset - median
        if abs(median) > 0.25 {
            lyricOffset = newOffset
            UserDefaults.standard.set(lyricOffset, forKey: "offset." + trackKey)
        }
        autoOffset = lyricOffset
        stopCalibration(String(format: "đã căn, lệch %.2fs (từ %d câu)", -median, calibrationDeltas.count))
    }

    // MARK: Chỉnh lệch lời (vuốt trên Touch Bar)

    /// Số giây lời chạy trễ hơn nhạc. Lưu riêng cho từng bài.
    @Published private(set) var lyricOffset: Double = 0

    func lyricsPosition(at date: Date) -> Double { position(at: date) - lyricOffset }

    func adjustOffset(by delta: Double) {
        lyricOffset = (lyricOffset + delta).clamped(to: -120...120)
        UserDefaults.standard.set(lyricOffset, forKey: "offset." + trackKey)
    }

    // MARK: Điều khiển từ thao tác trên đĩa

    func resetOffset() {
        lyricOffset = 0
        UserDefaults.standard.removeObject(forKey: "offset." + trackKey)
    }

    func send(_ cmd: MediaCommand) {
        if isDemo {
            switch cmd {
            case .playPause: anchorPosition = position(); anchorDate = Date(); isPlaying.toggle()
            case .restart, .previous: anchorPosition = 0; anchorDate = Date()
            case .next: anchorPosition = duration - 0.5; anchorDate = Date()
            case .calibrateStart, .calibrateStop: break
            }
            return
        }
        guard let source else { return }
        // Đổi trạng thái ngay để giao diện phản hồi tức thì
        switch cmd {
        case .playPause:
            anchorPosition = position(); anchorDate = Date(); isPlaying.toggle()
        case .restart:
            anchorPosition = 0; anchorDate = Date()
        case .next, .previous, .calibrateStart, .calibrateStop:
            break
        }
        pollQueue.async { MediaSources.send(cmd, to: source) }
    }
}
