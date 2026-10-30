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
    /// Có `title` (--demo-title, --demo-artist): bài đó không kèm lời, thanh hiện tên bài như bài chưa có lời đồng bộ.
    func startDemo(title customTitle: String? = nil, artist customArtist: String? = nil) {
        let sample = ["Đây là câu demo đầu tiên trên Touch Bar", "Chữ trắng sáng dần theo từng nhịp",
                      "Câu mới lật lên từ mặt dưới khối hộp", "",
                      "Một câu thật dài để thử chữ tự trượt sang trái khi hát quá chỗ trống còn lại trên thanh",
                      "Sắp hết bài thì thẻ tiếp theo hiện ra", "Cảm ơn bạn đã xem bản demo"]
        title = "Bản demo"; artist = "TouchBar Studio"; duration = 26
        lyrics = sample.enumerated().map { LyricLine(time: 1 + Double($0.offset) * 3.4, text: $0.element) }
        nextTitle = "Bài tiếp theo (demo)"
        if let customTitle {
            title = customTitle; artist = customArtist ?? ""; lyrics = []; nextTitle = nil; duration = 200
        }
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
        timer?.tolerance = 0.05
        poll()
    }

    /// Mỗi 0,5 giây đọc nhanh đúng tab đang phát (bắt kịp khi tua);
    /// cứ 2 giây, hoặc khi tab đó biến mất, mới quét lại mọi nguồn.
    ///
    /// Đỡ tốn pin: chưa có nguồn nào thì chỉ quét mỗi 2 giây; nguồn đang dừng thì đọc mỗi 1 giây.
    private func poll() {
        guard !polling else { return }
        tick += 1
        if source == nil && tick % 4 != 0 { return }
        if source != nil && !isPlaying && tick % 2 != 0 { return }
        polling = true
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

    // MARK: Chọn nguồn khi nhiều nguồn cùng phát

    private var picker = SourcePicker()
    /// Nguồn người dùng ghim từ menu; nil = tự chọn.
    var pinnedKey: String? { picker.pinnedKey }
    /// Các nguồn đang phát, để hiện trong menu.
    @Published private(set) var playingSources: [(key: String, label: String)] = []

    func pin(_ key: String?) {
        objectWillChange.send()
        picker.pinnedKey = key
    }

    private func pick(_ snaps: [MediaSnapshot]) -> SourcePicker.Pick {
        let r = picker.pick(snaps, now: Date(), showing: source != nil, lastSeen: lastSeenSource)
        if playingSources.map({ $0.key + $0.label }) != picker.playing.map({ $0.key + $0.label }) { playingSources = picker.playing }
        return r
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

    /// Giãn cách thử lại khi máy chủ lời quá tải (giây).
    static let retryDelays: [Double] = [30, 60, 120, 240, 480, 600]

    private func loadLyrics(title: String, artist: String, duration: Double, key: String, attempt: Int = 0) {
        lyricOffset = UserDefaults.standard.double(forKey: "offset." + key)
        lyricStretch = 1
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
            if result.failed && attempt < Self.retryDelays.count {
                // LRCLIB quá tải: thử lại giãn dần (30 giây … 10 phút), vẫn giữ trạng thái "đang tìm lời"
                Log.write("lời '\(title)': LRCLIB chưa trả lời, thử lại sau \(Int(Self.retryDelays[attempt]))s")
                try? await Task.sleep(for: .seconds(Self.retryDelays[attempt]))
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
            "playing": isPlaying, "duration": duration, "position": position(), "offset": lyricOffset, "stretch": lyricStretch,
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
    private var calibrationKey = ""
    private var aligner: LyricAligner?

    /// Video YouTube và người dùng chưa tự chỉnh độ lệch: bật phụ đề ẩn để đo.
    /// Không dựa vào độ dài để quyết định có căn hay không: trên LRCLIB có bản lời dài đúng bằng MV
    /// nhưng vẫn canh theo bản thu âm. Độ dài chỉ quyết định có theo dõi cả bài không.
    private func maybeCalibrate(lyricsDuration: Double?) {
        autoOffset = nil
        guard Settings.shared.autoCalibrate, let src = source, case .chrome = src, !lyrics.isEmpty, url?.contains("youtube.com/watch") == true,
              UserDefaults.standard.object(forKey: "offset." + trackKey) == nil else { return }
        let ld = lyricsDuration ?? 0
        // Bản live / remix / MV dài khác bản lời: một độ lệch cố định chỉ khớp đoạn đầu
        let follow = ld > 0 && duration > 0 && abs(ld - duration) > 8
        aligner = LyricAligner(lines: lyrics, follow: follow, offset: lyricOffset)
        calibrating = true
        calibrationStart = Date()
        calibrationKey = trackKey
        Log.write("tự căn lời: bắt đầu (lời \(Int(ld))s, video \(Int(duration))s\(follow ? ", theo dõi cả bài" : ""))")
        send(.calibrateStart(captionNames: LyricAligner.captionNames(for: lyrics)))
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
        aligner = nil
        Log.write("tự căn lời: dừng — \(reason)")
        send(.calibrateStop)
    }

    private func feedCues(_ cues: [(time: Double, text: String)]) {
        guard trackKey == calibrationKey, var a = aligner else { stopCalibration("đổi bài"); return }
        // Theo dõi cả bài thì không giới hạn thời gian, chỉ cần đã khoá được lần đầu
        if !a.locked && Date().timeIntervalSince(calibrationStart) > 120 { stopCalibration("hết 120 giây chưa khớp được"); return }
        for cue in cues {
            let before = lyricOffset
            switch a.feed(cueTime: cue.time, text: cue.text) {
            case .none: break
            case .unstable:
                aligner = a
                stopCalibration("độ lệch không ổn định")
                return
            case .lock(let m):
                // Lệch dưới 0,25 giây thì để nguyên, khỏi giật chữ
                if abs(m.offset - lyricOffset) > 0.25 || m.stretch != 1 { lyricOffset = m.offset; lyricStretch = m.stretch }
                autoOffset = lyricOffset
                if a.follow {
                    // Không lưu: độ lệch của bản khác độ dài chỉ đúng một đoạn
                    Log.write(String(format: "tự căn lời: khớp lần đầu, lệch %.2fs, tốc độ %.3f — theo dõi tiếp", m.offset - before, m.stretch))
                } else {
                    UserDefaults.standard.set(lyricOffset, forKey: "offset." + trackKey)
                    aligner = a
                    stopCalibration(String(format: "đã căn, lệch %.2fs", m.offset - before))
                    return
                }
            case .adjust(let m):
                lyricOffset = m.offset
                lyricStretch = m.stretch
                autoOffset = lyricOffset
                Log.write(String(format: "tự căn lời: theo dõi ở %.0fs, lệch %.2fs, tốc độ %.3f", cue.time, m.offset, m.stretch))
            }
        }
        aligner = a
    }

    // MARK: Chỉnh lệch lời (vuốt trên Touch Bar)

    /// Số giây lời chạy trễ hơn nhạc. Lưu riêng cho từng bài.
    @Published private(set) var lyricOffset: Double = 0

    /// Bản live/remix hát chậm/nhanh hơn bản lời: video giây v ứng với lời giây (v - lệch) / tốc độ.
    @Published private(set) var lyricStretch: Double = 1

    func lyricsPosition(at date: Date) -> Double { (position(at: date) - lyricOffset) / lyricStretch }

    func adjustOffset(by delta: Double) {
        // Người dùng tự chỉnh thì thôi tự căn, giữ đúng độ lệch họ chọn
        stopCalibration("người dùng tự chỉnh")
        lyricOffset = (lyricOffset + delta).clamped(to: -120...120)
        UserDefaults.standard.set(lyricOffset, forKey: "offset." + trackKey)
    }

    // MARK: Điều khiển từ thao tác trên đĩa

    func resetOffset() {
        lyricOffset = 0
        UserDefaults.standard.removeObject(forKey: "offset." + trackKey)
    }

    /// Số bài đã lưu độ lệch lời (tự chỉnh hoặc tự căn).
    static var savedOffsetCount: Int {
        UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.hasPrefix("offset.") }.count
    }

    /// Xoá độ lệch đã lưu của mọi bài; bài đang phát quay về khớp nhạc.
    func clearAllOffsets() {
        for k in UserDefaults.standard.dictionaryRepresentation().keys where k.hasPrefix("offset.") {
            UserDefaults.standard.removeObject(forKey: k)
        }
        lyricOffset = 0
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
