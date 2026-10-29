import AppKit

/// Chiếm toàn bộ Touch Bar bằng API riêng của Apple (DFRFoundation),
/// cùng cách BetterTouchTool, Pock và MTMR đang làm.
final class TouchBarPresenter: NSObject, NSTouchBarDelegate {
    static let trayID = NSTouchBarItem.Identifier("com.nguyenvanhieu.TouchBarStudio.tray")
    static let mainID = NSTouchBarItem.Identifier("com.nguyenvanhieu.TouchBarStudio.main")

    private let touchBar = NSTouchBar()
    private let contentView: NSView
    private var trayItem: NSCustomTouchBarItem?
    private(set) var isPresented = false

    /// Bấm vào nút trên Control Strip thì gọi lại hàm này.
    var onTrayTap: (() -> Void)?

    init(contentView: NSView) {
        self.contentView = contentView
        super.init()
        touchBar.delegate = self
        touchBar.defaultItemIdentifiers = [Self.mainID]
        _ = DFR.load()
    }

    func installTrayButton() {
        let item = NSCustomTouchBarItem(identifier: Self.trayID)
        let button = NSButton(image: NSImage(systemSymbolName: "opticaldisc", accessibilityDescription: "TouchBar Studio")!,
                              target: self, action: #selector(trayTapped))
        item.view = button
        trayItem = item
        let sel = NSSelectorFromString("addSystemTrayItem:")
        if NSTouchBarItem.responds(to: sel) {
            NSTouchBarItem.perform(sel, with: item)
        }
        DFR.setControlStripPresence?(Self.trayID.rawValue as CFString, true)
    }

    @objc private func trayTapped() { onTrayTap?() }

    func present() {
        // placement 1 = phủ kín cả phần Control Strip bên phải
        let sel3 = NSSelectorFromString("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
        if let m = class_getClassMethod(NSTouchBar.self, sel3) {
            typealias Fn = @convention(c) (AnyClass, Selector, NSTouchBar, Int64, NSString) -> Void
            let fn = unsafeBitCast(method_getImplementation(m), to: Fn.self)
            fn(NSTouchBar.self, sel3, touchBar, 1, Self.trayID.rawValue as NSString)
        } else {
            let sel = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
            NSTouchBar.perform(sel, with: touchBar, with: Self.trayID.rawValue)
        }
        isPresented = true
    }

    func dismiss() {
        let sel = NSSelectorFromString("minimizeSystemModalTouchBar:")
        if NSTouchBar.responds(to: sel) {
            NSTouchBar.perform(sel, with: touchBar)
        }
        isPresented = false
        // Trả Touch Bar xong thì báo lại để nút đĩa còn trên Control Strip
        DFR.setControlStripPresence?(Self.trayID.rawValue as CFString, true)
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard identifier == Self.mainID else { return nil }
        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = contentView
        return item
    }
}

/// Các hàm C trong DFRFoundation, nạp lúc chạy để khỏi phải link framework riêng.
enum DFR {
    typealias PresenceFn = @convention(c) (CFString, Bool) -> Void
    typealias CloseBoxFn = @convention(c) (Bool) -> Void

    static var setControlStripPresence: PresenceFn?
    static var showsCloseBox: CloseBoxFn?

    static func load() -> Bool {
        guard setControlStripPresence == nil,
              let h = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW)
        else { return setControlStripPresence != nil }
        if let p = dlsym(h, "DFRElementSetControlStripPresenceForIdentifier") {
            setControlStripPresence = unsafeBitCast(p, to: PresenceFn.self)
        }
        if let p = dlsym(h, "DFRSystemModalShowsCloseBoxWhenFrontMost") {
            showsCloseBox = unsafeBitCast(p, to: CloseBoxFn.self)
        }
        showsCloseBox?(false)
        return setControlStripPresence != nil
    }
}
