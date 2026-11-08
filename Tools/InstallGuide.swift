// Hướng dẫn cài đặt bằng hình: vẽ lại các màn hình macOS (tiếng Anh) cho từng bước, có khoanh chỗ cần bấm.
// Một nguồn vẽ cho cả hai nơi dùng:
//   - Resources/Guide/step-NN.png: cửa sổ "Hướng dẫn từng bước" trong app (nút Back / Next)
//   - Install Guide.pdf trong .dmg: mỗi trang một bước (vector, sắc nét)
//
//   install-guide <thư mục PNG> <file PDF> <ảnh Touch Bar mẫu> [ảnh icon app]
import AppKit
import Foundation

let W: CGFloat = 960, H: CGFloat = 600
let accent = NSColor(srgbRed: 0.04, green: 0.47, blue: 1, alpha: 1)
let ink = NSColor(srgbRed: 0.11, green: 0.11, blue: 0.13, alpha: 1)
let soft = NSColor(srgbRed: 0.40, green: 0.42, blue: 0.47, alpha: 1)
let line = NSColor.black.withAlphaComponent(0.10)
let stage = NSRect(x: 56, y: 156, width: 848, height: 404)

nonisolated(unsafe) var touchBarImage: NSImage?
nonisolated(unsafe) var appIconImage: NSImage?

// MARK: - Nét vẽ cơ bản (toạ độ lật: gốc trên trái)

@discardableResult
func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular, _ color: NSColor = ink,
          in r: NSRect, align: NSTextAlignment = .left) -> CGFloat {
    let p = NSMutableParagraphStyle()
    p.alignment = align
    p.lineSpacing = 2
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: p]
    (s as NSString).draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
    return ceil((s as NSString).boundingRect(with: r.size, options: [.usesLineFragmentOrigin], attributes: attrs).height)
}

func rrect(_ r: NSRect, _ radius: CGFloat, fill: NSColor? = nil, stroke: NSColor? = nil, width: CGFloat = 1) {
    let p = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
    if let fill { fill.setFill(); p.fill() }
    if let stroke { stroke.setStroke(); p.lineWidth = width; p.stroke() }
}

func withShadow(_ blur: CGFloat = 18, _ y: CGFloat = 8, _ alpha: CGFloat = 0.22, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow()
    s.shadowBlurRadius = blur
    s.shadowOffset = NSSize(width: 0, height: -y)   // ngữ cảnh lật: bóng đổ xuống dưới
    s.shadowColor = NSColor.black.withAlphaComponent(alpha)
    s.set()
    body()
    NSGraphicsContext.restoreGraphicsState()
}

func symbol(_ name: String, _ size: CGFloat, _ color: NSColor, in r: NSRect, weight: NSFont.Weight = .regular, palette: [NSColor]? = nil) {
    guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil),
          let img = base.withSymbolConfiguration(.init(pointSize: size, weight: weight).applying(.init(paletteColors: palette ?? [color]))) else { return }
    let s = img.size
    let dst = NSRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2, width: s.width, height: s.height)
    img.draw(in: dst, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

/// Icon app: ảnh logo nếu có, không thì hình tạm (nền chàm, đĩa trắng).
func appIcon(_ r: NSRect) {
    if let img = appIconImage {
        img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        return
    }
    let body = r.insetBy(dx: r.width * 0.09, dy: r.height * 0.09)
    withShadow(r.width * 0.06, r.width * 0.03, 0.25) {
        let p = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
        NSGradient(colors: [NSColor(srgbRed: 0.33, green: 0.30, blue: 0.95, alpha: 1), NSColor(srgbRed: 0.09, green: 0.08, blue: 0.25, alpha: 1)])!
            .draw(in: p, angle: -90)
    }
    symbol("opticaldisc", body.width * 0.42, .white, in: body, weight: .medium)
}

func folderIcon(_ r: NSRect) {
    NSWorkspace.shared.icon(forFile: "/Applications")
        .draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

func trafficLights(_ x: CGFloat, _ y: CGFloat) {
    for (i, c) in [NSColor(srgbRed: 1, green: 0.37, blue: 0.34, alpha: 1), NSColor(srgbRed: 1, green: 0.74, blue: 0.18, alpha: 1),
                   NSColor(srgbRed: 0.16, green: 0.79, blue: 0.25, alpha: 1)].enumerated() {
        c.setFill()
        NSBezierPath(ovalIn: NSRect(x: x + CGFloat(i) * 20, y: y, width: 12, height: 12)).fill()
    }
}

/// Khung cửa sổ macOS; trả về vùng nội dung.
@discardableResult
func window(_ r: NSRect, title: String = "", toolbar: CGFloat = 38) -> NSRect {
    withShadow(30, 14, 0.28) { rrect(r, 12, fill: .white) }
    rrect(r, 12, stroke: NSColor.black.withAlphaComponent(0.18), width: 0.8)
    let bar = NSRect(x: r.minX, y: r.minY, width: r.width, height: toolbar)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12).addClip()
    NSColor(white: 0.965, alpha: 1).setFill()
    bar.fill()
    line.setFill()
    NSRect(x: r.minX, y: bar.maxY - 0.5, width: r.width, height: 0.5).fill()
    NSGraphicsContext.restoreGraphicsState()
    if toolbar > 0 { trafficLights(r.minX + 16, r.minY + (toolbar - 12) / 2) }
    if !title.isEmpty {
        text(title, 13, .semibold, ink, in: NSRect(x: r.minX + 80, y: r.minY + (toolbar - 17) / 2, width: r.width - 160, height: 18), align: .center)
    }
    return NSRect(x: r.minX, y: r.minY + toolbar, width: r.width, height: r.height - toolbar)
}

func button(_ r: NSRect, _ label: String, primary: Bool = false) {
    withShadow(1.5, 0.5, 0.18) { rrect(r, 6, fill: primary ? accent : .white) }
    if !primary { rrect(r, 6, stroke: NSColor.black.withAlphaComponent(0.14), width: 0.6) }
    text(label, 13, .regular, primary ? .white : ink, in: NSRect(x: r.minX, y: r.midY - 8.5, width: r.width, height: 18), align: .center)
}

func toggle(_ origin: NSPoint, on: Bool) {
    let r = NSRect(x: origin.x, y: origin.y, width: 38, height: 22)
    rrect(r, 11, fill: on ? accent : NSColor(white: 0.85, alpha: 1))
    withShadow(1.5, 0.5, 0.25) {
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: on ? r.maxX - 21 : r.minX + 1, y: r.minY + 1, width: 20, height: 20)).fill()
    }
}

