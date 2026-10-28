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
    private var anchorPosition: Double = 0
    private var anchorDate = Date()
    private(set) var lastPlayingDate = Date.distantPast

    private let lyricsService = LyricsService()
    private let pollQueue = DispatchQueue(label: "nowplaying.poll", qos: .userInitiated)
    private var timer: Timer?
    private var polling = false
    private var trackKey = ""

    /// Vị trí phát hiện tại, nội suy giữa các lần đọc để chữ chạy mượt.
    func position(at date: Date = Date()) -> Double {
        guard isPlaying else { return anchorPosition }
        return min(duration > 0 ? duration : .infinity, anchorPosition + date.timeIntervalSince(anchorDate))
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

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        poll()
    }

    private func poll() {
        guard !polling else { return }
        polling = true
        let started = Date()
        pollQueue.async {
            let snaps = MediaSources.poll()
            let latency = Date().timeIntervalSince(started) / 2
            Task { @MainActor in
                self.polling = false
                self.apply(self.pick(snaps), latency: latency)
            }
        }
    }

    /// Ưu tiên nguồn đang phát; nếu không có thì giữ nguồn cũ.
    private func pick(_ snaps: [MediaSnapshot]) -> MediaSnapshot? {
        if let playing = snaps.first(where: { $0.isPlaying && $0.source == source }) ?? snaps.first(where: \.isPlaying) {
            return playing
        }
        return snaps.first(where: { $0.source == source }) ?? snaps.first
    }

    private func apply(_ s: MediaSnapshot?, latency: Double) {
        guard let s else {
            if hasTrack { hasTrack = false; isPlaying = false }
            return
        }
        hasTrack = true
        source = s.source
        if s.isPlaying { lastPlayingDate = Date() }

        let key = "\(s.artist)|\(s.title)"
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

        // Chỉ chỉnh lại mốc khi lệch rõ (tua, đổi bài) để tránh chữ bị giật
        let measured = s.position + (s.isPlaying ? latency : 0)
        if s.isPlaying != isPlaying || abs(measured - position()) > 0.35 {
            anchorPosition = measured
            anchorDate = Date()
        }
        isPlaying = s.isPlaying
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
        case .next, .previous:
            break
        }
        pollQueue.async { MediaSources.send(cmd, to: source) }
    }
}
