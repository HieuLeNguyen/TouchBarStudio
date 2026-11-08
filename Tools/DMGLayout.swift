// Bố cục cửa sổ file .dmg: ảnh nền có mũi tên "kéo vào Applications", vị trí biểu tượng, cỡ cửa sổ.
// Không dùng thư viện ngoài, không điều khiển Finder: tự vẽ ảnh nền và tự ghi file .DS_Store.
//
//   dmg-layout background <ra.png> <tỉ lệ 1|2>
//   dmg-layout dsstore <thư mục ổ đĩa đã gắn> <tên .app> <tên file nền trong .background> [tên file hướng dẫn]
//
// release.sh gọi hai lệnh này; định dạng .DS_Store theo mô tả công khai (bộ cấp phát "Bud1" + cây B "DSDB").
import AppKit
import Foundation

enum Layout {
    static let window = CGSize(width: 660, height: 450)
    static let iconSize: CGFloat = 112
    static let app = CGPoint(x: 170, y: 172)
    static let apps = CGPoint(x: 490, y: 172)
    /// File "Hướng dẫn cài đặt" ở góc dưới trái, cạnh khung tóm tắt các bước.
    static let guide = CGPoint(x: 120, y: 338)
}

// MARK: - Ảnh nền

func drawBackground(to path: String, scale: CGFloat) throws {
    let w = Layout.window.width, h = Layout.window.height
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * scale), pixelsHigh: Int(h * scale),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { throw Fail("không tạo được ảnh") }
    rep.size = Layout.window
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    // Toạ độ lật: gốc ở góc trên trái, giống toạ độ biểu tượng trong Finder
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx.cgContext, flipped: true)
    ctx.cgContext.translateBy(x: 0, y: h)
    ctx.cgContext.scaleBy(x: 1, y: -1)

    // Nền sáng (chữ dưới biểu tượng của Finder màu đen) chuyển nhẹ từ trên xuống
    NSGradient(colors: [NSColor(srgbRed: 0.97, green: 0.98, blue: 1, alpha: 1),
                        NSColor(srgbRed: 0.90, green: 0.92, blue: 0.96, alpha: 1)])!
        .draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: 90)

    let ink = NSColor(srgbRed: 0.11, green: 0.11, blue: 0.13, alpha: 1)
    let soft = NSColor(srgbRed: 0.36, green: 0.38, blue: 0.43, alpha: 1)
    let accent = NSColor(srgbRed: 0.04, green: 0.47, blue: 1, alpha: 1)
    func text(_ s: String, _ font: NSFont, _ color: NSColor, in r: NSRect, align: NSTextAlignment = .center) {
        let p = NSMutableParagraphStyle()
        p.alignment = align
        p.lineSpacing = 2
        (s as NSString).draw(with: r, options: [.usesLineFragmentOrigin], attributes: [.font: font, .foregroundColor: color, .paragraphStyle: p])
    }

    text("Drag Barlume to Applications", .systemFont(ofSize: 21, weight: .semibold), ink, in: NSRect(x: 20, y: 30, width: w - 40, height: 30))
    text("Then open it from Applications or Launchpad", .systemFont(ofSize: 13), soft, in: NSRect(x: 20, y: 62, width: w - 40, height: 20))

    // Mũi tên giữa hai biểu tượng
    let y = Layout.app.y - 4
    let x0 = Layout.app.x + Layout.iconSize / 2 + 22, x1 = Layout.apps.x - Layout.iconSize / 2 - 22
    let shaft = NSBezierPath()
    shaft.move(to: NSPoint(x: x0, y: y))
    shaft.curve(to: NSPoint(x: x1 - 6, y: y), controlPoint1: NSPoint(x: x0 + 50, y: y - 26), controlPoint2: NSPoint(x: x1 - 56, y: y - 26))
    shaft.lineWidth = 5
    shaft.lineCapStyle = .round
    shaft.setLineDash([0.1, 11], count: 2, phase: 0)
    accent.setStroke()
    shaft.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: x1 - 14, y: y - 12))
    head.line(to: NSPoint(x: x1 + 2, y: y))
    head.line(to: NSPoint(x: x1 - 14, y: y + 12))
    head.lineWidth = 5
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.stroke()

    // Gợi ý mở file Install Guide (biểu tượng bên trái khung): ít chữ, hướng dẫn chi tiết nằm trong file có hình
    let box = NSRect(x: 214, y: 290, width: w - 238, height: 100)
    NSColor.white.withAlphaComponent(0.8).setFill()
    NSBezierPath(roundedRect: box, xRadius: 12, yRadius: 12).fill()
    NSColor.black.withAlphaComponent(0.06).setStroke()
    NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12).stroke()
    // Mũi tên nhỏ chỉ sang file hướng dẫn
    let tip = NSBezierPath()
    tip.move(to: NSPoint(x: box.minX - 10, y: Layout.guide.y - 4))
    tip.line(to: NSPoint(x: box.minX + 1, y: Layout.guide.y - 13))
    tip.line(to: NSPoint(x: box.minX + 1, y: Layout.guide.y + 5))
    tip.close()
    NSColor.white.withAlphaComponent(0.8).setFill()
    tip.fill()
    text("New here? Open Install Guide", .systemFont(ofSize: 13, weight: .semibold), ink,
         in: NSRect(x: box.minX + 16, y: box.minY + 14, width: box.width - 32, height: 18), align: .left)
    text("Step-by-step pictures: first launch, and the permissions that let the Touch Bar show music, sound and code.",
         .systemFont(ofSize: 11.5), soft, in: NSRect(x: box.minX + 16, y: box.minY + 36, width: box.width - 32, height: 34), align: .left)
    text("Don’t open the app from here — its permissions won’t stick.",
         .systemFont(ofSize: 10.5, weight: .medium), NSColor(srgbRed: 0.75, green: 0.36, blue: 0.0, alpha: 1),
         in: NSRect(x: box.minX + 16, y: box.minY + 74, width: box.width - 32, height: 16), align: .left)
    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else { throw Fail("không mã hoá được PNG") }
    try png.write(to: URL(fileURLWithPath: path))
}

