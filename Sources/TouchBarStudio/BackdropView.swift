import AppKit
import AVFoundation
import SwiftUI

/// Nền của Touch Bar: đen, ảnh hoặc video lặp (cắt theo vùng người dùng chọn), phủ một lớp tối
/// để chữ dễ đọc, rồi tới các lớp trang trí: nhịp nền, hạt sáng, sticker.
struct BarBackground: View {
    @ObservedObject var ui: BarUI
    var meter: AudioMeter?
    @ObservedObject var settings = Settings.shared

    var body: some View {
        ZStack {
            Color.black
            // Mỗi chế độ có thể có nền riêng hoặc tắt nền; không thì theo nền chung
            switch settings.backdrop(for: ui.mode) {
            case .none:
                EmptyView()
            case .carousel:
                if case let items = Backdrop.user.filter({ !$0.isVideo }), !items.isEmpty {
                    CarouselBackdrop(items: items, ui: ui)
                    Color.black.opacity(settings.backgroundDim)
                }
            case .media(let id):
                if let b = Backdrop.find(id) {
                    MediaBackdrop(url: b.url, isVideo: b.isVideo, crop: settings.crop(for: b.id), playing: ui.active)
                    Color.black.opacity(settings.backgroundDim)
                }
            }
            if settings.beatPulse, let meter { BeatPulse(meter: meter, ui: ui) }
            if settings.particles { Particles(ui: ui) }
            // Tối dần về mép (chỉ phủ nền, chữ vẫn sáng) cho liền với viền kính đen
            if settings.edgeFade > 0 { EdgeVignette(strength: settings.edgeFade) }
            if let url = Sticker.url(named: settings.sticker), let img = Self.image(url) {
                GeometryReader { geo in
                    let h = Bar.height
                    let w = img.size.width / img.size.height * h
                    Image(nsImage: img).resizable().interpolation(.high)
                        .frame(width: w, height: h)
                        .position(x: w / 2 + (geo.size.width - w) * settings.stickerX, y: geo.size.height / 2)
                }
            }
        }
        .clipped()
    }

    /// Ảnh sticker đọc một lần rồi giữ lại (body vẽ lại liên tục).
    nonisolated(unsafe) private static var cache: (URL, NSImage)?
    private static func image(_ u: URL) -> NSImage? {
        if let c = cache, c.0 == u { return c.1 }
        guard let img = NSImage(contentsOf: u) else { return nil }
        cache = (u, img)
        return img
    }
}

/// Ảnh hoặc video nền vẽ lên một lớp (CALayer) với `contentsRect` là vùng cắt đã chọn.
/// Video vẽ từng khung (IOSurface) thay vì AVPlayerLayer vì Touch Bar vẽ lại lớp ở tiến trình khác
/// và không hiện lớp video đặc biệt.
struct MediaBackdrop: NSViewRepresentable {
    let url: URL
    let isVideo: Bool
    let crop: Crop
    let playing: Bool

    func makeNSView(context: Context) -> MediaLayerView { MediaLayerView() }

    func updateNSView(_ v: MediaLayerView, context: Context) {
        v.crop = crop
        if isVideo { v.loadVideo(url); v.setPlaying(playing) } else { v.loadImage(url) }
    }

    static func dismantleNSView(_ v: MediaLayerView, coordinator: ()) { v.stop() }
}