/// Con trỏ chuột, đầu nhọn tại `p`.
func cursor(at p: NSPoint) {
    let path = NSBezierPath()
    let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, 17), (4.2, 13), (7.2, 19.5), (9.8, 18.4), (6.9, 12.2), (12.3, 12.2)]
    for (i, (x, y)) in pts.enumerated() {
        let q = NSPoint(x: p.x + x * 1.25, y: p.y + y * 1.25)
        if i == 0 { path.move(to: q) } else { path.line(to: q) }
    }
    path.close()
    withShadow(3, 1.5, 0.35) { NSColor.black.setFill(); path.fill() }
    NSColor.white.setStroke()
    path.lineWidth = 1.4
    path.stroke()
}

/// Khoanh chỗ cần bấm: vòng xanh có quầng sáng + con trỏ.
func highlight(_ r: NSRect, radius: CGFloat = 10, pointer: Bool = true) {
    let ring = r.insetBy(dx: -6, dy: -6)
    rrect(ring.insetBy(dx: -5, dy: -5), radius + 10, fill: accent.withAlphaComponent(0.10))
    rrect(ring, radius + 5, stroke: accent, width: 3)
    if pointer { cursor(at: NSPoint(x: r.midX + r.width * 0.18, y: r.midY + 2)) }
}

/// Nền "màn hình" phía sau các cửa sổ mẫu.
func desk(_ dim: Bool = false) {
    let p = NSBezierPath(roundedRect: stage, xRadius: 18, yRadius: 18)
    NSGradient(colors: [NSColor(srgbRed: 0.80, green: 0.86, blue: 0.98, alpha: 1), NSColor(srgbRed: 0.90, green: 0.84, blue: 0.96, alpha: 1)])!
        .draw(in: p, angle: -30)
    if dim { NSColor.black.withAlphaComponent(0.18).setFill(); p.fill() }
}

func clipStage(_ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: stage, xRadius: 18, yRadius: 18).addClip()
    body()
    NSGraphicsContext.restoreGraphicsState()
}

/// Hộp thoại kiểu macOS ở giữa sân khấu; trả về khung hai nút (trái, phải).
func alert(title: String, message: String, left: String, right: String, rightPrimary: Bool = false) -> (NSRect, NSRect) {
    let r = NSRect(x: stage.midX - 165, y: stage.minY + 40, width: 330, height: 318)
    withShadow(34, 16, 0.32) { rrect(r, 14, fill: NSColor(white: 0.97, alpha: 1)) }
    appIcon(NSRect(x: r.midX - 34, y: r.minY + 22, width: 68, height: 68))
    var y = r.minY + 104
    y += text(title, 13, .bold, ink, in: NSRect(x: r.minX + 22, y: y, width: r.width - 44, height: 90), align: .center) + 10
    text(message, 11, .regular, soft, in: NSRect(x: r.minX + 22, y: y, width: r.width - 44, height: 70), align: .center)
    let b = (r.width - 44 - 10) / 2
    let lb = NSRect(x: r.minX + 22, y: r.maxY - 46, width: b, height: 28)
    let rb = NSRect(x: lb.maxX + 10, y: lb.minY, width: b, height: 28)
    button(lb, left)
    button(rb, right, primary: rightPrimary)
    return (lb, rb)
}

