import AppKit
import SwiftUI

/// Linh vật pixel 14×10 ô: 8 hàng thân (vẽ từ chuỗi) + 2 hàng chân. Viền tự sinh quanh thân.
/// Ký hiệu trong `rows`: "o" thân, "b" phần phụ (bụng, hạt, lưới loa…), "h" chỗ bóng sáng, "." trống.
/// Thêm linh vật mới: thêm một phần tử vào `Mascot.all`.
struct Mascot: Identifiable, Equatable {
    let id: String
    let name: String
    let blurb: String
    let rows: [String]
    let body: Color
    let outline: Color
    let accent: Color
    var eye: Color = .black
    var cheek: Color? = Color(red: 1.0, green: 0.62, blue: 0.62)

    static let cols = 14, rows = 10

    static let all: [Mascot] = [
        Mascot(id: "mochi", name: "Mochi", blurb: "Bé cam của Claude, chạy khi Claude đang nghĩ",
               rows: ["...o......o...", "..oooooooooo..", ".oooooooooooo.", ".oooooooooooo.",
                      ".oooooooooooo.", ".oooooooooooo.", ".oooooooooooo.", "..oooooooooo.."],
               body: Color(red: 0.96, green: 0.56, blue: 0.40), outline: Color(red: 0.42, green: 0.17, blue: 0.10),
               accent: Color(red: 0.96, green: 0.56, blue: 0.40)),
        Mascot(id: "bo", name: "Bơ", blurb: "Quả bơ tròn trịa, bụng có hạt",
               rows: [".....oooo.....", "....oooooo....", "...oooooooo...", "..oooooooooo..",
                      "..ooooobboooo.", "..oooobbbbooo.", "..oooobbbbooo.", "...oooooooo..."],
               body: Color(red: 0.55, green: 0.78, blue: 0.32), outline: Color(red: 0.16, green: 0.32, blue: 0.10),
               accent: Color(red: 0.58, green: 0.38, blue: 0.20)),
        Mascot(id: "may", name: "Mây", blurb: "Đám mây trắng lững lờ",
               rows: ["....oo..oo....", "...oooooooo...", ".oooooooooooo.", "oooooooooooooo",
                      "oooooooooooooo", "oooooooooooooo", ".oooooooooooo.", "..oooooooooo.."],
               body: Color(white: 0.96), outline: Color(red: 0.45, green: 0.58, blue: 0.75),
               accent: Color(white: 0.96), cheek: Color(red: 1.0, green: 0.75, blue: 0.8)),
        Mascot(id: "bip", name: "Bíp", blurb: "Rô-bốt nhỏ, mắt xanh phát sáng",
               rows: ["......hh......", "......bb......", "..oooooooooo..", "..oooooooooo..",
                      "..oooooooooo..", "..obbbbbbbbo..", "..oooooooooo..", "..oooooooooo.."],
               body: Color(white: 0.72), outline: Color(white: 0.28), accent: Color(white: 0.45),
               eye: Color(red: 0.35, green: 0.95, blue: 1.0), cheek: nil),
        Mascot(id: "lua", name: "Lửa", blurb: "Ngọn lửa nhỏ nhảy nhót",
               rows: ["......o.......", ".....oo...o...", "....oooo.oo...", "...ooooooooo..",
                      "..oooooooooo..", "..ooobbbbooo..", "..oobbbbbboo..", "...oooooooo..."],
               body: Color(red: 1.0, green: 0.45, blue: 0.18), outline: Color(red: 0.55, green: 0.12, blue: 0.05),
               accent: Color(red: 1.0, green: 0.85, blue: 0.30), cheek: nil),
        Mascot(id: "bot", name: "Bọt", blurb: "Bong bóng xà phòng trong veo",
               rows: [".....oooo.....", "...oooooooo...", "..ohhooooooo..", ".ohoooooooooo.",
                      ".oooooooooooo.", ".oooooooooooo.", "..oooooooooo..", "...oooooooo..."],
               body: Color(red: 0.55, green: 0.80, blue: 1.0).opacity(0.85), outline: Color(red: 0.20, green: 0.45, blue: 0.80),
               accent: Color(red: 0.55, green: 0.80, blue: 1.0), cheek: Color(red: 1.0, green: 0.7, blue: 0.85)),
    ]

    static func find(_ id: String) -> Mascot { all.first { $0.id == id } ?? all[0] }

    enum Pose { case stand, walkA, walkB, happy }

