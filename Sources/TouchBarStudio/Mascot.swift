import AppKit
import SwiftUI

/// Linh vật pixel 14×10 ô: 8 hàng thân (vẽ từ chuỗi) + 2 hàng chân. Viền tự sinh quanh thân.
/// Ký hiệu trong `rows`: "o" thân, "b" phần phụ (bụng, hạt, lưới loa…), "h" chỗ bóng sáng, "." trống;
/// ký hiệu khác lấy màu trong `extra` (mặt trắng, mũi đỏ, nơ…), không tự có viền.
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
    /// Màu cho các ký hiệu riêng trong `rows`.
    var extra: [Character: Color] = [:]
    /// Cột các mắt (mắt cao hai ô từ hàng `eyeY`); rỗng = mắt đã vẽ sẵn trong hình.
    var eyeX = [4, 9]
    var eyeY = 3
    /// Hàng miệng cười khi vui; nil = không vẽ miệng (có mỏ, mũi chỗ đó…).
    var mouthY: Int? = 5
    /// Cột hai chân; nil = không chân (đầu, cá…): nhún lên xuống thay cho bước chân.
    var legX: [Int]? = [4, 9]
    var legColor: Color? = nil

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
        Mascot(id: "dino", name: "Khủng long", blurb: "Chú khủng long xám của trang mất mạng",
               rows: ["......oooooo..", "......oooooo..", "......oooooo..", "......ooo.....",
                      "o....ooooo....", "oo..oooooob...", "ooooooooo.....", ".ooooooo......"],
               body: Color(white: 0.62), outline: Color(white: 0.38), accent: Color(white: 0.62),
               eye: Color(white: 0.12), cheek: nil, eyeX: [8], eyeY: 1, mouthY: nil, legX: [3, 6]),
        Mascot(id: "meomay", name: "Mèo máy", blurb: "Đầu mèo máy xanh, mũi đỏ, chuông vàng",
               rows: ["....oooooo....", "..oooooooooo..", ".ooowwwwwwooo.", ".oowwwwwwwwoo.",
                      ".oowwwrrwwwoo.", ".oowwwwwwwwoo.", "..oowwwwwwoo..", "..rrrrryrrrr.."],
               body: Color(red: 0.15, green: 0.6, blue: 0.95), outline: Color(red: 0.05, green: 0.25, blue: 0.5),
               accent: Color(red: 0.15, green: 0.6, blue: 0.95), cheek: nil,
               extra: ["w": .white, "r": Color(red: 0.9, green: 0.15, blue: 0.15), "y": Color(red: 1.0, green: 0.85, blue: 0.2)],
               eyeX: [5, 8], eyeY: 2, mouthY: 5, legX: nil),
        Mascot(id: "nhen", name: "Mặt nạ nhện", blurb: "Đầu siêu anh hùng nhện đỏ, mắt trắng to",
               rows: ["....oooooo....", "..oooobooooo..", ".owwwoboowwwo.", ".owwwwbbwwwwo.",
                      ".oowwobbowwoo.", ".ooooobbooooo.", "..oooobboooo..", "...oooooooo..."],
               body: Color(red: 0.85, green: 0.1, blue: 0.12), outline: Color(red: 0.3, green: 0.0, blue: 0.02),
               accent: Color(red: 0.45, green: 0.02, blue: 0.05), cheek: nil, extra: ["w": .white],
               eyeX: [], mouthY: nil, legX: nil),
        Mascot(id: "bug", name: "Bọ lỗi", blurb: "Con bug trong code, mai đỏ chấm đen",
               rows: ["...k......k...", "....k....k....", "....kkkkkk....", "...kkkkkkkk...",
                      "..oooobboooo..", ".obooobbooobo.", ".ooboobbooboo.", "..oooobboooo.."],
               body: Color(red: 0.9, green: 0.15, blue: 0.12), outline: Color(red: 0.35, green: 0.02, blue: 0.02),
               accent: Color(white: 0.1), eye: .white, cheek: nil, extra: ["k": Color(white: 0.12)],
               eyeX: [5, 8], eyeY: 2, mouthY: nil, legX: [3, 10], legColor: Color(white: 0.12)),
        Mascot(id: "cavang", name: "Cá vàng", blurb: "Cá vàng đuôi xoè bơi tung tăng",
               rows: ["......ooo.....", "....oooooo....", "b..oooooooooo.", "bb.ooooooooooo",
                      "bbbooooooooooo", "bb.ooooooooooo", "b..oooooooooo.", ".....oob......"],
               body: Color(red: 1.0, green: 0.55, blue: 0.1), outline: Color(red: 0.6, green: 0.2, blue: 0.0),
               accent: Color(red: 1.0, green: 0.78, blue: 0.35), cheek: nil, eyeX: [10], eyeY: 3, mouthY: nil, legX: nil),
        Mascot(id: "canhcut", name: "Cánh cụt", blurb: "Chim cánh cụt bụng trắng, đi lạch bạch",
               rows: ["....oooooo....", "...oooooooo...", "..oowwwwwwoo..", "..owwwwwwwwo..",
                      ".oowwwyywwwoo.", ".oowwwwwwwwoo.", ".oowwwwwwwwoo.", "..oowwwwwwoo.."],
               body: Color(red: 0.24, green: 0.28, blue: 0.38), outline: Color(red: 0.08, green: 0.09, blue: 0.14),
               accent: Color(red: 0.24, green: 0.28, blue: 0.38),
               extra: ["w": .white, "y": Color(red: 1.0, green: 0.6, blue: 0.1)],
               eyeX: [5, 8], eyeY: 2, mouthY: nil, legX: [4, 9], legColor: Color(red: 1.0, green: 0.6, blue: 0.1)),
        Mascot(id: "vitvang", name: "Vịt vàng", blurb: "Vịt vàng tròn xoe, má hồng",
               rows: [".....oooo.....", "....oooooo....", "...oooooooo...", "...oooooooo...",
                      "...ooyyyyoo...", ".oooooooooooo.", ".oooooooooooo.", "..oooooooooo.."],
               body: Color(red: 1.0, green: 0.86, blue: 0.2), outline: Color(red: 0.65, green: 0.45, blue: 0.05),
               accent: Color(red: 1.0, green: 0.86, blue: 0.2), extra: ["y": Color(red: 1.0, green: 0.55, blue: 0.1)],
               eyeX: [5, 8], eyeY: 2, mouthY: nil, legX: [4, 9], legColor: Color(red: 1.0, green: 0.55, blue: 0.1)),
        Mascot(id: "meochuot", name: "Mèo và chuột", blurb: "Cặp oan gia mèo xám và chuột nâu",
               rows: ["o......o......", "oo....oo......", "oooooooo......", "owwoowwo.mm.mm",
                      "owwoowwo.mmmmm", "oowwwwoo.mmmmm", ".oowwoo...mmm.", "..oooo.....m.."],
               body: Color(red: 0.55, green: 0.6, blue: 0.72), outline: Color(red: 0.2, green: 0.22, blue: 0.3),
               accent: Color(red: 0.55, green: 0.6, blue: 0.72), cheek: nil,
               extra: ["w": .white, "m": Color(red: 0.72, green: 0.47, blue: 0.25)],
               eyeX: [2, 5, 10, 12], eyeY: 3, mouthY: nil, legX: [2, 5]),
        Mascot(id: "meotrang", name: "Mèo trắng", blurb: "Mèo trắng dễ thương đeo nơ đỏ",
               rows: [".o......rr.rr.", ".oo....orrrrr.", ".ooooooooorrr.", "oooooooooooooo",
                      "oooooooooooooo", "ooooooyyoooooo", ".oooooooooooo.", "..oooooooooo.."],
               body: .white, outline: Color(white: 0.45), accent: .white,
               extra: ["r": Color(red: 0.92, green: 0.12, blue: 0.25), "y": Color(red: 1.0, green: 0.8, blue: 0.1)],
               mouthY: nil, legX: nil),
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
            if let c = extra[kind] { cell(p[0], p[1], c); continue }
            let edge = [[1, 0], [-1, 0], [0, 1], [0, -1]].contains { map[[p[0] + $0[0], p[1] + $0[1]]] == nil }
            switch kind {
            case "b": cell(p[0], p[1], edge ? outline : accent)
            case "h": cell(p[0], p[1], .white)
            default: cell(p[0], p[1], edge ? outline : body)
            }
        }
        // Mắt: hai ô dọc, nhắm mắt / vui thì còn một vạch
        for ex in eyeX {
            if blink || pose == .happy { cell(ex, eyeY + 1, eye) } else { cell(ex, eyeY, eye); cell(ex, eyeY + 1, eye) }
        }
        if let cheek, eyeX.count >= 2 { cell(eyeX[0] - 1, eyeY + 2, cheek); cell(eyeX[eyeX.count - 1] + 1, eyeY + 2, cheek) }
        if pose == .happy, let my = mouthY, let first = eyeX.first, let last = eyeX.last {
            let mid = (first + last) / 2
            cell(mid, my, outline); cell(mid + 1, my, outline)
        }
        guard let lx = legX, lx.count == 2 else { return }
        let (l, r) = (lx[0], lx[1])
        let legs: [[Int]]
        switch pose {
        case .stand, .happy: legs = [[l, 8], [l + 1, 8], [r - 1, 8], [r, 8]]
        case .walkA: legs = [[l, 8], [l, 9], [r, 8]]
        case .walkB: legs = [[l, 8], [r, 8], [r, 9]]
        }
        for p in legs { cell(p[0], p[1], legColor ?? outline) }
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

    /// Xoá linh vật làm từ ảnh: ảnh vào Thùng rác (khôi phục được), linh vật đang chọn quay về mặc định.
    @MainActor static func remove() {
        try? FileManager.default.trashItem(at: file, resultingItemURL: nil)
        cache = nil
        if Settings.shared.mascot == "photo" { Settings.shared.mascot = "mochi" }
    }
}

/// Vẽ linh vật đang chọn trong cài đặt (pixel có sẵn hoặc làm từ ảnh).
enum MascotRenderer {
    static func draw(_ g: GraphicsContext, id: String, at origin: CGPoint, px: CGFloat, pose: Mascot.Pose, blink: Bool, flip: Bool) {
        if id == "photo", let grid = PhotoMascot.grid() {
            // Linh vật từ ảnh không có chân: nhún theo bước thay cho chân so le
            let bob: CGFloat = pose == .walkA ? -px : 0
            PhotoMascot.draw(g, grid: grid, at: CGPoint(x: origin.x, y: origin.y + bob), px: px, flip: flip)
        } else {
            let m = Mascot.find(id)
            // Không chân: hạ xuống sát đất và nhún theo bước
            let drop: CGFloat = m.legX == nil ? 2 * px + (pose == .walkA ? -px : 0) : 0
            m.draw(g, at: CGPoint(x: origin.x, y: origin.y + drop), px: px, pose: pose, blink: blink, flip: flip)
        }
    }
}