/// Cửa sổ Cài đặt hệ thống: cột trái chọn Privacy & Security; trả về vùng nội dung bên phải.
func systemSettings(_ page: String) -> NSRect {
    let r = NSRect(x: stage.minX + 70, y: stage.minY + 22, width: 708, height: 362)
    window(r, toolbar: 0)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12).addClip()
    NSColor(white: 0.955, alpha: 1).setFill()
    NSRect(x: r.minX, y: r.minY, width: 210, height: r.height).fill()
    NSGraphicsContext.restoreGraphicsState()
    trafficLights(r.minX + 16, r.minY + 16)
    rrect(NSRect(x: r.minX + 12, y: r.minY + 42, width: 186, height: 24), 6, fill: NSColor.black.withAlphaComponent(0.06))
    symbol("magnifyingglass", 11, soft, in: NSRect(x: r.minX + 16, y: r.minY + 42, width: 22, height: 24))
    text("Search", 12, .regular, soft, in: NSRect(x: r.minX + 38, y: r.minY + 46, width: 100, height: 16))
    let items: [(String, String, NSColor)] = [
        ("General", "gearshape.fill", .systemGray), ("Appearance", "circle.lefthalf.filled", .black),
        ("Accessibility", "accessibility", .systemBlue), ("Control Center", "switch.2", .systemGray),
        ("Desktop & Dock", "menubar.dock.rectangle", .black), ("Displays", "sun.max.fill", .systemBlue),
        ("Privacy & Security", "hand.raised.fill", .systemBlue), ("Keyboard", "keyboard.fill", .systemGray),
    ]
    var y = r.minY + 78
    for (name, icon, color) in items {
        let row = NSRect(x: r.minX + 10, y: y, width: 190, height: 28)
        let selected = name == "Privacy & Security"
        if selected { rrect(row, 6, fill: accent) }
        rrect(NSRect(x: row.minX + 6, y: row.minY + 5, width: 18, height: 18), 5, fill: color)
        symbol(icon, 10, .white, in: NSRect(x: row.minX + 6, y: row.minY + 5, width: 18, height: 18), weight: .semibold)
        text(name, 12.5, .regular, selected ? .white : ink, in: NSRect(x: row.minX + 32, y: row.minY + 6, width: 150, height: 16))
        y += 32
    }
    let content = NSRect(x: r.minX + 210, y: r.minY, width: r.width - 210, height: r.height)
    symbol("chevron.left", 13, soft, in: NSRect(x: content.minX + 14, y: content.minY + 12, width: 20, height: 24), weight: .semibold)
    text(page, 15, .bold, ink, in: NSRect(x: content.minX + 40, y: content.minY + 14, width: 400, height: 20))
    return NSRect(x: content.minX + 20, y: content.minY + 50, width: content.width - 40, height: content.height - 66)
}

/// Một dòng app có công tắc trong danh sách quyền.
func permissionRow(_ r: NSRect, name: String, on: Bool, ours: Bool) -> NSRect {
    if ours { appIcon(NSRect(x: r.minX + 10, y: r.minY + 6, width: 30, height: 30)) }
    else { rrect(NSRect(x: r.minX + 14, y: r.minY + 9, width: 22, height: 22), 6, fill: NSColor(white: 0.86, alpha: 1)) }
    text(name, 13, .regular, ours ? ink : soft, in: NSRect(x: r.minX + 50, y: r.minY + 12, width: 300, height: 18))
    let t = NSPoint(x: r.maxX - 52, y: r.minY + 10)
    toggle(t, on: on)
    return NSRect(x: t.x, y: t.y, width: 38, height: 22)
}

// MARK: - Các bước

struct Step {
    let title: String
    let caption: String
    let draw: () -> Void
}