// MARK: - Ghi .DS_Store

struct Fail: Error, CustomStringConvertible { let description: String; init(_ s: String) { description = s } }

extension Data {
    mutating func u32(_ v: UInt32) { Swift.withUnsafeBytes(of: v.bigEndian) { append(contentsOf: $0) } }
    mutating func u16(_ v: UInt16) { Swift.withUnsafeBytes(of: v.bigEndian) { append(contentsOf: $0) } }
    mutating func code(_ s: String) { append(contentsOf: Array(s.utf8.prefix(4)) + Array(repeating: 0x20, count: Swift.max(0, 4 - s.utf8.count))) }
    mutating func utf16(_ s: String) { for c in s.utf16 { u16(c) } }
    mutating func pad(to n: Int) { if count < n { append(Data(count: n - count)) } }
}

/// Một bản ghi: tên file ("." = chính thư mục), mã thuộc tính 4 ký tự, dữ liệu đã kèm kiểu.
struct Record {
    let name: String
    let code: String
    let payload: Data   // kiểu 4 ký tự + dữ liệu

    static func blob(_ name: String, _ code: String, _ d: Data) -> Record {
        var p = Data(); p.code("blob"); p.u32(UInt32(d.count)); p.append(d)
        return Record(name: name, code: code, payload: p)
    }
    static func long(_ name: String, _ code: String, _ v: UInt32) -> Record {
        var p = Data(); p.code("long"); p.u32(v)
        return Record(name: name, code: code, payload: p)
    }
    static func type(_ name: String, _ code: String, _ v: String) -> Record {
        var p = Data(); p.code("type"); p.code(v)
        return Record(name: name, code: code, payload: p)
    }
    /// Vị trí tâm biểu tượng trong cửa sổ.
    static func iloc(_ name: String, _ pt: CGPoint) -> Record {
        var d = Data(); d.u32(UInt32(pt.x)); d.u32(UInt32(pt.y)); d.append(contentsOf: [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0, 0])
        return blob(name, "Iloc", d)
    }

    var encoded: Data {
        var d = Data()
        d.u32(UInt32(name.utf16.count)); d.utf16(name); d.code(code); d.append(payload)
        return d
    }
}

func plist(_ o: [String: Any]) throws -> Data {
    try PropertyListSerialization.data(fromPropertyList: o, format: .binary, options: 0)
}

