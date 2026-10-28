import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let np = NowPlaying()
    private let ui = BarUI()
    private let meter = AudioMeter()
    private var presenter: TouchBarPresenter!
    private var statusItem: NSStatusItem!
    private var previewWindow: NSWindow?
    private var bag = Set<AnyCancellable>()

    /// Người dùng tự ẩn bằng nút trên Control Strip; tự hiện lại khi đổi bài.
    private var userHidden = false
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
        if CommandLine.arguments.contains("--demo") { np.startDemo() } else { np.start() }
        meter.start()

        // Mỗi giây quyết định có chiếm Touch Bar hay không
        Timer.publish(every: 1, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.updatePresentation() }
            .store(in: &bag)

        if CommandLine.arguments.contains("--preview") { showPreview() }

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
                default: break
                }
            }
        }
    }

    func applicationWillTerminate(_ note: Notification) {
        presenter.dismiss()
        meter.stop()
    }

    private func makeHostingView(scale: CGFloat) -> TouchHostingView {
        let root = LyricsBarView(np: np, ui: ui, meter: meter)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: Bar.width * scale, height: Bar.height * scale, alignment: .topLeading)
        let v = TouchHostingView(rootView: AnyView(root))
        v.scale = scale
        v.onHide = { [weak self] in
            self?.userHidden = true
            self?.presenter.dismiss()
        }
        v.onTap = { [weak self] in self?.tapDisc() }
        v.onDoubleTap = { [weak self] in
            self?.ui.flash("forward.end.fill")
            self?.np.send(.next)
        }
        v.onSwipeRight = { [weak self] in
            self?.ui.flash("backward.end.fill")
            self?.np.send(.previous)
        }
        v.onSwipeLeft = { [weak self] in
            self?.ui.flash("forward.end.fill")
            self?.np.send(.next)
        }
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

    // MARK: Khi nào hiện trên Touch Bar

    private func updatePresentation() {
        writeDebugState()
        if np.title != lastTitle { lastTitle = np.title; userHidden = false }
        // Hiện khi đang phát, hoặc vừa dừng chưa quá 30 giây
        let recent = Date().timeIntervalSince(np.lastPlayingDate) < 30
        let want = np.hasTrack && (np.isPlaying || recent) && !userHidden
        if want && !presenter.isPresented { presenter.present() }
        if !want && presenter.isPresented { presenter.dismiss() }
        let active = presenter.isPresented || previewWindow?.isVisible == true
        if ui.active != active { ui.active = active }
        refreshMenu()
    }

    private func writeDebugState() {
        var s = np.debugState()
        s["presented"] = presenter.isPresented
        s["time"] = Date().timeIntervalSince1970
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("TouchBarStudio")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let d = try? JSONSerialization.data(withJSONObject: s, options: [.sortedKeys]) {
            try? d.write(to: dir.appendingPathComponent("state.json"))
        }
    }

    private func toggleFromTray() {
        if presenter.isPresented { userHidden = true; presenter.dismiss() }
        else { userHidden = false; presenter.present() }
    }

    // MARK: Menu trên thanh menu

    private let showItem = NSMenuItem(title: "", action: #selector(toggleShow), keyEquivalent: "")
    private let infoItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "opticaldisc", accessibilityDescription: "TouchBar Studio")
        let menu = NSMenu()
        infoItem.isEnabled = false
        menu.addItem(infoItem)
        menu.addItem(.separator())
        showItem.target = self
        menu.addItem(showItem)
        sourceItem.submenu = NSMenu()
        menu.addItem(sourceItem)
        let preview = NSMenuItem(title: "Mở cửa sổ xem trước", action: #selector(showPreview), keyEquivalent: "p")
        preview.target = self
        menu.addItem(preview)
        let help = NSMenuItem(title: "Hướng dẫn cấp quyền…", action: #selector(showHelp), keyEquivalent: "")
        help.target = self
        menu.addItem(help)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Thoát TouchBar Studio", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        refreshMenu()
    }

    private func refreshMenu() {
        showItem.title = presenter.isPresented ? "Trả lại Touch Bar mặc định" : "Hiện lời bài hát trên Touch Bar"
        if np.hasTrack {
            let lyr = np.lyricsLoading ? "đang tìm lời" : (np.lyrics.isEmpty ? "không có lời đồng bộ" : "\(np.lyrics.count) câu")
            infoItem.title = "\(np.title) — \(np.source?.label ?? "") — \(lyr)"
        } else {
            infoItem.title = "Chưa phát nhạc"
        }
        refreshSourceMenu()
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
            w.title = "TouchBar Studio — xem trước"
            w.contentView = v
            w.isReleasedWhenClosed = false
            w.center()
            previewWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        previewWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func showHelp() {
        let a = NSAlert()
        a.messageText = "Cấp quyền cho TouchBar Studio"
        a.informativeText = """
        1. Chrome: menu View → Developer → bật "Allow JavaScript from Apple Events".
           Safari: Settings → Advanced → bật "Show features for web developers", rồi menu Develop → "Allow JavaScript from Apple Events".
        2. Lần đầu app hỏi quyền điều khiển Chrome/Safari/Music/Spotify: bấm OK.
        3. Thanh đo âm cần quyền ghi âm thanh hệ thống: System Settings → Privacy & Security → Screen & System Audio Recording.

        Thao tác trên vùng nhạc (đĩa, lời): chạm để dừng/phát, chạm 2 lần hoặc vuốt sang trái để sang bài, vuốt sang phải để về bài trước. Kéo ngang trên đồng hồ để chỉnh lệch lời.
        """
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
}
