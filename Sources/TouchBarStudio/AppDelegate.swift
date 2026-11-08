import AppKit
import SwiftUI
import Combine
import Carbon.HIToolbox

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let np = NowPlaying()
    private let ui = BarUI()
    private let meter = AudioMeter()
    private let code = CodeWatcher()
    private let claude = ClaudeWatcher()
    private let focus = FocusTimer()
    private let power = PowerWatcher()
    /// Đang hiện hiệu ứng cắm / rút sạc tới lúc này: giữ thanh custom kể cả khi người dùng đã ẩn.
    private var chargeUntil = Date.distantPast
    private var presenter: TouchBarPresenter!
    private var statusItem: NSStatusItem!
    private var previewWindow: NSWindow?
    private var bag = Set<AnyCancellable>()

    /// Người dùng tự ẩn bằng nút trên Control Strip; tự hiện lại khi đổi bài.
    private var userHidden = false
    /// Người dùng tự mở (nút Control Strip, menu, phím tắt): giữ thanh custom kể cả khi không nghe nhạc hay gõ code.
    private var userOpened = false
    private var lastTitle = ""

    func applicationDidFinishLaunching(_ note: Notification) {
        let barView = makeHostingView(scale: 1)
        barView.translatesAutoresizingMaskIntoConstraints = false
        let w = barView.widthAnchor.constraint(equalToConstant: Bar.width)
        w.priority = .defaultHigh
        w.isActive = true
        barView.heightAnchor.constraint(equalToConstant: Bar.height).isActive = true

        presenter = TouchBarPresenter(contentView: barView)
        presenter.onTrayTap = { [weak self] in self?.toggleFromTray() }
        presenter.installTrayButton()

        setupStatusItem()
        registerHotKey()
        let args = CommandLine.arguments
        func arg(_ name: String) -> String? { args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
        if args.contains("--demo") { np.startDemo(title: arg("--demo-title"), artist: arg("--demo-artist")) } else { np.start() }
        code.start()
        claude.start()
        power.onChange = { [weak self] e in self?.showCharge(e) }
        power.start()
        NotificationCenter.default.addObserver(forName: .previewCharge, object: nil, queue: .main) { [weak self] n in
            let plugged = n.object as? Bool ?? true
            MainActor.assumeIsolated { self?.showCharge(PowerWatcher.sample(plugged: plugged), force: true) }
        }
        // Lần mở đầu tiên: hiện thanh ngay để thấy app đang chạy, và mở cửa sổ Bắt đầu để cấp quyền
        if !UserDefaults.standard.bool(forKey: "welcomeShown") && !args.contains("--demo") {
            UserDefaults.standard.set(true, forKey: "welcomeShown")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                MainActor.assumeIsolated { self?.openBar(); self?.showWelcome() }
            }
        }
        // Đổi giai đoạn tập trung / nghỉ: hiện chế độ Tập trung và báo tên giai đoạn
        focus.onPhaseChange = { [weak self] phase in
            guard let self else { return }
            if phase != .idle { self.userHidden = false; self.ui.showToast(.focus) }
            self.updatePresentation()
        }
        // Claude bắt đầu / xong trả lời thì đổi chế độ ngay
        claude.$state.removeDuplicates().dropFirst()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.updatePresentation() } }
            .store(in: &bag)
        // Bắt đầu/ngừng gõ code thì đổi chế độ ngay, không đợi nhịp 1 giây
        code.$active.removeDuplicates().dropFirst()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.updatePresentation() } }
            .store(in: &bag)

        // Mỗi giây quyết định có chiếm Touch Bar hay không
        Timer.publish(every: 1, tolerance: 0.2, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.updatePresentation() }
            .store(in: &bag)

        if CommandLine.arguments.contains("--preview") { showPreview() }
        if CommandLine.arguments.contains("--settings") { showSettings() }
        // Đổi cài đặt thì áp dụng ngay
        Settings.shared.objectWillChange
            .sink { [weak self] _ in DispatchQueue.main.async { self?.updatePresentation() } }
            .store(in: &bag)

        // Lối gửi lệnh để kiểm thử tự động, đi đúng đường code như khi chạm Touch Bar:
        // gửi thông báo "com.nguyenvanhieu.TouchBarStudio.test" với object playPause/next/previous
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.nguyenvanhieu.TouchBarStudio.test"), object: nil, queue: .main
        ) { [weak self] n in
            let cmd = n.object as? String
            MainActor.assumeIsolated {
                switch cmd {
                case "playPause": self?.tapDisc()
                case "next": self?.np.send(.next)
                case "previous": self?.np.send(.previous)
                case "swipeLeft": self?.swipeLeft()
                case "swipeRight": self?.swipeRight()
                case "settings": self?.showSettings()
                case "guide": self?.showGuide()
                case "toggle": self?.toggleFromTray()
                case "openClock": self?.openBar(.clock)
                case "focusStart": self?.focus.start()
                case "focusStop": self?.focus.stop()
                case "tap": self?.tapBar()
                case "edgeTest": self?.ui.showEdgeTest()
                case "textOff": Settings.shared.showText = false
                case "textOn": Settings.shared.showText = true
                case "bgOff": Settings.shared.showBackground = false
                case "bgOn": Settings.shared.showBackground = true
                case "dim50": Settings.shared.barBrightness = 0.5
                case "dim100": Settings.shared.barBrightness = 1
                case "charge": self?.showCharge(PowerWatcher.sample(plugged: true), force: true)
                case "unplug": self?.showCharge(PowerWatcher.sample(plugged: false), force: true)
                default: break
                }
            }
        }
    }

    func applicationWillTerminate(_ note: Notification) {
        np.endCalibrationOnQuit()
        presenter.dismiss()
        meter.stop()
    }

    private func makeHostingView(scale: CGFloat) -> TouchHostingView {
        let root = LyricsBarView(np: np, ui: ui, code: code, meter: meter, claude: claude, focus: focus)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: Bar.width * scale, height: Bar.height * scale, alignment: .topLeading)
        let v = TouchHostingView(rootView: AnyView(root))
        v.scale = scale
        v.onHide = { [weak self] in
            self?.hideBar()
        }
        v.onTap = { [weak self] in self?.tapBar() }
        v.onDoubleTap = { [weak self] in self?.doubleTapBar() }
        v.onSwipeRight = { [weak self] in self?.swipeRight() }
        // Kéo chỉnh lệch lời chỉ có nghĩa khi đang hiện lời; chế độ khác thì cả thanh dùng để vuốt
        v.scrubEnabled = { [weak self] in self?.ui.mode == .lyrics }
        v.onSwipeLeft = { [weak self] in self?.swipeLeft() }
        v.onScrubStep = { [weak self] steps in
            self?.np.adjustOffset(by: Double(steps) * 0.5)
            self?.ui.showOffsetUntil = Date().addingTimeInterval(1.6)
        }
        return v
    }

    private func tapDisc() {
        np.send(.playPause)
        ui.flash(np.isPlaying ? "play.fill" : "pause.fill")
    }

    /// Chạm: ở chế độ Tập trung thì bắt đầu / tạm dừng bộ đếm, còn lại dừng / phát nhạc.
    private func tapBar() {
        if ui.mode == .focus { focus.togglePause(); updatePresentation(); return }
        tapDisc()
    }

    /// Chạm 2 lần: Tập trung thì sang giai đoạn kế, còn lại sang bài tiếp.
    private func doubleTapBar() {
        if ui.mode == .focus { if focus.clock.running { focus.skip() }; return }
        ui.flash("forward.end.fill")
        np.send(.next)
    }

    // MARK: Khi nào hiện trên Touch Bar

    private func updatePresentation() {
        writeDebugState()
        if np.title != lastTitle { lastTitle = np.title; userHidden = false }
        // Chọn kiểu hiển thị: người dùng vuốt chọn thì giữ (khi chế độ đó còn dùng được), không thì tự động
        let auto = autoMode
        if let m = manualMode, !availableModes.contains(m) { manualMode = nil }
        let mode = ModeRules.shown(manual: manualMode, auto: auto, available: availableModes)
        if ui.mode != mode { ui.mode = mode }
        // Hiện khi có chế độ đang có nội dung (theo cấu hình), hoặc người dùng đã vuốt chọn một chế độ.
        // Hiệu ứng sạc hiện vài giây cả khi thanh đang ẩn, xong thì trả lại như cũ.
        let charging = Date() < chargeUntil
        let want = charging || ((auto != nil || manualMode != nil || userOpened) && !userHidden)
        if want && !presenter.isPresented { presenter.present() }
        if !want && presenter.isPresented { presenter.dismiss() }
        let active = presenter.isPresented || previewWindow?.isVisible == true || settingsWindow?.isVisible == true
        if ui.active != active { ui.active = active }
        // Bộ đo âm chỉ chạy khi thanh đang hiện, đang phát nhạc và có chỗ dùng (thanh đo / nhịp nền):
        // để chạy luôn thì phần cứng âm thanh không bao giờ được nghỉ, tốn pin
        let s = Settings.shared
        let wantMeter = active && np.isPlaying && (s.showMeter || s.beatPulse)
        if wantMeter && !meter.isRunning { meter.start() } else if !wantMeter && meter.isRunning { meter.stop() }
        // Menu chỉ cần đúng khi đang mở: không dựng lại các menu con mỗi giây
        if menuOpen { refreshMenu() }
    }

    private var lastDebugSig = "", lastDebugWrite = Date.distantPast
    fileprivate var menuOpen = false

    private func writeDebugState() {
        var s = np.debugState()
        s["presented"] = presenter.isPresented
        s["mode"] = ui.mode.rawValue
        s["claude"] = "\(claude.state)"
        s["userHidden"] = userHidden
        s["manualMode"] = manualMode?.rawValue ?? "-"
        // Ghi đĩa chỉ khi trạng thái đổi (hoặc 10 giây một lần), không ghi mỗi giây: đỡ đánh thức ổ đĩa
        var bare = s
        bare["position"] = nil
        let sig = (try? JSONSerialization.data(withJSONObject: bare, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? ""
        if sig == lastDebugSig && Date().timeIntervalSince(lastDebugWrite) < 10 { return }
        lastDebugSig = sig; lastDebugWrite = Date()
        s["time"] = Date().timeIntervalSince1970
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("TouchBarStudio")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let d = try? JSONSerialization.data(withJSONObject: s, options: [.sortedKeys]) {
            try? d.write(to: dir.appendingPathComponent("state.json"))
        }
    }

    // MARK: Hiệu ứng cắm / rút sạc

    /// `force`: nút Xem thử / lệnh kiểm thử, hiện cả khi đã tắt hiệu ứng trong cài đặt.
    private func showCharge(_ e: ChargeEvent, force: Bool = false) {
        guard force || Settings.shared.chargeEffect else { Log.write("power: hiệu ứng sạc đang tắt trong Cài đặt"); return }
        ui.showCharge(e)
        chargeUntil = Date().addingTimeInterval(ChargeOverlay.duration + 0.4)
        updatePresentation()
        DispatchQueue.main.asyncAfter(deadline: .now() + ChargeOverlay.duration + 0.5) { [weak self] in
            MainActor.assumeIsolated { self?.updatePresentation() }
        }
    }

    // MARK: Đổi kiểu hiển thị bằng cách vuốt từ phải sang trái

    /// Chế độ người dùng vuốt chọn; nil = tự động.
    private var manualMode: DisplayMode?

    /// Đang nghe nhạc, hoặc vừa dừng chưa quá 30 giây.
    private var musicOn: Bool {
        np.hasTrack && (np.isPlaying || Date().timeIntervalSince(np.lastPlayingDate) < 30)
    }

    /// Chế độ tự chọn theo thứ tự ưu tiên trong cài đặt; nil = không có gì để hiện.
    private var autoMode: DisplayMode? {
        let s = Settings.shared
        return ModeRules.auto(order: s.modeOrder, disabled: s.disabledModes,
                              codeActive: code.active, musicOn: musicOn, clockWhenIdle: s.clockWhenIdle,
                              claudeActive: s.isEnabled(.claude) && claude.state != .idle,
                              focusActive: focus.clock.running)
    }

    /// Các chế độ đang bật, theo thứ tự ưu tiên (cũng là thứ tự vuốt).
    /// Chế độ chưa có nội dung vẫn vuốt tới được, khi đó hiện màn chờ (vd. "Chưa phát nhạc").
    private var availableModes: [DisplayMode] {
        ModeRules.available(order: Settings.shared.modeOrder, disabled: Settings.shared.disabledModes)
    }

    private func swipeLeft() { handleSwipe(left: true) }
    private func swipeRight() { handleSwipe(left: false) }

    private func handleSwipe(left: Bool) {
        let s = Settings.shared
        switch ModeRules.swipe(left: left, mode: ui.mode, hasTrack: np.hasTrack,
                               leftAction: s.swipeLeftAction, rightAction: s.swipeRightAction, list: availableModes) {
        case .nextTrack:
            ui.flash("forward.end.fill")
            np.send(.next)
        case .previousTrack:
            ui.flash("backward.end.fill")
            np.send(.previous)
        case .mode(let next): switchMode(to: next)
        case .nothing: break
        }
    }

    private func switchMode(to next: DisplayMode) {
        // Người dùng vuốt tới chế độ nào thì giữ chế độ đó (kể cả khi trùng chế độ tự động),
        // không tự nhảy khi Claude trả lời hay đổi bài. Đóng thanh (› hoặc ⌃⌥T) để về tự động.
        manualMode = next
        ui.mode = next
        ui.showToast(next)
        updatePresentation()
    }

    private func toggleFromTray() {
        if presenter.isPresented { hideBar() } else { openBar() }
    }

    /// Mở thanh custom; có `mode` thì hiện đúng chế độ đó.
    private func openBar(_ mode: DisplayMode? = nil) {
        userHidden = false
        userOpened = true
        if let mode {
            manualMode = mode
            ui.mode = mode
        }
        presenter.present()
        updatePresentation()
    }

    /// Trả lại Touch Bar mặc định cho tới khi đổi bài hoặc người dùng mở lại.
    private func hideBar() {
        userHidden = true
        userOpened = false
        manualMode = nil
        presenter.dismiss()
        updatePresentation()
    }

    // MARK: Phím tắt ⌃⌥T: mở / đóng thanh custom

    private var hotKey: EventHotKeyRef?

    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            guard let me else { return noErr }
            let app = Unmanaged<AppDelegate>.fromOpaque(me).takeUnretainedValue()
            DispatchQueue.main.async { MainActor.assumeIsolated { app.toggleFromTray() } }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey),
                            EventHotKeyID(signature: 0x5442_5354, id: 1), GetApplicationEventTarget(), 0, &hotKey)
    }

    // MARK: Menu trên thanh menu

    private let showItem = NSMenuItem(title: "", action: #selector(toggleShow), keyEquivalent: "")
    private let infoItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "opticaldisc", accessibilityDescription: "Barlume")
        let menu = NSMenu()
        infoItem.isEnabled = false
        menu.addItem(infoItem)
        menu.addItem(.separator())
        showItem.target = self
        showItem.keyEquivalent = "t"
        showItem.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(showItem)
        modesItem.submenu = NSMenu()
        menu.addItem(modesItem)
        // Chỉnh nhanh: độ sáng, nền, chữ
        let bright = NSMenuItem()
        bright.view = brightnessView()
        menu.addItem(bright)
        bgItem.target = self
        menu.addItem(bgItem)
        textItem.target = self
        menu.addItem(textItem)
        focusItem.submenu = NSMenu()
        menu.addItem(focusItem)
        sourceItem.submenu = NSMenu()
        menu.addItem(sourceItem)
        let settings = NSMenuItem(title: "Cài đặt…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let preview = NSMenuItem(title: "Mở cửa sổ xem trước", action: #selector(showPreview), keyEquivalent: "p")
        preview.target = self
        menu.addItem(preview)
        let help = NSMenuItem(title: "Bắt đầu & cấp quyền…", action: #selector(showWelcome), keyEquivalent: "")
        help.target = self
        menu.addItem(help)
        let guide = NSMenuItem(title: "Hướng dẫn cài đặt từng bước…", action: #selector(showGuide), keyEquivalent: "")
        guide.target = self
        menu.addItem(guide)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Thoát Barlume", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.delegate = self
        statusItem.menu = menu
        refreshMenu()
    }

    private func refreshMenu() {
        showItem.title = presenter.isPresented ? "Trả lại Touch Bar mặc định" : "Mở thanh Barlume"
        if np.hasTrack {
            let lyr = np.lyricsLoading ? "đang tìm lời" : (np.lyrics.isEmpty ? "không có lời đồng bộ" : "\(np.lyrics.count) câu")
            infoItem.title = "\(np.title) — \(np.source?.label ?? "") — \(lyr)"
        } else {
            infoItem.title = "Chưa phát nhạc"
        }
        refreshSourceMenu()
        refreshModesMenu()
        refreshFocusMenu()
        let s = Settings.shared
        bgItem.state = s.showBackground ? .on : .off
        textItem.state = s.showText ? .on : .off
        if let b = brightSlider, abs(b.doubleValue - s.barBrightness) > 0.001 { b.doubleValue = s.barBrightness }
    }

    private let modesItem = NSMenuItem(title: "Hiện trên Touch Bar", action: nil, keyEquivalent: "")
    private let bgItem = NSMenuItem(title: "Hiện nền", action: #selector(toggleBackground), keyEquivalent: "")
    private let textItem = NSMenuItem(title: "Hiện chữ", action: #selector(toggleText), keyEquivalent: "")
    private var brightSlider: NSSlider?

    @objc private func toggleBackground() { Settings.shared.showBackground.toggle() }
    @objc private func toggleText() { Settings.shared.showText.toggle() }
    @objc private func brightnessChanged(_ s: NSSlider) { Settings.shared.barBrightness = s.doubleValue }

    /// Dòng "Độ sáng" có thanh kéo ngay trong menu.
    private func brightnessView() -> NSView {
        let v = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 30))
        let label = NSTextField(labelWithString: "Độ sáng")
        label.frame = NSRect(x: 20, y: 6, width: 64, height: 18)
        label.font = .menuFont(ofSize: 0)
        let s = NSSlider(value: Settings.shared.barBrightness, minValue: 0.3, maxValue: 1, target: self, action: #selector(brightnessChanged(_:)))
        s.frame = NSRect(x: 86, y: 4, width: 160, height: 22)
        s.isContinuous = true
        brightSlider = s
        v.addSubview(label)
        v.addSubview(s)
        return v
    }
    private let focusItem = NSMenuItem(title: "Tập trung", action: nil, keyEquivalent: "")

    private func refreshFocusMenu() {
        guard let sub = focusItem.submenu else { return }
        sub.removeAllItems()
        let c = focus.clock
        let rows: [(String, Selector, Bool)] = c.running
            ? [(c.paused ? "Tiếp tục" : "Tạm dừng", #selector(focusToggle), true),
               ("Bỏ qua giai đoạn này", #selector(focusSkip), true),
               ("Dừng tập trung", #selector(focusStop), true)]
            : [("Bắt đầu tập trung \(Settings.shared.focusWork) phút", #selector(focusToggle), true)]
        for (t, sel, on) in rows {
            let i = NSMenuItem(title: t, action: sel, keyEquivalent: "")
            i.target = self
            i.isEnabled = on
            sub.addItem(i)
        }
        if c.running {
            let left = Int(c.remaining(at: Date()))
            focusItem.title = "Tập trung — \(c.phase.title.lowercased()) còn \(left / 60):" + String(format: "%02d", left % 60)
        } else {
            focusItem.title = "Tập trung"
        }
    }

    @objc private func focusToggle() { focus.togglePause(); updatePresentation() }
    @objc private func focusSkip() { focus.skip() }
    @objc private func focusStop() { focus.stop() }

    private func refreshModesMenu() {
        guard let sub = modesItem.submenu else { return }
        sub.autoenablesItems = false
        sub.removeAllItems()
        for m in Settings.shared.modeOrder where Settings.shared.isEnabled(m) {
            let item = NSMenuItem(title: m.title, action: #selector(pickMode(_:)), keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: m.icon, accessibilityDescription: nil)
            item.representedObject = m.rawValue
            item.state = presenter.isPresented && ui.mode == m ? .on : .off
            sub.addItem(item)
        }
    }

    @objc private func pickMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let m = DisplayMode(rawValue: raw) { openBar(m) }
    }

    // MARK: Chọn nguồn phát (khi nhiều nguồn cùng phát)

    private let sourceItem = NSMenuItem(title: "Nguồn phát", action: nil, keyEquivalent: "")
    private func refreshSourceMenu() {
        guard let sub = sourceItem.submenu else { return }
        sub.removeAllItems()
        let auto = NSMenuItem(title: "Tự chọn (nguồn bật gần nhất)", action: #selector(pickSource(_:)), keyEquivalent: "")
        auto.target = self
        auto.state = np.pinnedKey == nil ? .on : .off
        sub.addItem(auto)
        sub.addItem(.separator())
        if np.playingSources.isEmpty {
            let none = NSMenuItem(title: "Không có nguồn nào đang phát", action: nil, keyEquivalent: "")
            none.isEnabled = false
            sub.addItem(none)
        }
        for s in np.playingSources {
            let item = NSMenuItem(title: s.label, action: #selector(pickSource(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = s.key
            item.state = np.pinnedKey == s.key ? .on : .off
            sub.addItem(item)
        }
        sourceItem.title = np.playingSources.count > 1 ? "Nguồn phát (\(np.playingSources.count) đang phát)" : "Nguồn phát"
    }

    @objc private func pickSource(_ sender: NSMenuItem) {
        np.pin(sender.representedObject as? String)
        refreshSourceMenu()
    }

    @objc private func toggleShow() { toggleFromTray() }

    @objc private func showPreview() {
        if previewWindow == nil {
            let scale: CGFloat = 1.6
            let v = makeHostingView(scale: scale)
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: Bar.width * scale, height: Bar.height * scale),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "Barlume — xem trước"
            w.contentView = v
            w.isReleasedWhenClosed = false
            w.center()
            previewWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        previewWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Cửa sổ cài đặt

    fileprivate var settingsWindow: NSWindow?

    @objc func showSettings() {
        if settingsWindow == nil {
            let root = SettingsView(np: np, ui: ui, code: code, meter: meter, claude: claude, focus: focus)
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Barlume"
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.contentMinSize = NSSize(width: 860, height: 520)
            w.contentView = NSHostingView(rootView: root)
            w.isReleasedWhenClosed = false
            w.center()
            w.setFrameAutosaveName("SettingsWindow")
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                // Đóng cài đặt thì app lại chạy ẩn, không có biểu tượng trên Dock
                NSApp.setActivationPolicy(.accessory)
            }
            settingsWindow = w
        }
        // Khi cửa sổ mở, app hiện trên Dock và Cmd-Tab như app bình thường
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
        updatePresentation()
    }

    fileprivate var welcomeWindow: NSWindow?
    fileprivate var guideWindow: NSWindow?

    /// Cửa sổ "Bắt đầu": tự hiện ở lần mở đầu tiên, mở lại từ menu đĩa.
    @objc func showWelcome() {
        if welcomeWindow == nil {
            let root = WelcomeView(startMeter: { [weak self] in self?.meter.start() },
                                   openSettings: { [weak self] in self?.showSettings() },
                                   openGuide: { [weak self] in self?.showGuide() },
                                   close: { [weak self] in self?.welcomeWindow?.close() })
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 640), styleMask: [.titled, .closable],
                             backing: .buffered, defer: false)
            w.title = "Bắt đầu với Barlume"
            w.contentView = NSHostingView(rootView: root)
            w.isReleasedWhenClosed = false
            w.center()
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.welcomeWindow = nil
                    if self?.settingsWindow?.isVisible != true { NSApp.setActivationPolicy(.accessory) }
                }
            }
            welcomeWindow = w
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        welcomeWindow?.makeKeyAndOrderFront(nil)
    }
}

extension AppDelegate {
    /// Cửa sổ hướng dẫn bằng hình (Back / Next).
    @objc func showGuide() {
        if guideWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 600), styleMask: [.titled, .closable, .resizable],
                             backing: .buffered, defer: false)
            w.title = "Hướng dẫn cài đặt Barlume"
            w.contentView = NSHostingView(rootView: GuideView())
            w.contentAspectRatio = NSSize(width: 960, height: 652)
            w.isReleasedWhenClosed = false
            w.center()
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.guideWindow = nil
                    if self?.settingsWindow?.isVisible != true && self?.welcomeWindow?.isVisible != true { NSApp.setActivationPolicy(.accessory) }
                }
            }
            guideWindow = w
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        guideWindow?.makeKeyAndOrderFront(nil)
    }
}

// Cập nhật menu trạng thái khi mở ra (thay vì dựng lại mỗi giây)
extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        menuOpen = true
        refreshMenu()
    }

    func menuDidClose(_ menu: NSMenu) {
        if menu === statusItem.menu { menuOpen = false }
    }
}