    /// Các ô thân: (cột, hàng) → loại ô.
    private var cells: [[Int]: Character] {
        var out: [[Int]: Character] = [:]
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." { out[[x, y]] = ch }
        }
        return out
    }

    /// Vẽ với góc trên bên trái tại `origin`, mỗi ô cạnh `px`; `flip` = quay sang trái.
    func draw(_ g: GraphicsContext, at origin: CGPoint, px: CGFloat, pose: Pose, blink: Bool, flip: Bool) {
        func cell(_ x: Int, _ y: Int, _ c: Color) {
            let cx = flip ? Self.cols - 1 - x : x
            g.fill(Path(CGRect(x: origin.x + CGFloat(cx) * px, y: origin.y + CGFloat(y) * px, width: px + 0.3, height: px + 0.3)), with: .color(c))
        }
        let map = cells
        for (p, kind) in map {
            let edge = [[1, 0], [-1, 0], [0, 1], [0, -1]].contains { map[[p[0] + $0[0], p[1] + $0[1]]] == nil }
            switch kind {
            case "b": cell(p[0], p[1], edge ? outline : accent)
            case "h": cell(p[0], p[1], .white)
            default: cell(p[0], p[1], edge ? outline : body)
            }
        }
        // Mắt: hai ô dọc, nhắm mắt / vui thì còn một vạch
        for ex in [4, 9] {
            if blink || pose == .happy { cell(ex, 4, eye) } else { cell(ex, 3, eye); cell(ex, 4, eye) }
        }
        if let cheek { cell(3, 5, cheek); cell(10, 5, cheek) }
        if pose == .happy { cell(6, 5, outline); cell(7, 5, outline) }
        let legs: [[Int]]
        switch pose {
        case .stand, .happy: legs = [[4, 8], [5, 8], [8, 8], [9, 8]]
        case .walkA: legs = [[4, 8], [4, 9], [9, 8]]
        case .walkB: legs = [[4, 8], [9, 8], [9, 9]]
        }
        for l in legs { cell(l[0], l[1], outline) }
    }
}

/// Linh vật làm từ ảnh: chủ thể tách nền rồi thu thành lưới ô màu 14×10.
enum PhotoMascot {
    static var file: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TouchBarStudio")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("mascot-photo.png")
    }

    /// Lưới màu đã đọc (đọc một lần, xoá khi đổi ảnh).
    nonisolated(unsafe) private static var cache: [[Color?]]?

    static func grid() -> [[Color?]]? {
        if let c = cache { return c }
        guard let img = NSImage(contentsOf: file)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let g = pixelGrid(img, cols: Mascot.cols, rows: Mascot.rows) else { return nil }
        cache = g
        return g
    }

    /// Tạo linh vật từ ảnh: tách chủ thể, lưu lại, trả về lưới để xem trước.
    static func make(from url: URL) throws -> [[Color?]] {
        let cut = try SubjectLift.cutout(url)
        guard let g = pixelGrid(cut, cols: Mascot.cols, rows: Mascot.rows) else { throw SubjectLift.Failure.noSubject }
        let rep = NSBitmapImageRep(cgImage: cut)
        try rep.representation(using: .png, properties: [:])?.write(to: file)
        cache = g
        return g
    }

    /// Thu ảnh (đã tách nền) vào lưới ô, giữ tỉ lệ, đặt sát đáy; ô gần trong suốt bỏ trống.
    static func pixelGrid(_ img: CGImage, cols: Int, rows: Int) -> [[Color?]]? {
        let scale = min(Double(cols) / Double(img.width), Double(rows) / Double(img.height))
        let w = max(1, Int((Double(img.width) * scale).rounded())), h = max(1, Int((Double(img.height) * scale).rounded()))
        var buf = [UInt8](repeating: 0, count: cols * rows * 4)
        guard let ctx = CGContext(data: &buf, width: cols, height: rows, bitsPerComponent: 8, bytesPerRow: cols * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(img, in: CGRect(x: (cols - w) / 2, y: 0, width: w, height: h))
        var out: [[Color?]] = Array(repeating: Array(repeating: nil, count: cols), count: rows)
        for y in 0..<rows { for x in 0..<cols {
            let i = ((rows - 1 - y) * cols + x) * 4   // bitmap tính từ đáy
            let a = Double(buf[i + 3]) / 255
            guard a > 0.45 else { continue }
            out[y][x] = Color(red: Double(buf[i]) / 255 / a, green: Double(buf[i + 1]) / 255 / a, blue: Double(buf[i + 2]) / 255 / a)
        } }
        return out
    }

    static func draw(_ g: GraphicsContext, grid: [[Color?]], at origin: CGPoint, px: CGFloat, flip: Bool) {
        for (y, row) in grid.enumerated() { for (x, c) in row.enumerated() {
            guard let c else { continue }
            let cx = flip ? Mascot.cols - 1 - x : x
            g.fill(Path(CGRect(x: origin.x + CGFloat(cx) * px, y: origin.y + CGFloat(y) * px, width: px + 0.3, height: px + 0.3)), with: .color(c))
        } }
    }

    static func reset() { cache = nil }
}

/// Vẽ linh vật đang chọn trong cài đặt (pixel có sẵn hoặc làm từ ảnh).
enum MascotRenderer {
    static func draw(_ g: GraphicsContext, id: String, at origin: CGPoint, px: CGFloat, pose: Mascot.Pose, blink: Bool, flip: Bool) {
        if id == "photo", let grid = PhotoMascot.grid() {
            // Linh vật từ ảnh không có chân: nhún theo bước thay cho chân so le
            let bob: CGFloat = pose == .walkA ? -px : 0
            PhotoMascot.draw(g, grid: grid, at: CGPoint(x: origin.x, y: origin.y + bob), px: px, flip: flip)
        } else {
            Mascot.find(id).draw(g, at: origin, px: px, pose: pose, blink: blink, flip: flip)
        }
    }
}