let steps: [Step] = [
    Step(title: "Drag Barlume to Applications",
         caption: "In the disk image window, drag the app icon onto the Applications folder.") {
        desk()
        let c = window(NSRect(x: stage.midX - 290, y: stage.minY + 34, width: 580, height: 336), title: "Barlume")
        let app = NSRect(x: c.minX + 90, y: c.minY + 70, width: 110, height: 110)
        let apps = NSRect(x: c.maxX - 200, y: c.minY + 70, width: 110, height: 110)
        appIcon(app)
        folderIcon(apps)
        text("Barlume", 13, .regular, ink, in: NSRect(x: app.minX - 20, y: app.maxY + 8, width: 150, height: 18), align: .center)
        text("Applications", 13, .regular, ink, in: NSRect(x: apps.minX - 20, y: apps.maxY + 8, width: 150, height: 18), align: .center)
        let arrow = NSBezierPath()
        let y0 = app.midY
        arrow.move(to: NSPoint(x: app.maxX + 22, y: y0))
        arrow.curve(to: NSPoint(x: apps.minX - 26, y: y0), controlPoint1: NSPoint(x: app.maxX + 60, y: y0 - 34), controlPoint2: NSPoint(x: apps.minX - 64, y: y0 - 34))
        arrow.lineWidth = 4
        arrow.lineCapStyle = .round
        arrow.setLineDash([0.1, 10], count: 2, phase: 0)
        accent.setStroke()
        arrow.stroke()
        // Icon đang được kéo, mờ, ngay trên thư mục
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(0.55)
        appIcon(NSRect(x: apps.minX + 22, y: apps.minY + 6, width: 70, height: 70))
        NSGraphicsContext.restoreGraphicsState()
        highlight(apps, radius: 16, pointer: false)
        cursor(at: NSPoint(x: apps.minX + 62, y: apps.minY + 46))
    },
    Step(title: "Eject the disk image",
         caption: "Click ⏏ next to “Barlume” in the Finder sidebar. Don’t run the app from the disk image — macOS won’t remember its permissions.") {
        desk()
        let r = NSRect(x: stage.midX - 300, y: stage.minY + 34, width: 600, height: 336)
        let c = window(r, title: "Barlume")
        NSColor(white: 0.955, alpha: 1).setFill()
        NSRect(x: c.minX, y: c.minY, width: 190, height: c.height - 12).fill()
        text("Favorites", 11, .semibold, soft, in: NSRect(x: c.minX + 14, y: c.minY + 12, width: 150, height: 14))
        var y = c.minY + 32
        for (name, icon) in [("Applications", "square.grid.2x2"), ("Desktop", "menubar.dock.rectangle"), ("Documents", "doc"), ("Downloads", "arrow.down.circle")] {
            symbol(icon, 12, accent, in: NSRect(x: c.minX + 14, y: y, width: 18, height: 22))
            text(name, 13, .regular, ink, in: NSRect(x: c.minX + 38, y: y + 3, width: 140, height: 18))
            y += 26
        }
        text("Locations", 11, .semibold, soft, in: NSRect(x: c.minX + 14, y: y + 12, width: 150, height: 14))
        y += 32
        rrect(NSRect(x: c.minX + 8, y: y - 2, width: 174, height: 26), 6, fill: NSColor.black.withAlphaComponent(0.07))
        symbol("externaldrive", 12, accent, in: NSRect(x: c.minX + 14, y: y, width: 18, height: 22))
        text("Barlume", 13, .regular, ink, in: NSRect(x: c.minX + 38, y: y + 3, width: 110, height: 18))
        let eject = NSRect(x: c.minX + 156, y: y + 1, width: 20, height: 20)
        symbol("eject", 12, ink, in: eject, weight: .semibold)
        appIcon(NSRect(x: c.minX + 250, y: c.minY + 70, width: 96, height: 96))
        folderIcon(NSRect(x: c.minX + 440, y: c.minY + 70, width: 96, height: 96))
        text("Barlume", 12, .regular, ink, in: NSRect(x: c.minX + 228, y: c.minY + 172, width: 140, height: 16), align: .center)
        text("Applications", 12, .regular, ink, in: NSRect(x: c.minX + 418, y: c.minY + 172, width: 140, height: 16), align: .center)
        highlight(eject, radius: 6)
    },
    Step(title: "Open it from Applications",
         caption: "Double-click Barlume in the Applications folder (or click it in Launchpad).") {
        desk()
        let c = window(NSRect(x: stage.midX - 310, y: stage.minY + 30, width: 620, height: 344), title: "Applications")
        let others: [(String, String, NSColor)] = [("Calendar", "calendar", .systemRed), ("Music", "music.note", .systemPink),
                                                   ("Notes", "note.text", .systemYellow), ("Safari", "safari", .systemBlue),
                                                   ("System Settings", "gearshape.fill", .systemGray), ("Photos", "photo", .systemOrange),
                                                   ("Mail", "envelope.fill", .systemBlue)]
        var i = 0
        var ours = NSRect.zero
        for row in 0..<2 {
            for col in 0..<4 {
                let cell = NSRect(x: c.minX + 30 + CGFloat(col) * 145, y: c.minY + 24 + CGFloat(row) * 140, width: 120, height: 120)
                let icon = NSRect(x: cell.midX - 36, y: cell.minY + 6, width: 72, height: 72)
                if row == 1 && col == 1 {
                    rrect(icon.insetBy(dx: -8, dy: -6), 12, fill: NSColor.black.withAlphaComponent(0.08))
                    appIcon(icon)
                    rrect(NSRect(x: cell.minX + 4, y: icon.maxY + 10, width: cell.width - 8, height: 20), 5, fill: accent)
                    text("Barlume", 12, .regular, .white, in: NSRect(x: cell.minX, y: icon.maxY + 12, width: cell.width, height: 16), align: .center)
                    ours = icon
                } else if i < others.count {
                    let (name, sym, color) = others[i]; i += 1
                    rrect(icon.insetBy(dx: 7, dy: 7), 13, fill: color.withAlphaComponent(0.85))
                    symbol(sym, 24, .white, in: icon, weight: .medium)
                    text(name, 12, .regular, ink, in: NSRect(x: cell.minX, y: icon.maxY + 12, width: cell.width, height: 16), align: .center)
                }
            }
        }
        highlight(ours, radius: 14)
    },
    Step(title: "Confirm the first launch",
         caption: "macOS asks once because the app came from the Internet. Apple has checked it for malicious software — click Open.") {
        desk(true)
        let (_, open) = alert(title: "“Barlume” is an app downloaded from the Internet. Are you sure you want to open it?",
                              message: "Apple checked it for malicious software and none was detected.", left: "Cancel", right: "Open", rightPrimary: true)
        highlight(open, radius: 6)
    },
    Step(title: "Follow the Get Started window",
         caption: "The app lives in the menu bar (disc icon). Get Started lists every permission — a green check means done.") {
        desk()
        // Thanh menu, biểu tượng đĩa bên phải
        let bar = NSRect(x: stage.minX, y: stage.minY, width: stage.width, height: 26)
        NSColor.white.withAlphaComponent(0.55).setFill()
        bar.fill()
        symbol("apple.logo", 13, ink, in: NSRect(x: bar.minX + 14, y: bar.minY, width: 20, height: 26))
        text("Finder   File   Edit   View   Go   Window   Help", 13, .regular, ink, in: NSRect(x: bar.minX + 44, y: bar.minY + 5, width: 400, height: 18))
        let disc = NSRect(x: bar.maxX - 170, y: bar.minY + 2, width: 22, height: 22)
        symbol("opticaldisc", 14, ink, in: disc)
        symbol("wifi", 13, ink, in: NSRect(x: bar.maxX - 136, y: bar.minY, width: 22, height: 26))
        text("Mon 9:41", 13, .regular, ink, in: NSRect(x: bar.maxX - 104, y: bar.minY + 5, width: 90, height: 18))
        rrect(disc.insetBy(dx: -4, dy: -2), 6, stroke: accent, width: 2)

        let c = window(NSRect(x: stage.minX + 150, y: stage.minY + 46, width: 548, height: 340), title: "Get Started with Barlume")
        func card(_ y: CGFloat, _ h: CGFloat, _ title: String) -> NSRect {
            text(title, 12, .semibold, soft, in: NSRect(x: c.minX + 22, y: y, width: 300, height: 16))
            let r = NSRect(x: c.minX + 18, y: y + 20, width: c.width - 36, height: h)
            rrect(r, 10, fill: NSColor(white: 0.965, alpha: 1))
            return r
        }
        func row(_ r: NSRect, _ y: CGFloat, done: Bool, _ name: String, _ state: String, _ action: String?) -> NSRect? {
            symbol(done ? "checkmark.circle.fill" : "circle", 14, done ? .systemGreen : soft, in: NSRect(x: r.minX + 10, y: y, width: 20, height: 28),
                   palette: done ? [.white, .systemGreen] : nil)
            text(name, 13, .medium, ink, in: NSRect(x: r.minX + 38, y: y + 6, width: 90, height: 18))
            text(state, 12.5, .regular, soft, in: NSRect(x: r.minX + 130, y: y + 6, width: 220, height: 18))
            guard let action else { return nil }
            let b = NSRect(x: r.maxX - 140, y: y + 2, width: 128, height: 24)
            button(b, action)
            return b
        }
        let music = card(c.minY + 14, 72, "Read what’s playing")
        _ = row(music, music.minY + 6, done: true, "Spotify", "Ready", nil)
        let allow = row(music, music.minY + 38, done: false, "Chrome", "Not allowed yet", "Allow")!
        let meter = card(music.maxY + 14, 40, "Level meter")
        _ = row(meter, meter.minY + 6, done: false, "Audio", "Not enabled", "Enable level meter")
        let code = card(meter.maxY + 14, 40, "Code mode (optional)")
        _ = row(code, code.minY + 6, done: false, "Access", "Accessibility not granted", "Grant access")
        highlight(allow, radius: 6)
    },
    Step(title: "Allow Automation for your browser and music apps",
         caption: "Click Allow so Barlume can read which song is playing. macOS asks once for each app.") {
        desk(true)
        let (_, ok) = alert(title: "“Barlume” wants access to control “Google Chrome”. Allowing control will provide access to documents and data in “Google Chrome”, and to perform actions within that app.",
                            message: "Barlume reads the song that’s playing to show its lyrics on the Touch Bar.", left: "Don’t Allow", right: "Allow")
        highlight(ok, radius: 6)
    },
    Step(title: "Let the browser share the music page",
         caption: "Chrome, Arc, Brave, Edge: View › Developer › Allow JavaScript from Apple Events. Safari: Develop › Allow JavaScript from Apple Events.") {
        desk()
        let bar = NSRect(x: stage.minX, y: stage.minY, width: stage.width, height: 26)
        NSColor.white.withAlphaComponent(0.7).setFill()
        bar.fill()
        symbol("apple.logo", 13, ink, in: NSRect(x: bar.minX + 14, y: bar.minY, width: 20, height: 26))
        var x = bar.minX + 44
        var viewX: CGFloat = 0
        for (i, m) in ["Chrome", "File", "Edit", "View", "History", "Bookmarks", "Window", "Help"].enumerated() {
            let w = (m as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: i == 0 ? .bold : .regular)]).width
            if m == "View" { rrect(NSRect(x: x - 6, y: bar.minY + 2, width: w + 12, height: 22), 5, fill: accent); viewX = x - 6 }
            text(m, 13, i == 0 ? .bold : .regular, m == "View" ? .white : ink, in: NSRect(x: x, y: bar.minY + 5, width: w + 2, height: 18))
            x += w + 20
        }
        func menu(_ r: NSRect, _ items: [String], selected: String?, checked: String? = nil) -> NSRect {
            withShadow(20, 8, 0.25) { rrect(r, 8, fill: NSColor(white: 0.975, alpha: 1)) }
            var y = r.minY + 6
            var hit = NSRect.zero
            for it in items {
                if it == "-" { line.setFill(); NSRect(x: r.minX + 10, y: y + 4, width: r.width - 20, height: 1).fill(); y += 10; continue }
                let row = NSRect(x: r.minX + 5, y: y, width: r.width - 10, height: 24)
                if it == selected { rrect(row, 5, fill: accent); hit = row }
                if it == checked { symbol("checkmark", 11, it == selected ? .white : ink, in: NSRect(x: row.minX + 4, y: row.minY, width: 16, height: 24), weight: .bold) }
                text(it.replacingOccurrences(of: " ›", with: ""), 13, .regular, it == selected ? .white : ink, in: NSRect(x: row.minX + 22, y: row.minY + 4, width: row.width - 40, height: 18))
                if it.hasSuffix("›") { symbol("chevron.right", 10, it == selected ? .white : soft, in: NSRect(x: row.maxX - 20, y: row.minY, width: 14, height: 24), weight: .semibold) }
                y += 24
            }
            return hit
        }
        let view = NSRect(x: viewX, y: bar.maxY + 2, width: 250, height: 200)
        let dev = menu(view, ["Always Show Bookmarks Bar", "Always Show Toolbar in Full Screen", "-", "Stop", "Reload This Page", "-", "Enter Full Screen", "Actual Size", "-", "Developer ›"], selected: "Developer ›")
        let sub = NSRect(x: view.maxX - 4, y: dev.minY - 6, width: 290, height: 116)
        let allow = menu(sub, ["View Source", "Developer Tools", "JavaScript Console", "-", "Allow JavaScript from Apple Events"],
                         selected: "Allow JavaScript from Apple Events", checked: "Allow JavaScript from Apple Events")
        highlight(allow, radius: 6)
    },
    Step(title: "Turn on System Audio Recording",
         caption: "For the live level meter: click Enable level meter, then Allow — or switch it on here. Only loudness is read; nothing is recorded.") {
        desk()
        let c = systemSettings("Screen & System Audio Recording")
        text("Screen & System Audio Recording", 12, .semibold, ink, in: NSRect(x: c.minX, y: c.minY, width: c.width, height: 16))
        text("Allow the applications below to record the content of your screen and audio.", 11, .regular, soft,
             in: NSRect(x: c.minX, y: c.minY + 18, width: c.width, height: 30))
        rrect(NSRect(x: c.minX, y: c.minY + 50, width: c.width, height: 46), 10, fill: NSColor(white: 0.965, alpha: 1))
        _ = permissionRow(NSRect(x: c.minX, y: c.minY + 52, width: c.width, height: 42), name: "Other app", on: false, ours: false)
        text("System Audio Recording Only", 12, .semibold, ink, in: NSRect(x: c.minX, y: c.minY + 112, width: c.width, height: 16))
        text("Allow the applications below to record your system audio.", 11, .regular, soft, in: NSRect(x: c.minX, y: c.minY + 130, width: c.width, height: 16))
        let box = NSRect(x: c.minX, y: c.minY + 154, width: c.width, height: 46)
        rrect(box, 10, fill: NSColor(white: 0.965, alpha: 1))
        let t = permissionRow(NSRect(x: box.minX, y: box.minY + 2, width: box.width, height: 42), name: "Barlume", on: true, ours: true)
        highlight(t, radius: 11)
    },
    Step(title: "Optional: Accessibility for Code mode",
         caption: "Shows the line you’re typing in VS Code, Cursor… Click Grant access, then switch Barlume on. Skip it if you don’t need Code mode.") {
        desk()
        let c = systemSettings("Accessibility")
        text("Allow the applications below to control your computer.", 11, .regular, soft, in: NSRect(x: c.minX, y: c.minY, width: c.width, height: 16))
        let box = NSRect(x: c.minX, y: c.minY + 26, width: c.width, height: 128)
        rrect(box, 10, fill: NSColor(white: 0.965, alpha: 1))
        _ = permissionRow(NSRect(x: box.minX, y: box.minY + 2, width: box.width, height: 42), name: "Other app", on: true, ours: false)
        line.setFill()
        NSRect(x: box.minX + 50, y: box.minY + 44, width: box.width - 60, height: 0.5).fill()
        let t = permissionRow(NSRect(x: box.minX, y: box.minY + 44, width: box.width, height: 42), name: "Barlume", on: true, ours: true)
        NSRect(x: box.minX + 10, y: box.minY + 90, width: box.width - 20, height: 0.5).fill()
        text("+    −", 15, .regular, soft, in: NSRect(x: box.minX + 14, y: box.minY + 98, width: 80, height: 20))
        text("Updated the app and it stopped working? Select Barlume, click −, then grant access again.", 11, .regular, soft,
             in: NSRect(x: c.minX, y: box.maxY + 14, width: c.width, height: 32))
        highlight(t, radius: 11)
    },
    Step(title: "You’re all set",
         caption: "Play music on YouTube, Spotify or Apple Music — the lyrics appear on the Touch Bar. Swipe to switch modes; ⌃⌥T shows or hides the bar.") {
        // Phần trên bàn phím MacBook có Touch Bar
        NSGradient(colors: [NSColor(srgbRed: 0.85, green: 0.86, blue: 0.89, alpha: 1), NSColor(srgbRed: 0.72, green: 0.74, blue: 0.78, alpha: 1)])!
            .draw(in: NSBezierPath(roundedRect: stage, xRadius: 18, yRadius: 18), angle: -90)
        let bar = NSRect(x: stage.minX + 40, y: stage.minY + 70, width: stage.width - 80, height: 28)
        rrect(bar.insetBy(dx: -8, dy: -8), 10, fill: NSColor(white: 0.08, alpha: 1))
        rrect(NSRect(x: bar.minX - 40 + 8, y: bar.minY - 8, width: 24, height: bar.height + 16), 6, fill: NSColor(white: 0.12, alpha: 1))
        if let img = touchBarImage {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: bar, xRadius: 6, yRadius: 6).addClip()
            img.draw(in: bar, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        }
        // Hai hàng phím đầu, mờ dần về phía dưới
        for row in 0..<3 {
            for k in 0..<14 {
                let key = NSRect(x: stage.minX + 40 + CGFloat(k) * 55.6, y: stage.minY + 130 + CGFloat(row) * 60, width: 50, height: 52)
                rrect(key, 7, fill: NSColor(white: 0.10, alpha: 1 - CGFloat(row) * 0.38))
            }
        }
        highlight(bar, radius: 6, pointer: false)
    },
    Step(title: "Blocked with no Open button?",
         caption: "Only happens with unnotarized test builds. Open System Settings › Privacy & Security, scroll to Security and click Open Anyway, then open the app again.") {
        desk()
        let c = systemSettings("Privacy & Security")
        text("Security", 12, .semibold, ink, in: NSRect(x: c.minX, y: c.minY, width: c.width, height: 16))
        let box = NSRect(x: c.minX, y: c.minY + 22, width: c.width, height: 104)
        rrect(box, 10, fill: NSColor(white: 0.965, alpha: 1))
        text("Allow applications from", 13, .regular, ink, in: NSRect(x: box.minX + 14, y: box.minY + 12, width: 200, height: 18))
        text("App Store & Known Developers  ⌃", 12.5, .regular, soft, in: NSRect(x: box.maxX - 230, y: box.minY + 12, width: 220, height: 18), align: .right)
        line.setFill()
        NSRect(x: box.minX + 14, y: box.minY + 42, width: box.width - 28, height: 0.5).fill()
        text("“Barlume” was blocked to protect your Mac.", 13, .regular, ink, in: NSRect(x: box.minX + 14, y: box.minY + 62, width: 320, height: 18))
        let b = NSRect(x: box.maxX - 124, y: box.minY + 58, width: 110, height: 26)
        button(b, "Open Anyway")
        text("Download Barlume only from the project’s official Releases page.", 11, .regular, soft,
             in: NSRect(x: c.minX, y: box.maxY + 14, width: c.width, height: 16))
        highlight(b, radius: 6)
    },
]

