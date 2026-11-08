import Foundation
import UniformTypeIdentifiers

/// Cấu hình người dùng, lưu trong UserDefaults. Mọi view và AppDelegate đọc chung một bản.
/// Thêm tuỳ chọn mới: thêm một thuộc tính @Published có didSet lưu lại, đọc giá trị cũ trong init.
@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    // MARK: Chế độ

    /// Thứ tự ưu tiên khi nhiều chế độ cùng có nội dung (đầu danh sách thắng).
    @Published var modeOrder: [DisplayMode] { didSet { d.set(modeOrder.map(\.rawValue), forKey: "modeOrder") } }
    @Published var disabledModes: Set<DisplayMode> { didSet { d.set(disabledModes.map(\.rawValue), forKey: "disabledModes") } }
    /// Không nghe nhạc, không gõ code thì vẫn giữ đồng hồ trên Touch Bar.
    @Published var clockWhenIdle: Bool { didSet { d.set(clockWhenIdle, forKey: "clockWhenIdle") } }

    func isEnabled(_ m: DisplayMode) -> Bool { !disabledModes.contains(m) }
    func setEnabled(_ m: DisplayMode, _ on: Bool) {
        if on { disabledModes.remove(m) } else { disabledModes.insert(m) }
    }

    // MARK: Lời bài hát

    @Published var showDisc: Bool { didSet { d.set(showDisc, forKey: "showDisc") } }
    @Published var showMeter: Bool { didSet { d.set(showMeter, forKey: "showMeter") } }
    @Published var showUpNext: Bool { didSet { d.set(showUpNext, forKey: "showUpNext") } }
    @Published var autoCalibrate: Bool { didSet { d.set(autoCalibrate, forKey: "autoCalibrate") } }

    // MARK: Đồng hồ

    @Published var clockSeconds: Bool { didSet { d.set(clockSeconds, forKey: "clockSeconds") } }

    // MARK: Cử chỉ

    enum SwipeLeftAction: String, CaseIterable { case switchMode, nextTrack }
    @Published var swipeLeftAction: SwipeLeftAction { didSet { d.set(swipeLeftAction.rawValue, forKey: "swipeLeftAction") } }
    enum SwipeRightAction: String, CaseIterable { case previousTrack, switchMode }
    @Published var swipeRightAction: SwipeRightAction { didSet { d.set(swipeRightAction.rawValue, forKey: "swipeRightAction") } }

    // MARK: Nền

    /// "" = nền đen; "bundled:<tên>" = nền có sẵn; còn lại là đường dẫn file người dùng thêm.
    @Published var background: String { didSet { d.set(background, forKey: "background"); updateBackdropFlag() } }
    /// Độ tối phủ lên nền để chữ luôn dễ đọc (0 = không phủ, 0.8 = rất tối).
    @Published var backgroundDim: Double { didSet { d.set(backgroundDim, forKey: "backgroundDim") } }
    enum BackgroundMode: String, CaseIterable { case single, carousel }
    /// Một nền, hoặc băng chuyền: các ảnh của bạn chạy nối đuôi nhau thành vòng.
    @Published var backgroundMode: BackgroundMode {
        didSet { d.set(backgroundMode.rawValue, forKey: "backgroundMode"); updateBackdropFlag() }
    }
    /// Tốc độ băng chuyền (điểm mỗi giây).
    @Published var carouselSpeed: Double { didSet { d.set(carouselSpeed, forKey: "carouselSpeed") } }
    /// Vùng cắt đã chỉnh cho từng nền (id nền → [tâm x, tâm y, độ phóng]).
    @Published var crops: [String: [Double]] { didSet { d.set(crops, forKey: "crops") } }

    func crop(for id: String) -> Crop { Crop(crops[id]) }
    func setCrop(_ c: Crop, for id: String) { crops[id] = c.array }

    // MARK: Tập trung & nghỉ

    @Published var focusWork: Int { didSet { d.set(focusWork, forKey: "focusWork") } }
    @Published var focusShortBreak: Int { didSet { d.set(focusShortBreak, forKey: "focusShortBreak") } }
    @Published var focusLongBreak: Int { didSet { d.set(focusLongBreak, forKey: "focusLongBreak") } }
    @Published var focusRounds: Int { didSet { d.set(focusRounds, forKey: "focusRounds") } }
    @Published var focusSound: Bool { didSet { d.set(focusSound, forKey: "focusSound") } }

    // MARK: Linh vật, sticker, hiệu ứng

    /// Linh vật chạy trong chế độ Claude: id trong `Mascot.all`, hoặc "photo" (làm từ ảnh).
    @Published var mascot: String { didSet { d.set(mascot, forKey: "mascot") } }
    /// Sticker đang dán lên Touch Bar (tên file trong thư mục sticker), "" = không dán.
    @Published var sticker: String { didSet { d.set(sticker, forKey: "sticker") } }
    /// Vị trí sticker theo chiều ngang thanh, 0 = trái, 1 = phải.
    @Published var stickerX: Double { didSet { d.set(stickerX, forKey: "stickerX") } }

    enum Transition: String, CaseIterable { case cube, slide, fade }
    @Published var transition: Transition { didSet { d.set(transition.rawValue, forKey: "transition"); Bar.transition = transition } }
    /// Hạt sáng trôi trên nền.
    @Published var particles: Bool { didSet { d.set(particles, forKey: "particles") } }
    /// Độ sáng phần mềm của cả thanh (0.3...1): phủ lớp tối lên mọi thứ. Không vượt độ sáng phần cứng
    /// (macOS tự chỉnh theo cảm biến ánh sáng, không có API cho app).
    @Published var barBrightness: Double { didSet { d.set(barBrightness, forKey: "barBrightness") } }
    /// Tắt nhanh nền (vẫn nhớ nền đã chọn).
    @Published var showBackground: Bool { didSet { d.set(showBackground, forKey: "showBackground"); updateBackdropFlag() } }

    /// Nền riêng cho từng chế độ (tên chế độ → lựa chọn). Không có = theo nền chung;
    /// "none" = không nền; "carousel" = băng chuyền ảnh; còn lại là id nền.
    @Published var modeBackgrounds: [String: String] { didSet { d.set(modeBackgrounds, forKey: "modeBackgrounds"); updateBackdropFlag() } }
    /// Chế độ đang hiện trên thanh (AppDelegate cập nhật) để biết dùng nền nào.
    var activeMode: DisplayMode = .lyrics { didSet { if activeMode != oldValue { updateBackdropFlag() } } }

    enum BackdropChoice: Equatable { case none, carousel, media(String) }

    func modeBackground(_ m: DisplayMode) -> String { modeBackgrounds[m.rawValue] ?? "" }
    func setModeBackground(_ v: String, for m: DisplayMode) { modeBackgrounds[m.rawValue] = v.isEmpty ? nil : v }

    /// Nền thật sự hiện khi đang ở chế độ `mode`.
    func backdrop(for mode: DisplayMode) -> BackdropChoice {
        Self.resolveBackdrop(override: modeBackgrounds[mode.rawValue], showBackground: showBackground,
                             background: background, backgroundMode: backgroundMode) { Backdrop.find($0) != nil }
    }

    /// Quy tắc chọn nền: công tắc "Hiện nền" tắt thì không nền; chế độ có nền riêng thì dùng nền đó
    /// (nền riêng đã bị xoá thì quay về nền chung); không thì theo nền chung.
    nonisolated static func resolveBackdrop(override: String?, showBackground: Bool, background: String,
                                backgroundMode: BackgroundMode, exists: (String) -> Bool) -> BackdropChoice {
        guard showBackground else { return .none }
        let global: BackdropChoice = backgroundMode == .carousel ? .carousel
            : (background.isEmpty || !exists(background) ? .none : .media(background))
        switch override {
        case nil, "": return global
        case "none": return .none
        case "carousel": return .carousel
        case let id?: return exists(id) ? .media(id) : global
        }
    }

    /// Có nền ảnh/video đang hiện không (để chữ thêm bóng cho dễ đọc).
    private func updateBackdropFlag() {
        Bar.backdropOn = backdrop(for: activeMode) != .none
    }
    /// Tắt nhanh chữ: chỉ còn nền, đĩa than, thanh đo âm.
    @Published var showText: Bool { didSet { d.set(showText, forKey: "showText") } }
    /// Bo góc và làm tối dần ở mép cho hình liền với viền kính đen của Touch Bar; 0 = tắt.
    @Published var edgeFade: Double { didSet { d.set(edgeFade, forKey: "edgeFade") } }
    /// Nền sáng lên theo nhịp trống (từ thanh đo âm).
    @Published var beatPulse: Bool { didSet { d.set(beatPulse, forKey: "beatPulse") } }
    /// Cắm / rút sạc thì Touch Bar hiện hiệu ứng pin vài giây.
    @Published var chargeEffect: Bool { didSet { d.set(chargeEffect, forKey: "chargeEffect") } }

    private init() {
        let order = (d.stringArray(forKey: "modeOrder") ?? []).compactMap(DisplayMode.init(rawValue:))
        // Chế độ mới thêm sau vẫn có mặt; Claude chỉ hiện khi đang trả lời nên đứng đầu (đổi được)
        let missing = DisplayMode.allCases.filter { !order.contains($0) }
        // Claude và Tập trung chỉ hiện khi đang chạy nên đứng đầu (đổi được)
        let front = [DisplayMode.claude, .focus].filter { missing.contains($0) }
        modeOrder = front + order + missing.filter { !front.contains($0) }
        disabledModes = Set((d.stringArray(forKey: "disabledModes") ?? []).compactMap(DisplayMode.init(rawValue:)))
        clockWhenIdle = d.object(forKey: "clockWhenIdle") as? Bool ?? false
        showDisc = d.object(forKey: "showDisc") as? Bool ?? true
        showMeter = d.object(forKey: "showMeter") as? Bool ?? true
        showUpNext = d.object(forKey: "showUpNext") as? Bool ?? true
        autoCalibrate = d.object(forKey: "autoCalibrate") as? Bool ?? true
        clockSeconds = d.object(forKey: "clockSeconds") as? Bool ?? true
        swipeLeftAction = SwipeLeftAction(rawValue: d.string(forKey: "swipeLeftAction") ?? "") ?? .switchMode
        swipeRightAction = SwipeRightAction(rawValue: d.string(forKey: "swipeRightAction") ?? "") ?? .previousTrack
        background = d.string(forKey: "background") ?? ""
        backgroundDim = d.object(forKey: "backgroundDim") as? Double ?? 0.45
        // Đọc được cả số lẫn chữ số (giá trị ghi bằng lệnh `defaults` là chữ)
        backgroundMode = BackgroundMode(rawValue: d.string(forKey: "backgroundMode") ?? "") ?? .single
        modeBackgrounds = (d.dictionary(forKey: "modeBackgrounds") as? [String: String]) ?? [:]
        carouselSpeed = d.object(forKey: "carouselSpeed") as? Double ?? 24
        crops = (d.dictionary(forKey: "crops") ?? [:]).compactMapValues { v in
            (v as? [Any])?.compactMap { ($0 as? NSNumber)?.doubleValue ?? Double("\($0)") }
        }
        focusWork = d.object(forKey: "focusWork") as? Int ?? 25
        focusShortBreak = d.object(forKey: "focusShortBreak") as? Int ?? 5
        focusLongBreak = d.object(forKey: "focusLongBreak") as? Int ?? 15
        focusRounds = d.object(forKey: "focusRounds") as? Int ?? 4
        focusSound = d.object(forKey: "focusSound") as? Bool ?? true
        mascot = d.string(forKey: "mascot") ?? "mochi"
        sticker = d.string(forKey: "sticker") ?? ""
        stickerX = d.object(forKey: "stickerX") as? Double ?? 0.62
        transition = Transition(rawValue: d.string(forKey: "transition") ?? "") ?? .cube
        particles = d.object(forKey: "particles") as? Bool ?? false
        beatPulse = d.object(forKey: "beatPulse") as? Bool ?? false
        chargeEffect = d.object(forKey: "chargeEffect") as? Bool ?? true
        edgeFade = d.object(forKey: "edgeFade") as? Double ?? 0.6
        barBrightness = d.object(forKey: "barBrightness") as? Double ?? 1
        showBackground = d.object(forKey: "showBackground") as? Bool ?? true
        showText = d.object(forKey: "showText") as? Bool ?? true
        Bar.transition = transition
        updateBackdropFlag()
    }
}