final class MediaLayerView: NSView {
    private var player: AVPlayer?
    private var output: AVPlayerItemVideoOutput?
    private var timer: Timer?
    private var url: URL?
    private var endObserver: NSObjectProtocol?
    private var playing = false
    private var mediaSize = CGSize.zero
    private var isImage = false
    var crop = Crop() { didSet { if crop != oldValue { isImage ? renderImage() : applyCrop() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resize
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        if isImage { renderImage() } else { applyCrop() }
    }

    /// Đặt vùng cắt. `contentsRect` của lớp trên macOS tính từ góc dưới trái nên lật trục dọc.
    private func applyCrop() {
        let bar = bounds.size == .zero ? CGSize(width: Bar.width, height: Bar.height) : bounds.size
        let r = Crop.rect(media: mediaSize, bar: bar, crop: crop)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contentsRect = CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
        CATransaction.commit()
    }

    func loadImage(_ u: URL) {
        guard u != url else { return }
        stop()
        url = u
        isImage = true
        renderImage()
    }

    // Ảnh tĩnh: cắt sẵn đúng vùng chọn ở đúng cỡ điểm ảnh của thanh (~0,5 MB) thay vì giữ cả ảnh gốc
    // trong bộ nhớ / GPU. Làm ở luồng nền; khi đang kéo chỉnh vùng cắt chỉ làm yêu cầu mới nhất.
    private static let imageQueue = DispatchQueue(label: "backdrop-image", qos: .userInitiated)
    private var rendered: (url: URL, crop: Crop, px: CGSize)?
    private var rendering = false
    private var wantsRender = false

    private func renderImage() {
        guard isImage, let u = url else { return }
        let bar = bounds.size == .zero ? CGSize(width: Bar.width, height: Bar.height) : bounds.size
        let scale = window?.backingScaleFactor ?? 2
        let px = CGSize(width: (bar.width * scale).rounded(), height: (bar.height * scale).rounded())
        if let r = rendered, r.url == u, r.crop == crop, r.px == px { return }
        guard !rendering else { wantsRender = true; return }
        rendering = true
        let crop = self.crop
        Self.imageQueue.async { [weak self] in
            let img = ImageLoad.cropped(u, crop: crop, pixels: px)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.rendering = false
                    if self.url == u, self.isImage {
                        self.rendered = (u, crop, px)
                        CATransaction.begin()
                        CATransaction.setDisableActions(true)
                        self.layer?.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
                        self.layer?.contents = img
                        CATransaction.commit()
                    }
                    if self.wantsRender { self.wantsRender = false; self.renderImage() }
                }
            }
        }
    }

    func loadVideo(_ u: URL) {
        guard u != url else { return }
        stop()
        url = u
        let asset = AVURLAsset(url: u)
        Task { @MainActor [weak self] in
            // Giải mã nhỏ lại (rộng tối đa 2170 px) dù video gốc là 4K, đỡ tốn CPU; vùng cắt vẫn đủ nét
            var attrs: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                                        kCVPixelBufferIOSurfacePropertiesKey as String: [:]]
            var size = CGSize(width: 16, height: 9)
            if let track = try? await asset.loadTracks(withMediaType: .video).first,
               let natural = try? await track.load(.naturalSize), natural.width > 0 {
                let t = (try? await track.load(.preferredTransform)) ?? .identity
                let r = CGRect(origin: .zero, size: natural).applying(t)
                size = CGSize(width: abs(r.width), height: abs(r.height))
                let w = min(2170, size.width)
                attrs[kCVPixelBufferWidthKey as String] = Int(w)
                attrs[kCVPixelBufferHeightKey as String] = Int((w * size.height / size.width).rounded())
            }
            guard let self, self.url == u else { return }
            self.mediaSize = size
            self.applyCrop()
            let item = AVPlayerItem(asset: asset)
            let out = AVPlayerItemVideoOutput(pixelBufferAttributes: attrs)
            item.add(out)
            let p = AVPlayer(playerItem: item)
            p.isMuted = true
            p.actionAtItemEnd = .none
            self.endObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
            ) { [weak p] _ in p?.seek(to: .zero); p?.play() }
            self.player = p
            self.output = out
            self.applyPlaying()
        }
    }

    func setPlaying(_ on: Bool) {
        playing = on
        applyPlaying()
    }

    private func applyPlaying() {
        guard let p = player else { return }
        if playing {
            p.play()
            if timer == nil {
                let t = Timer(timeInterval: Bar.frame, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.drawFrame() }
                }
                RunLoop.main.add(t, forMode: .common)
                timer = t
            }
        } else {
            p.pause()
            timer?.invalidate()
            timer = nil
        }
    }

    private func drawFrame() {
        guard let out = output else { return }
        let t = out.itemTime(forHostTime: CACurrentMediaTime())
        guard out.hasNewPixelBuffer(forItemTime: t),
              let pb = out.copyPixelBuffer(forItemTime: t, itemTimeForDisplay: nil),
              let surface = CVPixelBufferGetIOSurface(pb)?.takeUnretainedValue() else { return }
        // Gắn thẳng vùng nhớ khung hình (IOSurface) vào lớp, không chép thành ảnh: đỡ gần nửa CPU
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = surface
        CATransaction.commit()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player?.pause()
        player = nil
        output = nil
        if let o = endObserver { NotificationCenter.default.removeObserver(o) }
        endObserver = nil
        url = nil
        isImage = false
        rendered = nil
        layer?.contents = nil
    }
}