// MARK: - Trang

func drawPage(_ i: Int) {
    let s = steps[i]
    NSGradient(colors: [NSColor(srgbRed: 0.98, green: 0.985, blue: 1, alpha: 1), NSColor(srgbRed: 0.93, green: 0.94, blue: 0.97, alpha: 1)])!
        .draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -90)
    let badge = NSRect(x: 56, y: 34, width: 112, height: 22)
    rrect(badge, 11, fill: accent.withAlphaComponent(0.12))
    text("STEP \(i + 1) OF \(steps.count)", 11, .bold, accent, in: NSRect(x: badge.minX, y: badge.minY + 4, width: badge.width, height: 14), align: .center)
    text("Barlume · Install Guide", 11, .medium, soft, in: NSRect(x: W - 356, y: 38, width: 300, height: 14), align: .right)
    text(s.title, 26, .bold, ink, in: NSRect(x: 56, y: 64, width: W - 112, height: 34))
    text(s.caption, 15, .regular, soft, in: NSRect(x: 56, y: 104, width: W - 112, height: 44))
    clipStage { s.draw() }
}

/// Vẽ vào ngữ cảnh đã lật trục y (gốc trên trái), phóng theo `scale`.
func withFlipped(_ cg: CGContext, scale: CGFloat = 1, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    cg.saveGState()
    cg.translateBy(x: 0, y: H * scale)
    cg.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
    body()
    cg.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
}

