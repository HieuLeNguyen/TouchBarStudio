import SwiftUI

/// Kích thước Touch Bar: cao 30pt.
enum Bar {
    static let width: CGFloat = 1004
    static let height: CGFloat = 30
    static let hideWidth: CGFloat = 26
    static let disc: CGFloat = 28
    static let gap: CGFloat = 10
    static let dim = Color(white: 0.30)
    /// 30 khung hình/giây: đủ mượt trên Touch Bar mà chỉ tốn nửa CPU so với 60.
    static let frame: Double = 1 / 30
    /// Vùng chữ vẽ 60 hình/giây để chữ sáng dần và chữ trượt thật mượt.
    static let textFrame: Double = 1 / 60
}

/// Trạng thái riêng của giao diện (icon hiện lên khi chạm đĩa, góc xoay đĩa).
@MainActor
final class BarUI: ObservableObject {
    @Published var flashIcon: String?
    /// Touch Bar đang hiện thì mới vẽ hoạt hình; ẩn đi thì dừng hẳn để đỡ tốn CPU.
    @Published var active = true
    private var flashTask: Task<Void, Never>?
    /// Đang chỉnh lệch lời thì góc phải hiện độ lệch thay cho thời gian.
    @Published var showOffsetUntil = Date.distantPast
    /// Kiểu hiển thị đang dùng (do AppDelegate quyết định: tự động hoặc người dùng vuốt chọn).
    @Published var mode: DisplayMode = .lyrics
    /// Tên chế độ hiện thoáng qua sau khi vuốt đổi.
    @Published var toast: DisplayMode?
    private var toastTask: Task<Void, Never>?

    func showToast(_ m: DisplayMode) {
        toastTask?.cancel()
        toast = m
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1100))
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    // Góc xoay cộng dồn, chỉ tăng khi đang phát để đĩa dừng đúng chỗ
    private var spinBase: Double = 0
    private var spinSince: Date?
    let degreesPerSecond: Double = 360 / 3.5

    func flash(_ symbol: String, sticky: Bool = false) {
        flashTask?.cancel()
        flashIcon = symbol
        guard !sticky else { return }
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { self?.flashIcon = nil }
        }
    }

    func discAngle(at date: Date, playing: Bool) -> Double {
        if playing {
            if spinSince == nil { spinSince = date }
            return spinBase + date.timeIntervalSince(spinSince!) * degreesPerSecond
        } else {
            if let s = spinSince { spinBase += date.timeIntervalSince(s) * degreesPerSecond; spinSince = nil }
            return spinBase
        }
    }
}

struct LyricsBarView: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: BarUI
    @ObservedObject var code: CodeWatcher
    let meter: AudioMeter

    var body: some View {
        HStack(spacing: Bar.gap) {
            // Đĩa than vẫn ở đó khi đang có nhạc (chạm/vuốt để điều khiển nhạc cả lúc gõ code)
            if np.hasTrack {
                VinylDisc(np: np, ui: ui)
            }
            ZStack {
                Group {
                    switch ui.mode {
                    case .code:
                        HStack(spacing: Bar.gap) {
                            CodeLane(code: code, ui: ui).frame(maxWidth: .infinity, alignment: .leading)
                            CodeInfo(code: code)
                        }
                    case .clock:
                        ClockLane(ui: ui)
                    case .lyrics:
                        HStack(spacing: Bar.gap) {
                            LyricsLane(np: np, ui: ui)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            LevelMeter(np: np, ui: ui, meter: meter)
                            EndSlot(np: np, ui: ui)
                        }
                    }
                }
                .id(ui.mode)
                .transition(.asymmetric(insertion: .cube(from: .bottom), removal: .cube(from: .top)))
                if let t = ui.toast {
                    ModeToast(mode: t).transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
            .animation(.smooth(duration: 0.5), value: ui.mode)
            .animation(.smooth(duration: 0.25), value: ui.toast)
            .clipped()
            Image(systemName: "chevron.compact.right")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color(white: 0.45))
                .frame(width: Bar.hideWidth, height: Bar.height)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.12)))
        }
        .padding(.leading, 8)
        .frame(width: Bar.width, height: Bar.height)
        .background(Color.black)
    }
}