/// Băng chuyền: các ảnh của người dùng chạy nối đuôi nhau sang trái thành vòng liền.
///
/// Dùng một dải lớp (CALayer) và hoạt ảnh Core Animation chạy đều trong render server thay vì
/// vẽ lại Canvas mỗi khung: không tốn CPU tiến trình chính, không bị bước nhảy làm tròn 0,5 điểm
/// (24 điểm/giây ở 30 khung = 0,8 điểm/khung, làm tròn thành 0,5/1,0 xen kẽ nên giật).
struct CarouselBackdrop: NSViewRepresentable {
    let items: [Backdrop]
    @ObservedObject var ui: BarUI
    @ObservedObject var settings = Settings.shared

    func makeNSView(context: Context) -> CarouselLayerView { CarouselLayerView() }

    func updateNSView(_ v: CarouselLayerView, context: Context) {
        v.configure(items: items, crops: items.map { settings.crop(for: $0.id) },
                    speed: settings.carouselSpeed, running: ui.active)
    }
}

final class CarouselLayerView: NSView {
    private let strip = CALayer()
    private var items: [Backdrop] = []
    private var crops: [Crop] = []
    private var speed = 0.0
    private var running = true
    private var builtFor: (size: CGSize, key: String)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        strip.anchorPoint = .zero
        layer?.addSublayer(strip)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(items: [Backdrop], crops: [Crop], speed: Double, running: Bool) {
        self.items = items; self.crops = crops; self.speed = speed
        rebuildIfNeeded()
        setRunning(running)
    }

    override func layout() {
        super.layout()
        rebuildIfNeeded()
    }

    /// Dựng lại dải ảnh và hoạt ảnh khi đổi ảnh, vùng cắt, tốc độ hoặc cỡ thanh.
    private func rebuildIfNeeded() {
        let size = bounds.size
        guard size.width > 0, size.height > 0, !items.isEmpty else { return }
        let key = "\(items.map(\.id))|\(crops.map(\.array))|\(speed)"
        if let b = builtFor, b.size == size, b.key == key { return }
        builtFor = (size, key)

        let tile = Carousel.tileWidth(count: items.count, barWidth: size.width)
        let tileSize = CGSize(width: tile, height: size.height)
        // Giải mã ảnh ở luồng nền (mỗi ảnh vài chục ms), xong mới dựng dải trên luồng chính
        let items = self.items, crops = self.crops
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let imgs = CarouselCache.images(items, crops: crops, tile: tileSize)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.builtFor?.key == key, self.builtFor?.size == size else { return }
                    self.build(imgs, tile: tile, size: size)
                }
            }
        }
    }

    private func build(_ imgs: [CGImage?], tile: CGFloat, size: CGSize) {
        let loop = CGFloat(imgs.count) * tile
        // Đủ ô để phủ cả thanh khi dải đã dời hết một vòng
        let total = imgs.count + Int(ceil(size.width / tile)) + 1

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        strip.removeAllAnimations()
        strip.sublayers?.forEach { $0.removeFromSuperlayer() }
        let scale = window?.backingScaleFactor ?? 2
        for i in 0..<total {
            let l = CALayer()
            l.contentsScale = scale
            l.contents = imgs[i % imgs.count]
            l.contentsGravity = .resize
            l.frame = CGRect(x: CGFloat(i) * tile, y: 0, width: tile - 1, height: size.height)
            strip.addSublayer(l)
        }
        strip.frame = CGRect(x: 0, y: 0, width: CGFloat(total) * tile, height: size.height)
        CATransaction.commit()

        guard speed > 0, loop > 0 else { return }
        let a = CABasicAnimation(keyPath: "position.x")
        a.fromValue = 0
        a.toValue = -loop
        a.duration = Double(loop) / speed
        a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .linear)
        a.isRemovedOnCompletion = false
        strip.add(a, forKey: "scroll")
        // Giữ trạng thái dừng/chạy hiện tại cho hoạt ảnh mới
        let wasRunning = running
        running = true
        setRunning(wasRunning)
    }

    /// Dừng / chạy tiếp hoạt ảnh tại đúng chỗ đang dừng (cách tạm dừng chuẩn của Core Animation).
    private func setRunning(_ on: Bool) {
        guard on != running else { return }
        running = on
        if on {
            let paused = strip.timeOffset
            strip.speed = 1
            strip.timeOffset = 0
            strip.beginTime = 0
            strip.beginTime = strip.convertTime(CACurrentMediaTime(), from: nil) - paused
        } else {
            let now = strip.convertTime(CACurrentMediaTime(), from: nil)
            strip.speed = 0
            strip.timeOffset = now
        }
    }
}

