import SwiftUI

/// Kích thước Touch Bar: cao 30pt.
enum Bar {
    static let width: CGFloat = 1004
    static let height: CGFloat = 30
    static let escWidth: CGFloat = 54
    static let hideWidth: CGFloat = 26
    static let disc: CGFloat = 28
    static let gap: CGFloat = 10
    static let dim = Color(white: 0.30)
}

/// Trạng thái riêng của giao diện (icon hiện lên khi chạm đĩa, góc xoay đĩa).
@MainActor
final class BarUI: ObservableObject {
    @Published var flashIcon: String?
    private var flashTask: Task<Void, Never>?
    /// Đang chỉnh lệch lời thì góc phải hiện độ lệch thay cho thời gian.
    @Published var showOffsetUntil = Date.distantPast
    /// Phím esc sáng lên một chút khi bấm, giống phím thật.
    @Published var escPressed = false

    func pressEscVisual() {
        escPressed = true
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(160))
            self?.escPressed = false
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
    let meter: AudioMeter

    var body: some View {
        HStack(spacing: Bar.gap) {
            // Phím esc giống phím hệ thống (Touch Bar bị chiếm toàn bộ nên phải tự vẽ)
            RoundedRectangle(cornerRadius: 6).fill(Color(white: ui.escPressed ? 0.45 : 0.21))
                .overlay(Text("esc").font(.system(size: 13)).foregroundStyle(.white))
                .frame(width: Bar.escWidth, height: Bar.height)
                .animation(.easeOut(duration: 0.12), value: ui.escPressed)
            VinylDisc(np: np, ui: ui)
            LyricsLane(np: np)
                .frame(maxWidth: .infinity, alignment: .leading)
            LevelMeter(np: np, meter: meter)
            EndSlot(np: np, ui: ui)
            Image(systemName: "chevron.compact.right")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color(white: 0.45))
                .frame(width: Bar.hideWidth, height: Bar.height)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.12)))
        }
        .frame(width: Bar.width, height: Bar.height)
        .background(Color.black)
    }
}

// MARK: Đĩa than

struct VinylDisc: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: BarUI

    var body: some View {
        TimelineView(.animation) { ctx in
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

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { ctx in
                let pos = np.lyricsPosition(at: ctx.date)
                let (index, fraction) = locate(pos)
                ZStack(alignment: .leading) {
                    LyricLineView(text: text(at: index), fraction: fraction, available: geo.size.width)
                        .id(index)
                        .transition(.asymmetric(insertion: .cube(from: .bottom), removal: .cube(from: .top)))
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                .animation(.spring(response: 0.62, dampingFraction: 0.78), value: index)
            }
        }
        .clipped()
    }

    /// index -1: chưa tới câu đầu (hiện tên bài), -2: không có lời.
    private func locate(_ pos: Double) -> (Int, Double) {
        let lines = np.lyrics
        guard !lines.isEmpty else { return (-2, 1) }
        guard let i = lines.lastIndex(where: { $0.time <= pos + 0.15 }) else { return (-1, 1) }
        let start = lines[i].time
        let end = i + 1 < lines.count ? lines[i + 1].time : min(start + 6, max(np.duration, start + 1))
        // Chữ sáng hết trước khi sang câu một chút cho dễ đọc
        let f = (pos - start) / max(0.4, (end - start) * 0.9)
        return (i, min(1, max(0, f)))
    }

    private func text(at i: Int) -> String {
        if i >= 0 {
            let t = np.lyrics[i].text
            return t.isEmpty ? "♪" : t
        }
        if !np.hasTrack { return "" }
        let name = np.artist.isEmpty ? np.title : "\(np.title) · \(np.artist)"
        if i == -2 && np.lyricsLoading { return name }
        return name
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
            let origin = CGPoint(x: -shift, y: size.height / 2)
            g.draw(dim, at: origin, anchor: .leading)
            g.clip(to: Path(CGRect(x: -shift, y: 0, width: w * fraction, height: size.height)))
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
    let meter: AudioMeter
    @State private var shown = [CGFloat](repeating: 0, count: AudioMeter.bandCount)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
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
            .animation(.spring(response: 0.55, dampingFraction: 0.78), value: mode)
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