/// Alias kiểu cũ (phiên bản 2) trỏ tới ảnh nền trên ổ đĩa đang gắn: Finder đọc khoá backgroundImageAlias.
func alias(for url: URL, volume: URL) throws -> Data {
    let vol = try volume.resourceValues(forKeys: [.volumeNameKey, .volumeCreationDateKey])
    let volName = vol.volumeName ?? volume.lastPathComponent
    let hfs: (Date?) -> UInt32 = { UInt32(max(0, ($0 ?? Date()).timeIntervalSince1970 + 2_082_844_800)) }
    func inode(_ u: URL) throws -> UInt32 {
        var st = stat()
        guard stat(u.path, &st) == 0 else { throw Fail("không đọc được \(u.path)") }
        return UInt32(truncatingIfNeeded: st.st_ino)
    }
    let parent = url.deletingLastPathComponent()
    let fileDate = try url.resourceValues(forKeys: [.creationDateKey]).creationDate
    func pascal(_ s: String, _ size: Int) -> Data {
        let b = Array(s.utf8.prefix(size - 1))
        var d = Data([UInt8(b.count)]); d.append(contentsOf: b); d.pad(to: size); return d
    }
    var d = Data()
    d.append(Data(count: 4))           // app creator
    d.u16(0)                           // độ dài, điền sau
    d.u16(2)                           // phiên bản
    d.u16(0)                           // loại: file
    d.append(pascal(volName, 28))
    d.u32(hfs(vol.volumeCreationDate))
    d.code("H+")
    d.u16(5)                           // ổ tháo được (ảnh đĩa)
    d.u32(try inode(parent))
    d.append(pascal(url.lastPathComponent, 64))
    d.u32(try inode(url))
    d.u32(hfs(fileDate))
    d.append(Data(count: 8))           // kiểu + creator
    d.u16(0xFFFF); d.u16(0xFFFF)       // nlvlFrom / nlvlTo
    d.u32(0); d.u16(0); d.append(Data(count: 10))
    func tag(_ t: Int16, _ v: Data) {
        d.u16(UInt16(bitPattern: t)); d.u16(UInt16(v.count)); d.append(v)
        if v.count % 2 == 1 { d.append(0) }
    }
    func uni(_ s: String) -> Data { var v = Data(); v.u16(UInt16(s.utf16.count)); v.utf16(s); return v }
    let rel = "/" + url.path.dropFirst(volume.path.count).drop { $0 == "/" }
    tag(0, Data(parent.lastPathComponent.utf8))
    tag(2, Data((volName + rel.replacingOccurrences(of: "/", with: ":")).utf8))
    tag(14, uni(url.lastPathComponent))
    tag(15, uni(volName))
    tag(18, Data(rel.utf8))
    tag(19, Data(volume.path.utf8))
    d.u16(0xFFFF); d.u16(0)
    let n = UInt16(d.count)
    d[4] = UInt8(n >> 8); d[5] = UInt8(n & 0xFF)
    return d
}

