import SwiftUI

/// Kích thước Touch Bar: cao 30pt.
enum Bar {
    static let width: CGFloat = 1004
    static let height: CGFloat = 30
    static let hideWidth: CGFloat = 26
    static let disc: CGFloat = 28
    static let gap: CGFloat = 10
    /// Có nền ảnh/video không (Settings cập nhật). Có nền thì chữ thêm bóng và màu xám sáng hơn để dễ đọc.
    nonisolated(unsafe) static var backdropOn = false
    /// Màu chữ chưa hát / chữ phụ: trên nền đen thì xám tối, trên nền ảnh thì sáng hơn để khỏi chìm.
    static var dim: Color { Color(white: backdropOn ? 0.62 : 0.30) }
    static var subtle: Color { Color(white: backdropOn ? 0.75 : 0.42) }
    /// 30 khung hình/giây: đủ mượt trên Touch Bar mà chỉ tốn nửa CPU so với 60.
    static let frame: Double = 1 / 30
    /// Vùng chữ cũng 30 hình/giây, cùng nhịp với các hoạt ảnh khác để cả thanh chỉ dựng lại 30 lần/giây
    /// (60 hình/giây làm cả cây giao diện dựng lại gấp đôi). Mép tô sáng được làm mềm nên vẫn thấy mượt.
    static let textFrame: Double = 1 / 30
    /// Khoảng chừa ở hai đầu vùng chữ để nét chữ tràn và bóng chữ không bị cắt.
    static let textInset: CGFloat = 3
    /// Độ bo góc của hình, theo đường cong viền kính Touch Bar.
    static let cornerRadius: CGFloat = 7
    /// Kiểu chuyển cảnh (Settings cập nhật).
    nonisolated(unsafe) static var transition: Settings.Transition = .cube
    /// Chuyển cảnh giữa hai câu / hai chế độ theo cài đặt Hiệu ứng.
    static var swap: AnyTransition {
        switch transition {
        case .cube: .asymmetric(insertion: .cube(from: .bottom), removal: .cube(from: .top))
        case .slide: .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity))
        case .fade: .opacity
        }
    }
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
    /// Đổi chế độ thì báo Settings để nền riêng của chế độ và bóng chữ đúng ngay khung đầu.
    @Published var mode: DisplayMode = .lyrics { didSet { Settings.shared.activeMode = mode } }
    /// Tên chế độ hiện thoáng qua sau khi vuốt đổi.
    @Published var toast: DisplayMode?
    /// Kiểm tra mép: viền xanh ở rìa ngoài cùng vùng vẽ được, để phân biệt viền phần cứng với khoảng chừa.
    @Published var edgeTest = false
    private var edgeTask: Task<Void, Never>?

    func showEdgeTest(seconds: Double = 20) {
        edgeTask?.cancel()
        edgeTest = true
        edgeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.edgeTest = false }
        }
    }
    private var toastTask: Task<Void, Never>?
    /// Hiệu ứng cắm / rút sạc đang hiện (phủ cả thanh vài giây).
    @Published var charge: ChargeEvent?
    private var chargeTask: Task<Void, Never>?

    func showCharge(_ e: ChargeEvent) {
        chargeTask?.cancel()
        charge = e
        chargeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(ChargeOverlay.duration))
            if !Task.isCancelled { self?.charge = nil }
        }
    }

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
    @ObservedObject var claude: ClaudeWatcher
    @ObservedObject var focus: FocusTimer
    @ObservedObject var settings = Settings.shared

    var body: some View {
        HStack(spacing: Bar.gap) {
            // Đĩa than vẫn ở đó khi đang có nhạc (chạm/vuốt để điều khiển nhạc cả lúc gõ code)
            if np.hasTrack && settings.showDisc {
                VinylDisc(np: np, ui: ui)
            }
            ZStack {
                Group {
                    if !settings.showText {
                        // Tắt chữ: chỉ giữ thanh đo âm khi đang nghe nhạc
                        if ui.mode == .lyrics && np.hasTrack && settings.showMeter {
                            HStack { Spacer(); LevelMeter(np: np, ui: ui, meter: meter) }
                        } else {
                            Color.clear
                        }
                    } else {
                    switch ui.mode {
                    case .code where !code.active && code.fileName.isEmpty:
                        EmptyMode(icon: DisplayMode.code.icon, title: "Chưa gõ code",
                                  detail: "Mở Xcode, VS Code, Cursor… và gõ, dòng đang gõ sẽ hiện ở đây")
                    case .lyrics where !np.hasTrack:
                        EmptyMode(icon: DisplayMode.lyrics.icon, title: "Chưa phát nhạc",
                                  detail: "Phát trên YouTube, Spotify, SoundCloud, Zing MP3, Music… lời sẽ hiện ở đây")
                    case .code:
                        HStack(spacing: Bar.gap) {
                            CodeLane(code: code, ui: ui).frame(maxWidth: .infinity, alignment: .leading)
                            CodeInfo(code: code)
                        }
                    case .clock:
                        ClockLane(ui: ui)
                    case .claude:
                        ClaudeLane(claude: claude, ui: ui)
                    case .focus:
                        FocusLane(focus: focus, ui: ui)
                    case .lyrics:
                        HStack(spacing: Bar.gap) {
                            LyricsLane(np: np, ui: ui)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if settings.showMeter { LevelMeter(np: np, ui: ui, meter: meter) }
                            EndSlot(np: np, ui: ui)
                        }
                    }
                    }
                }
                .id("\(ui.mode.rawValue)\(settings.showText)")
                .transition(Bar.swap)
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
        .background(BarBackground(ui: ui, meter: meter))
        // Vừa cắm / rút sạc: hiệu ứng pin phủ lên cả thanh vài giây
        .overlay {
            if let c = ui.charge {
                ChargeOverlay(event: c, ui: ui).id(c.at).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: ui.charge)
        // Bo góc theo độ cong của kính Touch Bar (tắt khi kiểm tra mép để thấy đúng rìa)
        .clipShape(RoundedRectangle(cornerRadius: settings.edgeFade > 0 && !ui.edgeTest ? Bar.cornerRadius : 0, style: .continuous))
        // Độ sáng: lớp tối phủ lên cả thanh (kể cả chữ)
        .overlay { if settings.barBrightness < 1 { Color.black.opacity(1 - settings.barBrightness).allowsHitTesting(false) } }
        .overlay { if ui.edgeTest { EdgeTest() } }
    }
}

// MARK: Đĩa than

struct VinylDisc: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: BarUI

    var body: some View {
        // Dừng nhạc thì đĩa đứng yên: ngừng vẽ lại hẳn thay vì vẽ 30 khung/giây cùng một hình
        TimelineView(.animation(minimumInterval: Bar.frame, paused: !ui.active || !np.isPlaying)) { ctx in
            ZStack {
                // Mặt đĩa không đổi: vẽ một lần thành ảnh, mỗi khung chỉ xoay ảnh đó
                VinylFace().drawingGroup()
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

}

/// Mặt đĩa than (rãnh, vệt sáng). Không có dữ liệu thay đổi nên SwiftUI không vẽ lại.
struct VinylFace: View {
    var body: some View { Canvas { g, size in drawVinyl(g, size) } }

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
                        .transition(Bar.swap)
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
            MarqueeText(text: titleText, available: width, date: date)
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
                    .foregroundStyle(Color(white: (Bar.backdropOn ? 0.62 : 0.30) + (Bar.backdropOn ? 0.38 : 0.70) * lit))
                    .scaleEffect(1 + 0.18 * lit)
                    .readable()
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
            var g = g
            g.readable()
            // Chữ lấy từ bộ đệm ảnh: mỗi câu chỉ dàn chữ một lần, không dàn lại 30 lần/giây
            let font = BarFont(size: 15, weight: .medium)
            let w = g.textWidth(text, font)
            // Chừa mép để chữ đầu câu (và bóng của nó) không bị cắt sát đĩa than
            let room = size.width - Bar.textInset * 2
            let overflow = max(0, w - room)
            let shift = overflow > 0 ? min(overflow, max(0, w * fraction - room * 0.65)) : 0
            // Làm tròn theo điểm ảnh Touch Bar (2x) để chữ không rung khi trượt
            let x = Bar.textInset - (shift * 2).rounded() / 2
            let origin = CGPoint(x: x, y: (size.height / 2).rounded())
            g.drawText(text, font, Bar.dim, at: origin)
            // Phần đã hát: mép tô sáng mềm (chuyển dần trong ~10 điểm) thay vì cắt thẳng,
            // nên mỗi khung dịch vài điểm vẫn trông liền mạch
            let edge = x + w * fraction, feather: CGFloat = 10
            guard fraction > 0 else { return }
            g.drawLayer { l in
                l.clip(to: Path(CGRect(x: 0, y: 0, width: edge + feather / 2, height: size.height)))
                l.drawText(text, font, .white, at: origin)
                l.blendMode = .destinationIn
                l.fill(Path(CGRect(x: edge - feather / 2, y: 0, width: feather, height: size.height)),
                       with: .linearGradient(Gradient(colors: [.black, .clear]),
                                             startPoint: CGPoint(x: edge - feather / 2, y: 0), endPoint: CGPoint(x: edge + feather / 2, y: 0)))
            }
        }
        .frame(width: available, height: Bar.height)
    }
}

/// Chữ chạy cho tên bài (khi chưa có lời): vừa chỗ thì đứng yên; dài thì dừng ở đầu để đọc,
/// rồi chạy liền vòng sang trái, hai mép mờ dần để thấy còn chữ.
enum Marquee {
    static let speed: CGFloat = 32      // điểm mỗi giây
    static let pause: Double = 2.2      // dừng ở đầu mỗi vòng
    static let gap: CGFloat = 70        // khoảng cách giữa hết tên và đầu tên lặp lại

    /// Độ dời sang trái tại thời điểm `t` (giây). 0 khi tên vừa chỗ.
    static func shift(textWidth w: CGFloat, available: CGFloat, time t: Double) -> CGFloat {
        guard w > available else { return 0 }
        let travel = w + gap
        let cycle = pause + Double(travel / speed)
        let phase = t.truncatingRemainder(dividingBy: cycle)
        return min(travel, CGFloat(max(0, phase - pause)) * speed)
    }
}

struct MarqueeText: View {
    let text: String
    let available: CGFloat
    let date: Date

    var body: some View {
        Canvas { g, size in
            var g = g
            g.readable()
            let font = BarFont(size: 15, weight: .medium)
            let w = g.textWidth(text, font)
            let midY = (size.height / 2).rounded()
            let room = size.width - Bar.textInset * 2
            let shift = Marquee.shift(textWidth: w, available: room, time: date.timeIntervalSinceReferenceDate)
            // Làm tròn theo điểm ảnh Touch Bar (2x) để chữ không rung khi chạy
            let x = Bar.textInset - (shift * 2).rounded() / 2
            g.drawText(text, font, .white, at: CGPoint(x: x, y: midY))
            guard w > room else { return }
            g.drawText(text, font, .white, at: CGPoint(x: x + w + Marquee.gap, y: midY))
            // Tên dài: mép phải luôn mờ dần, mép trái mờ khi chữ đã chạy khỏi đầu
            g.blendMode = .destinationOut
            g.fill(Path(CGRect(x: size.width - 18, y: 0, width: 18, height: size.height)),
                   with: .linearGradient(Gradient(colors: [.clear, .black]), startPoint: CGPoint(x: size.width - 18, y: 0), endPoint: CGPoint(x: size.width, y: 0)))
            if shift > 0 && shift < w + Marquee.gap {
                g.fill(Path(CGRect(x: 0, y: 0, width: 14, height: size.height)),
                       with: .linearGradient(Gradient(colors: [.black, .clear]), startPoint: .zero, endPoint: CGPoint(x: 14, y: 0)))
            }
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
        TimelineView(.animation(minimumInterval: Bar.frame, paused: !ui.active || !np.isPlaying)) { ctx in
            let levels = current(ctx.date)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<AudioMeter.bandCount, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color(white: 0.9))
                        .frame(width: 2.5, height: max(2, levels[i] * 20))
                }
            }
            .frame(height: 20, alignment: .bottom)
            .readable()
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
            let showNext = Settings.shared.showUpNext && np.nextTitle != nil && np.duration > 0 && pos / np.duration > 0.8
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
            .readable()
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
            Text(" / " + fmt(np.duration)).foregroundStyle(Bar.subtle)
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
                    .foregroundStyle(Bar.subtle)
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

// MARK: Chữ dễ đọc trên nền sáng

extension GraphicsContext {
    /// Thêm bóng đen quanh mọi thứ vẽ sau đó (chỉ khi có nền ảnh/video).
    mutating func readable() {
        guard Bar.backdropOn else { return }
        addFilter(.shadow(color: .black.opacity(0.95), radius: 1.2))
        addFilter(.shadow(color: .black.opacity(0.7), radius: 3.5))
    }
}

extension View {
    /// Bóng đen quanh chữ SwiftUI khi có nền ảnh/video.
    func readable() -> some View {
        shadow(color: .black.opacity(Bar.backdropOn ? 0.95 : 0), radius: 1.2)
            .shadow(color: .black.opacity(Bar.backdropOn ? 0.7 : 0), radius: 3.5)
    }
}

/// Viền xanh 1 điểm sát rìa vùng vẽ được + dấu ở 4 góc + thước đo 10 điểm ở hai đầu.
struct EdgeTest: View {
    var body: some View {
        Canvas { g, size in
            let green = Color(red: 0.2, green: 1, blue: 0.3)
            g.stroke(Path(CGRect(x: 0.5, y: 0.5, width: size.width - 1, height: size.height - 1)), with: .color(green), lineWidth: 1)
            for (x, y) in [(0.0, 0.0), (size.width - 6, 0.0), (0.0, size.height - 6), (size.width - 6, size.height - 6)] {
                g.fill(Path(CGRect(x: x, y: y, width: 6, height: 6)), with: .color(.white))
            }
            // Vạch mỗi 10 điểm từ hai đầu để ước lượng phần bị che (nếu có)
            for i in 1...5 {
                let h: CGFloat = i % 5 == 0 ? 10 : 5
                g.fill(Path(CGRect(x: CGFloat(i) * 10, y: size.height / 2 - h / 2, width: 1, height: h)), with: .color(green))
                g.fill(Path(CGRect(x: size.width - 1 - CGFloat(i) * 10, y: size.height / 2 - h / 2, width: 1, height: h)), with: .color(green))
            }
            let label = g.resolve(Text("Vùng vẽ được: \(Int(size.width))×\(Int(size.height)) điểm · viền xanh = mép ngoài cùng")
                .font(.system(size: 12, weight: .semibold)).foregroundColor(green))
            g.draw(label, at: CGPoint(x: size.width / 2, y: size.height / 2), anchor: .center)
        }
        .allowsHitTesting(false)
    }
}