func writePNG(_ i: Int, to url: URL, scale: CGFloat) throws {
    guard let cg = CGContext(data: nil, width: Int(W * scale), height: Int(H * scale), bitsPerComponent: 8, bytesPerRow: 0,
                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw NSError(domain: "guide", code: 1) }
    withFlipped(cg, scale: scale) { drawPage(i) }
    guard let image = cg.makeImage(),
          let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { throw NSError(domain: "guide", code: 2) }
    try png.write(to: url)
}

func writePDF(to url: URL) throws {
    var box = CGRect(x: 0, y: 0, width: W, height: H)
    let info = [kCGPDFContextTitle: "Barlume — Install Guide", kCGPDFContextCreator: "Barlume"] as CFDictionary
    guard let pdf = CGContext(url as CFURL, mediaBox: &box, info) else { throw NSError(domain: "guide", code: 3) }
    for i in steps.indices {
        pdf.beginPDFPage(nil)
        withFlipped(pdf) { drawPage(i) }
        pdf.endPDFPage()
    }
    pdf.closePDF()
}

let args = CommandLine.arguments
guard args.count >= 4 else {
    FileHandle.standardError.write(Data("dùng: install-guide <thư mục PNG> <file PDF> <ảnh Touch Bar> [ảnh icon app]\n".utf8))
    exit(2)
}
touchBarImage = NSImage(contentsOfFile: args[3])
if args.count > 4 { appIconImage = NSImage(contentsOfFile: args[4]) }
do {
    let dir = URL(fileURLWithPath: args[1], isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for old in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where old.lastPathComponent.hasPrefix("step-") {
        try? FileManager.default.removeItem(at: old)
    }
    for i in steps.indices {
        try writePNG(i, to: dir.appendingPathComponent(String(format: "step-%02d.png", i + 1)), scale: 1.5)
    }
    try writePDF(to: URL(fileURLWithPath: args[2]))
    print("✓ \(steps.count) bước → \(dir.path), \(args[2])")
} catch {
    FileHandle.standardError.write(Data("install-guide: \(error)\n".utf8))
    exit(1)
}