// MARK: Đĩa than

struct VinylDisc: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: BarUI

    var body: some View {
        TimelineView(.animation(minimumInterval: Bar.frame, paused: !ui.active)) { ctx in
            ZStack {
                Canvas { g, size in drawVinyl(g, size) }
                ArtworkLabel(url: np.artworkURL)
                    .frame(width: Bar.disc * 0.36, height: Bar.disc * 0.36)
                Circle().fill(Color.black).frame(width: 2, height: 2)
            }
            .rotationEffect(.degrees(ui.discAngle(at: ctx.date, playing: np.isPlaying)))
        }
        .frame(width: Bar.disc, height: Bar.disc)
        .overlay {
            if let icon = ui.flashIcon ?? (np.isPlaying ? nil : "play.fill") {
                Circle().fill(Color.black.opacity(0.62))
                    .overlay(Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(.white))
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: ui.flashIcon)
        .animation(.easeOut(duration: 0.2), value: np.isPlaying)
    }

    private func drawVinyl(_ g: GraphicsContext, _ size: CGSize) {
        let r = size.width / 2, c = CGPoint(x: r, y: r)
        func ring(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
        }
        g.fill(ring(r), with: .color(Color(white: 0.055)))
        g.stroke(ring(r - 0.3), with: .color(Color(white: 0.24)), lineWidth: 0.5)
        var rr = r * 0.40
        var alt = false
        while rr < r * 0.95 {
            g.stroke(ring(rr), with: .color(Color(white: alt ? 0.14 : 0.10)), lineWidth: 0.35)
            rr += r * 0.045; alt.toggle()
        }
        // Hai vệt sáng phản chiếu
        for (start, alpha) in [(200.0, 0.38), (20.0, 0.18)] {
            var p = Path()
            p.addArc(center: c, radius: r * 0.76, startAngle: .degrees(start), endAngle: .degrees(start + 40), clockwise: false)
            g.stroke(p, with: .color(.white.opacity(alpha)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
    }
}

/// Nhãn giữa đĩa: ảnh bìa nếu có, không thì nhãn trắng.
struct ArtworkLabel: View {
    let url: URL?
    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.95))
            if let url {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
            }
        }
        .clipShape(Circle())
    }
}

// MARK: Lời bài hát

struct LyricsLane: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: BarUI

    /// Điều đang hiện ở vùng lời. `id` khác nhau thì khối hộp lật sang mặt mới.
    private enum Slot {
        case line(index: Int, fraction: Double)
        /// Nhạc dạo / nhạc chờ: `progress` 0...1 tới câu hát kế tiếp.
        case instrumental(id: Int, progress: Double)
        case title

        var id: Int {
            switch self {
            case .line(let i, _): i
            case .instrumental(let id, _): -100 - id
            case .title: -1
            }
        }
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: Bar.textFrame, paused: !ui.active)) { ctx in
                let slot = locate(np.lyricsPosition(at: ctx.date))
                ZStack(alignment: .leading) {
                    content(slot, width: geo.size.width, date: ctx.date)
                        .id(slot.id)
                        .transition(.asymmetric(insertion: .cube(from: .bottom), removal: .cube(from: .top)))
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                .animation(.smooth(duration: 0.5), value: slot.id)
            }
        }
        .clipped()
    }

    @ViewBuilder
    private func content(_ slot: Slot, width: CGFloat, date: Date) -> some View {
        switch slot {
        case .line(let i, let f):
            LyricLineView(text: np.lyrics[i].text, fraction: f, available: width)
        case .instrumental(_, let p):
            InstrumentalNotes(progress: p, date: date)
                .frame(width: width, height: Bar.height, alignment: .leading)
        case .title:
            LyricLineView(text: titleText, fraction: 1, available: width)
        }
    }

    private var titleText: String {
        guard np.hasTrack else { return "" }
        return np.artist.isEmpty ? np.title : "\(np.title) · \(np.artist)"
    }

    /// Thời gian ước lượng một câu được hát: theo số chữ, từ 2,5 đến 7 giây.
    private func sungLength(_ text: String) -> Double {
        min(7, max(2.5, Double(text.count) * 0.28))
    }

    private func locate(_ pos: Double) -> Slot {
        let lines = np.lyrics
        guard !lines.isEmpty else { return .title }
        // Hiện câu sớm 0,1 giây để kịp lật hộp, mắt thấy đúng lúc giọng vào
        let lead = 0.1
        guard let i = lines.lastIndex(where: { $0.time <= pos + lead }) else {
            // Nhạc dạo đầu bài: nốt nhạc đầy dần tới câu đầu tiên
            let first = lines[0].time
            return first > 2 ? .instrumental(id: 0, progress: pos / first) : .title
        }
        let start = lines[i].time
        let next = i + 1 < lines.count ? lines[i + 1].time : max(np.duration, start + 6)
        let text = lines[i].text

        // Dòng trống trong file LRC là đoạn nhạc chờ
        if text.trimmingCharacters(in: .whitespaces).isEmpty || text == "♪" {
            return .instrumental(id: i + 1, progress: (pos - start) / max(0.5, next - start))
        }
        // Câu đã hát xong mà còn lâu mới tới câu sau (>= 4 giây): coi là nhạc chờ
        let sungEnd = start + sungLength(text)
        if next - sungEnd >= 4, pos > sungEnd {
            return .instrumental(id: i + 1, progress: (pos - sungEnd) / (next - sungEnd))
        }
        // Chữ sáng hết trước khi sang câu một chút cho dễ đọc
        let span = min(next - start, sungLength(text) + 1.5)
        let f = (pos - start) / max(0.4, span * 0.9)
        return .line(index: i, fraction: min(1, max(0, f)))
    }
}