/// Ảnh băng chuyền đã cắt sẵn theo vùng chọn và cỡ ô (cắt một lần, vẽ lại mỗi khung).
enum CarouselCache {
    nonisolated(unsafe) private static var cache: [String: CGImage] = [:]
    private static let lock = NSLock()

    static func images(_ items: [Backdrop], crops: [Crop], tile: CGSize) -> [CGImage?] {
        lock.lock(); defer { lock.unlock() }
        return zip(items, crops).map { image($0, tile: tile, crop: $1) }
    }

    private static func image(_ b: Backdrop, tile: CGSize, crop: Crop) -> CGImage? {
        let key = "\(b.id)|\(Int(tile.width))|\(crop.array)"
        if let c = cache[key] { return c }
        // Chỉ giải mã đủ nét cho đúng vùng cắt ở cỡ ô 2x (không giải mã ảnh gốc 3000 px)
        let img = ImageLoad.cropped(b.url, crop: crop, pixels: CGSize(width: (tile.width * 2).rounded(), height: (tile.height * 2).rounded()))
        // Bỏ bản cũ của ảnh này (vùng cắt / cỡ ô cũ) để bộ nhớ không phình
        cache = cache.filter { !$0.key.hasPrefix(b.id + "|") }
        cache[key] = img
        return img
    }
}

/// Lớp tối dần ở mép: hai đầu đậm và rộng hơn, trên dưới mỏng.
struct EdgeVignette: View {
    let strength: Double

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.85 * strength), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 34)
                Spacer(minLength: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.85 * strength)], startPoint: .leading, endPoint: .trailing).frame(width: 34)
            }
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.55 * strength), .clear], startPoint: .top, endPoint: .bottom).frame(height: 6)
                Spacer(minLength: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.55 * strength)], startPoint: .top, endPoint: .bottom).frame(height: 6)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Hạt sáng nhỏ trôi chậm lên trên, lấp lánh.
struct Particles: View {
    @ObservedObject var ui: BarUI

    var body: some View {
        TimelineView(.animation(minimumInterval: Bar.frame, paused: !ui.active)) { ctx in
            Canvas { g, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                for i in 0..<26 {
                    let seed = Double(i) * 12.9898
                    let fx = (sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1).magnitude
                    let speed = 0.08 + fx * 0.12
                    var x = (fx * size.width + CGFloat(sin(t * 0.3 + seed) * 18)).truncatingRemainder(dividingBy: size.width)
                    if x < 0 { x += size.width }
                    let y = size.height - CGFloat((t * speed + fx).truncatingRemainder(dividingBy: 1)) * (size.height + 6) + 3
                    let tw = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * (1.5 + fx * 3) + seed))
                    let r = 0.8 + fx * 1.3
                    g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.55 * tw)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Nền sáng lên theo tiếng trống (dải trầm của thanh đo âm).
struct BeatPulse: View {
    let meter: AudioMeter
    @ObservedObject var ui: BarUI

    var body: some View {
        TimelineView(.animation(minimumInterval: Bar.frame, paused: !ui.active)) { _ in
            let bass = meter.levels().map { Double($0[0] + $0[1]) / 2 } ?? 0
            LinearGradient(colors: [Color(red: 1, green: 0.5, blue: 0.35).opacity(0), Color(red: 1, green: 0.55, blue: 0.4).opacity(bass * 0.35)],
                           startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }
}