func writeDSStore(volume: URL, app: String, background: String, guide: String?) throws {
    /// Tên file đúng như ổ HFS+ lưu (dạng tách dấu): bản ghi .DS_Store phải trùng từng ký tự với tên trên đĩa.
    func fsName(_ name: String) throws -> String {
        let names = try FileManager.default.contentsOfDirectory(atPath: volume.path)
        guard let hit = names.first(where: { $0.precomposedStringWithCanonicalMapping == name.precomposedStringWithCanonicalMapping })
        else { throw Fail("không thấy \(name) trên ổ đĩa") }
        return hit
    }
    let bg = volume.appendingPathComponent(".background").appendingPathComponent(background)
    guard FileManager.default.fileExists(atPath: bg.path) else { throw Fail("thiếu ảnh nền \(bg.path)") }
    let bookmark = try bg.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    let w = Layout.window
    // Khung cửa sổ tính cả thanh tiêu đề (~32 điểm) nên cộng thêm để ảnh nền hiện trọn
    let titleBar = 32
    let records = [
        Record.blob(".", "bwsp", try plist([
            "ContainerShowSidebar": false, "ShowPathbar": false, "ShowSidebar": false, "ShowStatusBar": false,
            "ShowTabView": false, "ShowToolbar": false, "SidebarWidth": 0,
            "WindowBounds": "{{200, 140}, {\(Int(w.width)), \(Int(w.height) + titleBar)}}",
        ])),
        Record.blob(".", "icvp", try plist([
            "arrangeBy": "none", "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
            "backgroundImageAlias": try alias(for: bg, volume: volume), "backgroundType": 2,
            "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 100.0, "iconSize": Double(Layout.iconSize),
            "labelOnBottom": true, "showIconPreview": true, "showItemInfo": false, "textSize": 13.0, "viewOptionsVersion": 1,
        ])),
        Record.blob(".", "pBBk", bookmark),
        Record.long(".", "vSrn", 1),
        Record.type(".", "vstl", "icnv"),
        Record.iloc(app, Layout.app),
        Record.iloc("Applications", Layout.apps),
    ] + (try guide.map { [Record.iloc(try fsName($0), Layout.guide)] } ?? [])
    let sorted = records.sorted { a, b in
        let x = a.name.lowercased(), y = b.name.lowercased()
        return x != y ? Array(x.utf16).lexicographicallyPrecedes(Array(y.utf16)) : a.code < b.code
    }

    // Nút lá duy nhất của cây B
    var leaf = Data(); leaf.u32(0); leaf.u32(UInt32(sorted.count))
    for r in sorted { leaf.append(r.encoded) }
    var leafLog = 12
    while (1 << leafLog) < leaf.count { leafLog += 1 }
    let leafOff = UInt32(1 << leafLog)

    var dsdb = Data(); dsdb.u32(2); dsdb.u32(0); dsdb.u32(UInt32(records.count)); dsdb.u32(1); dsdb.u32(0x1000)

    // Bộ cấp phát kiểu "buddy": khối 0 = bảng cấp phát, 1 = DSDB, 2 = nút lá. Phần đầu file chiếm 32 byte đầu.
    let allocs: [(off: UInt32, log: Int)] = [(0, 5), (0x20, 5), (0x800, 11), (leafOff, leafLog)]
    var free = Array(repeating: [UInt32](), count: 32)
    func walk(_ off: UInt64, _ log: Int) {
        let size = UInt64(1) << UInt64(log)
        if allocs.contains(where: { UInt64($0.off) == off && $0.log == log }) { return }
        let hit = allocs.contains { UInt64($0.off) < off + size && off < UInt64($0.off) + (UInt64(1) << UInt64($0.log)) }
        if !hit { free[log].append(UInt32(off)); return }
        walk(off, log - 1); walk(off + size / 2, log - 1)
    }
    walk(0, 31)
    var info = Data(); info.u32(3); info.u32(0)
    for a in [UInt32(0x800 | 11), UInt32(0x20 | 5), leafOff | UInt32(leafLog)] { info.u32(a) }
    info.pad(to: 8 + 256 * 4)
    info.u32(1); info.append(4); info.code("DSDB"); info.u32(1)
    for list in free { info.u32(UInt32(list.count)); for o in list { info.u32(o) } }
    guard info.count <= 0x800, dsdb.count <= 0x20 else { throw Fail("khối .DS_Store quá lớn") }

    var file = Data(); file.u32(1); file.code("Bud1")
    file.u32(0x800); file.u32(0x800); file.u32(0x800)
    file.append(contentsOf: [0x00, 0x00, 0x10, 0x0C, 0x00, 0x00, 0x00, 0x87, 0x00, 0x00, 0x20, 0x0B, 0x00, 0x00, 0x00, 0x00])
    // Vị trí khối tính từ byte thứ 4 của file
    func place(_ d: Data, at off: UInt32) { file.pad(to: 4 + Int(off)); file.replaceSubrange((4 + Int(off))..<(4 + Int(off) + d.count), with: d) }
    file.pad(to: 4 + Int(leafOff) + (1 << leafLog))
    place(dsdb, at: 0x20)
    place(info, at: 0x800)
    place(leaf, at: leafOff)
    try file.write(to: volume.appendingPathComponent(".DS_Store"))
}

// MARK: - Chạy

let args = CommandLine.arguments
do {
    switch args.count > 1 ? args[1] : "" {
    case "background" where args.count == 4:
        try drawBackground(to: args[2], scale: CGFloat(Double(args[3]) ?? 1))
    case "dsstore" where args.count == 5 || args.count == 6:
        try writeDSStore(volume: URL(fileURLWithPath: args[2], isDirectory: true), app: args[3], background: args[4],
                         guide: args.count == 6 ? args[5] : nil)
    default:
        FileHandle.standardError.write(Data("dùng: dmg-layout background <ra.png> <tỉ lệ> | dsstore <ổ đĩa> <tên .app> <tên ảnh nền>\n".utf8))
        exit(2)
    }
} catch {
    FileHandle.standardError.write(Data("dmg-layout: \(error)\n".utf8))
    exit(1)
}