/// Ba nốt nhạc nhún nhảy trong đoạn nhạc chờ; sáng dần từ trái sang phải
/// khi câu hát kế tiếp sắp tới, giống dấu ba chấm của Apple Music.
struct InstrumentalNotes: View {
    let progress: Double
    let date: Date

    var body: some View {
        let t = date.timeIntervalSinceReferenceDate
        HStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { k in
                let lit = min(1, max(0, progress * 3 - Double(k)))
                Image(systemName: k == 1 ? "music.note" : "music.quarternote.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(white: 0.30 + 0.70 * lit))
                    .scaleEffect(1 + 0.18 * lit)
                    .offset(y: -3 * sin(t * 4.2 + Double(k) * 0.9))
            }
        }
        .padding(.leading, 2)
    }
}

/// Một câu hát: nền xám, phần đã hát tô trắng từ trái sang phải.
/// Câu dài hơn chỗ trống sẽ tự trượt theo phần đang hát.
struct LyricLineView: View {
    let text: String
    let fraction: Double
    let available: CGFloat

    // Vẽ bằng Canvas: chữ luôn đủ, không bao giờ bị SwiftUI cắt thành "…"
    var body: some View {
        Canvas { g, size in
            let font = Font.system(size: 15, weight: .medium)
            let dim = g.resolve(Text(text).font(font).foregroundColor(Bar.dim))
            let lit = g.resolve(Text(text).font(font).foregroundColor(.white))
            let w = dim.measure(in: CGSize(width: .infinity, height: size.height)).width
            let overflow = max(0, w - size.width)
            let shift = overflow > 0 ? min(overflow, max(0, w * fraction - size.width * 0.65)) : 0
            // Làm tròn theo điểm ảnh Touch Bar (2x) để chữ không rung khi trượt
            let x = -(shift * 2).rounded() / 2
            let origin = CGPoint(x: x, y: (size.height / 2).rounded())
            g.draw(dim, at: origin, anchor: .leading)
            g.clip(to: Path(CGRect(x: x, y: 0, width: w * fraction, height: size.height)))
            g.draw(lit, at: origin, anchor: .leading)
        }
        .frame(width: available, height: Bar.height)
    }
}

/// Lật kiểu khối hộp: câu mới quay lên từ mặt dưới, câu cũ quay đi phía trên.
struct CubeFace: ViewModifier, Animatable {
    var angle: Double
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    // Tự tính vị trí mặt hộp thay vì dùng anchorZ (anchorZ làm phóng to chữ cả khi đứng yên)
    func body(content: Content) -> some View {
        let r = angle * .pi / 180
        let depth = Bar.height / 2
        return content
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.6)
            .scaleEffect(1 - (1 - cos(r)) * 0.12)
            .offset(y: -depth * sin(r))
            .opacity(1 - min(1, abs(angle) / 90) * 0.9)
    }
}