/// Một nền: có sẵn trong app hoặc do người dùng thêm.
struct Backdrop: Identifiable, Hashable {
    let id: String          // giá trị lưu trong Settings.background
    let name: String
    let url: URL
    var isVideo: Bool { UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true }

    static let bundledNames: [(String, String)] = [
        ("aurora", "Cực quang"), ("fluid", "Lụa tím"), ("neon-city", "Phố đêm"),
        ("rain-glass", "Mưa trên kính"), ("clouds", "Mây trôi"), ("stars", "Trời sao"),
        // Nền chủ đề vẽ bằng code (Tools/ThemeBackgrounds.swift)
        ("snow-night", "Tuyết rơi trong đêm"), ("santa", "Ông già Noel"), ("christmas", "Giáng sinh"), ("halloween", "Halloween"),
        ("sakura", "Hoa anh đào"), ("fireworks-tet", "Pháo hoa Tết"), ("waves", "Sóng biển"),
    ]

    static var bundled: [Backdrop] {
        bundledNames.compactMap { file, name in
            Bundle.main.url(forResource: file, withExtension: "mp4", subdirectory: "Backgrounds")
                .map { Backdrop(id: "bundled:" + file, name: name, url: $0) }
        }
    }

    /// Thư mục chứa nền người dùng thêm (được chép vào đây để không mất khi file gốc bị xoá).
    /// `--demo-backgrounds <thư mục>`: dùng ảnh mẫu trong thư mục đó (quay demo, không lộ ảnh thật).
    static var userFolder: URL {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--demo-backgrounds"), i + 1 < args.count {
            return URL(fileURLWithPath: args[i + 1], isDirectory: true)
        }
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TouchBarStudio/Backgrounds")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static var user: [Backdrop] {
        let files = (try? FileManager.default.contentsOfDirectory(at: userFolder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        return files
            .filter { UTType(filenameExtension: $0.pathExtension).map { $0.conforms(to: .movie) || $0.conforms(to: .image) } == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { Backdrop(id: $0.path, name: $0.deletingPathExtension().lastPathComponent, url: $0) }
    }

    static func find(_ id: String) -> Backdrop? {
        guard !id.isEmpty else { return nil }
        if id.hasPrefix("bundled:") { return bundled.first { $0.id == id } }
        let u = URL(fileURLWithPath: id)
        return FileManager.default.fileExists(atPath: id) ? Backdrop(id: id, name: u.lastPathComponent, url: u) : nil
    }

    /// Chép file người dùng chọn vào thư mục nền, trả về nền mới.
    static func importFile(_ src: URL) throws -> Backdrop {
        var dst = userFolder.appendingPathComponent(src.lastPathComponent)
        var n = 2
        while FileManager.default.fileExists(atPath: dst.path) {
            dst = userFolder.appendingPathComponent("\(src.deletingPathExtension().lastPathComponent) \(n).\(src.pathExtension)")
            n += 1
        }
        try FileManager.default.copyItem(at: src, to: dst)
        return Backdrop(id: dst.path, name: dst.deletingPathExtension().lastPathComponent, url: dst)
    }
}