extension AnyTransition {
    enum CubeEdge { case top, bottom }
    static func cube(from edge: CubeEdge) -> AnyTransition {
        let a: Double = edge == .bottom ? -90 : 90
        return .modifier(active: CubeFace(angle: a), identity: CubeFace(angle: 0))
    }
}

// MARK: Thanh đo âm

struct LevelMeter: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: BarUI
    let meter: AudioMeter
    @State private var shown = [CGFloat](repeating: 0, count: AudioMeter.bandCount)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !ui.active)) { ctx in
            let levels = current(ctx.date)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<AudioMeter.bandCount, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color(white: 0.9))
                        .frame(width: 2.5, height: max(2, levels[i] * 20))
                }
            }
            .frame(height: 20, alignment: .bottom)
        }
    }

    /// Âm thật nếu đọc được; nếu chưa cấp quyền thì giả lập theo trạng thái phát.
    private func current(_ date: Date) -> [CGFloat] {
        if !np.isDemo, let real = meter.levels() { return real.map { CGFloat($0) } }
        guard np.isPlaying else { return Array(repeating: 0, count: AudioMeter.bandCount) }
        let t = date.timeIntervalSinceReferenceDate
        return (0..<AudioMeter.bandCount).map { i in
            let d = Double(i)
            let v = 0.45 + 0.3 * sin(t * (5.1 + d * 0.7) + d) + 0.2 * sin(t * (11.3 - d) + d * 2)
            return CGFloat(max(0.08, min(1, v)))
        }
    }
}

// MARK: Thời gian / bài tiếp theo

struct EndSlot: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: BarUI

    private enum Mode { case time, next, offset }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let pos = np.position(at: ctx.date)
            let showNext = np.nextTitle != nil && np.duration > 0 && pos / np.duration > 0.8
            let mode: Mode = ctx.date < ui.showOffsetUntil ? .offset : (showNext ? .next : .time)
            ZStack(alignment: .trailing) {
                if mode == .offset {
                    offsetLabel
                        .transition(.asymmetric(insertion: .cube(from: .bottom), removal: .cube(from: .top)))
                } else if mode == .next {
                    nextCard(remaining: np.duration - pos)
                        .transition(.asymmetric(insertion: .cube(from: .bottom), removal: .cube(from: .top)))
                } else {
                    timeLabel(pos)
                        .transition(.asymmetric(insertion: .cube(from: .bottom), removal: .cube(from: .top)))
                }
            }
            .animation(.smooth(duration: 0.45), value: mode)
        }
        .frame(width: 168, height: Bar.height, alignment: .trailing)
        .clipped()
    }

    private var offsetLabel: some View {
        let o = np.lyricOffset
        let text = o == 0 ? "Lời khớp nhạc" : String(format: "Lời %@ %.1fs", o > 0 ? "trễ" : "sớm", abs(o))
        return HStack(spacing: 6) {
            Image(systemName: "arrow.left.and.right").font(.system(size: 10, weight: .semibold))
            Text(text).font(.system(size: 12.5, weight: .medium, design: .monospaced))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }

    private func timeLabel(_ pos: Double) -> some View {
        HStack(spacing: 0) {
            Text(fmt(pos)).foregroundStyle(.white)
            Text(" / " + fmt(np.duration)).foregroundStyle(Color(white: 0.42))
        }
        .font(.system(size: 13, weight: .medium, design: .monospaced))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }

    private func nextCard(remaining: Double) -> some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.17))
                .frame(width: 22, height: 22)
                .overlay(Image(systemName: "forward.end.fill").font(.system(size: 9)).foregroundStyle(.white))
            VStack(alignment: .leading, spacing: 0) {
                Text("Tiếp theo · -" + fmt(remaining))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color(white: 0.55))
                Text(np.nextTitle ?? "")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }

    private func fmt(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "0:00" }
        let v = Int(s)
        return "\(v / 60):" + String(format: "%02d", v % 60)
    }
}
