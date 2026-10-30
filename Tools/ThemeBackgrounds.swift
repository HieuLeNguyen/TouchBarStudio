import CoreGraphics
import Foundation

// Vẽ các nền chủ đề cho dải Touch Bar (2170×60 điểm, vẽ gấp đôi rồi thu nhỏ cho mịn).
// Mỗi nền là một vòng lặp liền mạch: mọi chuyển động đều quay đúng số vòng nguyên trong `loop` giây.
// Chạy: swift Tools/ThemeBackgrounds.swift <tên> | ffmpeg … (xem Tools/make-backgrounds.sh)

let W: CGFloat = 2170, H: CGFloat = 60, S: CGFloat = 2
let fps = 30.0, loop = 12.0
let frames = Int(fps * loop)

struct RNG {
    var s: UInt64
    mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) }
    mutating func r(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
    mutating func i(_ a: Int, _ b: Int) -> Int { a + Int(next() * Double(b - a + 1)) % (b - a + 1) }
}

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
func mix(_ a: UInt32, _ b: UInt32, _ t: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    func c(_ v: UInt32, _ s: UInt32) -> CGFloat { CGFloat((v >> s) & 255) / 255 }
    return CGColor(red: c(a, 16) + (c(b, 16) - c(a, 16)) * t, green: c(a, 8) + (c(b, 8) - c(a, 8)) * t,
                   blue: c(a, 0) + (c(b, 0) - c(a, 0)) * t, alpha: alpha)
}
let tau = 2 * Double.pi
/// Dao động tuần hoàn đúng `n` vòng mỗi lần lặp.
func osc(_ t: Double, _ n: Double, _ ph: Double = 0) -> Double { sin(tau * (n * t / loop + ph)) }

extension CGContext {
    func vgradient(_ top: UInt32, _ bottom: UInt32, from y0: CGFloat = 0, to y1: CGFloat = H) {
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [rgb(top), rgb(bottom)] as CFArray, locations: [0, 1])!
        saveGState(); clip(to: CGRect(x: 0, y: y0, width: W, height: y1 - y0))
        drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [])
        restoreGState()
    }
    /// Đốm sáng mềm: tâm màu `c`, nhạt dần ra bán kính `r`.
    func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: CGColor) {
        let clear = c.copy(alpha: 0)!
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c, clear] as CFArray, locations: [0, 1])!
        drawRadialGradient(g, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
    }
    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: CGColor) {
        setFillColor(c); fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    func poly(_ pts: [CGPoint], _ c: CGColor) {
        guard let f = pts.first else { return }
        beginPath(); move(to: f); for p in pts.dropFirst() { addLine(to: p) }; closePath()
        setFillColor(c); fillPath()
    }
}

// MARK: Các phần dùng chung

/// Bông tuyết rơi: mỗi bông rơi đúng `k` lần qua dải mỗi vòng lặp, lắc ngang nhẹ.
struct Snow {
    struct Flake { var x, y0, r, sway, ph: Double; var k: Int; var a: Double }
    var flakes: [Flake] = []
    init(seed: UInt64, count: Int, size: ClosedRange<Double>, speed: ClosedRange<Int>, alpha: ClosedRange<Double>) {
        var g = RNG(s: seed)
        for _ in 0..<count {
            flakes.append(Flake(x: g.r(0, Double(W)), y0: g.r(0, 1), r: g.r(size.lowerBound, size.upperBound),
                                sway: g.r(2, 9), ph: g.next(), k: g.i(speed.lowerBound, speed.upperBound), a: g.r(alpha.lowerBound, alpha.upperBound)))
        }
    }
    func draw(_ c: CGContext, _ t: Double) {
        let span = Double(H) + 8
        for f in flakes {
            let y = (f.y0 + Double(f.k) * t / loop).truncatingRemainder(dividingBy: 1) * span - 4
            let x = f.x + f.sway * osc(t, Double(max(1, f.k)), f.ph)
            c.glow(CGFloat(x), CGFloat(y), CGFloat(f.r * 2.2), rgb(0xFFFFFF, CGFloat(f.a * 0.35)))
            c.dot(CGFloat(x), CGFloat(y), CGFloat(f.r), rgb(0xF4F8FF, CGFloat(f.a)))
        }
    }
}

/// Sao lấp lánh.
func stars(_ c: CGContext, _ t: Double, seed: UInt64, count: Int, maxY: CGFloat) {
    var g = RNG(s: seed)
    for _ in 0..<count {
        let x = g.r(0, Double(W)), y = g.r(1, Double(maxY)), r = g.r(0.35, 0.9), n = Double(g.i(1, 4)), ph = g.next()
        let a = 0.45 + 0.4 * osc(t, n, ph)
        c.dot(CGFloat(x), CGFloat(y), CGFloat(r), rgb(0xFFFFFF, CGFloat(a)))
    }
}

func moon(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ tint: UInt32) {
    c.glow(x, y, r * 4, rgb(tint, 0.22))
    c.dot(x, y, r, rgb(tint))
    c.dot(x - r * 0.3, y - r * 0.2, r * 0.22, rgb(0x000000, 0.06))
    c.dot(x + r * 0.35, y + r * 0.3, r * 0.16, rgb(0x000000, 0.06))
}

// MARK: Tuyết rơi trong đêm

let snowFar = Snow(seed: 11, count: 260, size: 0.4...0.8, speed: 1...2, alpha: 0.35...0.6)
let snowNear = Snow(seed: 12, count: 120, size: 0.9...1.6, speed: 2...4, alpha: 0.7...0.95)

func snowNight(_ c: CGContext, _ t: Double) {
    snowScene(c, t)
    snowNear.draw(c, t)
}

/// Cảnh đêm tuyết (trời, trăng, rặng thông, nhà, mặt tuyết), chưa có lớp tuyết rơi gần.
func snowScene(_ c: CGContext, _ t: Double) {
    c.vgradient(0x08122B, 0x1E3358)
    stars(c, t, seed: 3, count: 140, maxY: 40)
    moon(c, 1730, 17, 9, 0xF3F0DC)
    snowFar.draw(c, t)
    // Đồi tuyết và rặng thông xa
    var g = RNG(s: 21)
    var x: CGFloat = -10
    while x < W + 10 {
        let h = CGFloat(g.r(9, 20)), w = h * 0.55
        c.poly([CGPoint(x: x, y: H - 5), CGPoint(x: x + w / 2, y: H - 5 - h), CGPoint(x: x + w, y: H - 5)], rgb(0x0E1D33))
        c.poly([CGPoint(x: x + w * 0.2, y: H - 5 - h * 0.45), CGPoint(x: x + w / 2, y: H - 5 - h * 0.75),
                CGPoint(x: x + w * 0.8, y: H - 5 - h * 0.45)], rgb(0xDCE8F5, 0.55))
        x += CGFloat(g.r(6, 26))
    }
    // Nhà nhỏ có cửa sổ ấm
    for hx in stride(from: CGFloat(140), to: W, by: 430) {
        let bx = hx + CGFloat(RNG(s: UInt64(hx)).s % 60)
        c.poly([CGPoint(x: bx, y: H - 5), CGPoint(x: bx, y: H - 15), CGPoint(x: bx + 8, y: H - 22),
                CGPoint(x: bx + 16, y: H - 15), CGPoint(x: bx + 16, y: H - 5)], rgb(0x16233A))
        c.poly([CGPoint(x: bx - 1.5, y: H - 15), CGPoint(x: bx + 8, y: H - 23.5), CGPoint(x: bx + 17.5, y: H - 15),
                CGPoint(x: bx + 16, y: H - 14), CGPoint(x: bx + 8, y: H - 21), CGPoint(x: bx, y: H - 14)], rgb(0xEAF2FF))
        let flick = CGFloat(0.85 + 0.15 * osc(t, 6, Double(bx)))
        c.glow(bx + 8, H - 10, 9, rgb(0xFFB54A, 0.35 * flick))
        c.setFillColor(rgb(0xFFC766, flick)); c.fill(CGRect(x: bx + 5, y: H - 12, width: 6, height: 4))
    }
    // Mặt tuyết
    c.beginPath(); c.move(to: CGPoint(x: 0, y: H))
    for i in stride(from: 0, through: Int(W), by: 10) {
        c.addLine(to: CGPoint(x: CGFloat(i), y: H - 5 - 1.6 * CGFloat(sin(Double(i) / 90) + 0.5 * sin(Double(i) / 37))))
    }
    c.addLine(to: CGPoint(x: W, y: H)); c.closePath(); c.setFillColor(rgb(0xD9E6F5)); c.fillPath()
}

// MARK: Ông già Noel

/// Một con tuần lộc phi: `(x, y)` là giữa thân, `g` là pha phi (0…1), `lead` = con đầu mũi đỏ.
func reindeer(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ g: Double, lead: Bool) {
    let fur = rgb(0x8A5A2E), dark = rgb(0x4E2F14), a = CGFloat(sin(tau * g))
    c.setLineCap(.round)
    // Chân: cặp trước và cặp sau duỗi / co ngược pha nhau
    c.setStrokeColor(dark); c.setLineWidth(1.3)
    for (lx, ph) in [(x - 4.5, 1.0), (x - 3, -1.0), (x + 3.5, -1.0), (x + 5, 1.0)] as [(CGFloat, CGFloat)] {
        let sw = a * ph * 2.6
        c.move(to: CGPoint(x: lx, y: y + 1.5)); c.addLine(to: CGPoint(x: lx + sw, y: y + 4.5)); c.addLine(to: CGPoint(x: lx + sw * 1.4 - 0.6, y: y + 6.5))
    }
    c.strokePath()
    // Thân, đuôi, cổ, đầu
    c.setFillColor(fur); c.fillEllipse(in: CGRect(x: x - 7, y: y - 3, width: 14, height: 6))
    c.setFillColor(rgb(0xE9D6B8)); c.fillEllipse(in: CGRect(x: x - 4, y: y, width: 9, height: 2.6))
    c.setFillColor(rgb(0xF2E6D0)); c.fillEllipse(in: CGRect(x: x - 8.6, y: y - 3.2, width: 2.6, height: 2.2))
    c.poly([CGPoint(x: x + 4, y: y - 2.2), CGPoint(x: x + 7.6, y: y - 7.4), CGPoint(x: x + 9.6, y: y - 6.2), CGPoint(x: x + 7, y: y - 0.6)], fur)
    c.setFillColor(fur); c.fillEllipse(in: CGRect(x: x + 6.8, y: y - 9.6, width: 4.6, height: 3.8))
    c.fillEllipse(in: CGRect(x: x + 9.4, y: y - 8.4, width: 3.6, height: 2.4))
    c.dot(x + 9.2, y - 8.3, 0.55, rgb(0x111111))
    c.poly([CGPoint(x: x + 7.4, y: y - 9.2), CGPoint(x: x + 6, y: y - 10.4), CGPoint(x: x + 7.8, y: y - 9.9)], dark)
    // Gạc
    c.setStrokeColor(rgb(0xC9A472)); c.setLineWidth(0.8)
    c.move(to: CGPoint(x: x + 8.4, y: y - 9.4)); c.addLine(to: CGPoint(x: x + 6.6, y: y - 13.4)); c.addLine(to: CGPoint(x: x + 4.6, y: y - 14.6))
    c.move(to: CGPoint(x: x + 7.4, y: y - 11.6)); c.addLine(to: CGPoint(x: x + 9.2, y: y - 13.8))
    c.move(to: CGPoint(x: x + 6.6, y: y - 13.4)); c.addLine(to: CGPoint(x: x + 7.4, y: y - 15.2))
    c.strokePath()
    // Dây cương vàng quanh cổ
    c.setStrokeColor(rgb(0xE8B13A)); c.setLineWidth(0.9)
    c.move(to: CGPoint(x: x + 4.4, y: y - 3)); c.addLine(to: CGPoint(x: x + 6.6, y: y - 0.6)); c.strokePath()
    if lead {
        c.glow(x + 13.1, y - 7.4, 7, rgb(0xFF2A2A, 0.7))
        c.dot(x + 13.1, y - 7.4, 1.1, rgb(0xFF3B3B))
    } else {
        c.dot(x + 13.1, y - 7.4, 0.7, rgb(0x2B1608))
    }
}

/// Xe trượt tuyết chở quà và ông già Noel; `(x, y)` là mép sau, đáy thùng xe.
func sleigh(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ t: Double) {
    let gold = rgb(0xF2C14E), red = rgb(0xC8102E)
    // Bao quà và các hộp quà phía sau
    c.setFillColor(rgb(0x8B5A2B)); c.fillEllipse(in: CGRect(x: x + 1, y: y - 16, width: 11, height: 12))
    c.setFillColor(rgb(0x6E4520)); c.fillEllipse(in: CGRect(x: x + 4.5, y: y - 17.5, width: 4, height: 3))
    for (bx, by, w, h, col, rib) in [(x + 2.0, y - 9.0, 7.0, 6.0, 0x2E9E4F, 0xFFD23F), (x + 9.0, y - 11.0, 6.0, 8.0, 0x3B7BE0, 0xFFFFFF),
                                     (x + 5.0, y - 13.5, 5.0, 4.5, 0xFFD23F, 0xD91E1E)] as [(CGFloat, CGFloat, CGFloat, CGFloat, UInt32, UInt32)] {
        c.setFillColor(rgb(col)); c.fill(CGRect(x: bx, y: by, width: w, height: h))
        c.setFillColor(rgb(rib)); c.fill(CGRect(x: bx + w / 2 - 0.6, y: by, width: 1.2, height: h)); c.fill(CGRect(x: bx, y: by + h / 2 - 0.6, width: w, height: 1.2))
        c.dot(bx + w / 2 - 1, by - 0.4, 0.9, rgb(rib)); c.dot(bx + w / 2 + 1, by - 0.4, 0.9, rgb(rib))
    }
    // Ông già Noel: thân, thắt lưng, đầu, râu, mũ, tay vẫy
    let sx = x + 21
    c.setFillColor(red); c.fillEllipse(in: CGRect(x: sx - 5.5, y: y - 13, width: 11, height: 13))
    c.setFillColor(rgb(0x1A1A1A)); c.fill(CGRect(x: sx - 5.2, y: y - 6.4, width: 10.4, height: 1.6))
    c.setFillColor(gold); c.fill(CGRect(x: sx - 1, y: y - 6.6, width: 2, height: 2))
    let wave = CGFloat(osc(t, 10))
    c.setStrokeColor(red); c.setLineWidth(2.2); c.setLineCap(.round)
    c.move(to: CGPoint(x: sx - 3.5, y: y - 10.5)); c.addLine(to: CGPoint(x: sx - 6.5 - wave, y: y - 16 - wave * 0.6)); c.strokePath()
    c.dot(sx - 6.7 - wave, y - 16.6 - wave * 0.6, 1.3, rgb(0xF4F4F4))
    c.setStrokeColor(red); c.move(to: CGPoint(x: sx + 3.5, y: y - 10)); c.addLine(to: CGPoint(x: sx + 7.5, y: y - 8)); c.strokePath()
    c.dot(sx, y - 16.5, 3.4, rgb(0xF5C9A6))
    c.setFillColor(rgb(0xF7F7F7)); c.fillEllipse(in: CGRect(x: sx - 3.6, y: y - 16, width: 7.2, height: 6.4))
    c.dot(sx + 1.6, y - 16.4, 0.9, rgb(0xE8857A))
    c.dot(sx + 0.4, y - 17.6, 0.5, rgb(0x222222)); c.dot(sx + 2.4, y - 17.6, 0.5, rgb(0x222222))
    c.poly([CGPoint(x: sx - 3.6, y: y - 19), CGPoint(x: sx - 7.6, y: y - 23 + wave * 0.4), CGPoint(x: sx + 3.6, y: y - 19.6)], red)
    c.setFillColor(rgb(0xF7F7F7)); c.fill(CGRect(x: sx - 4, y: y - 20, width: 8, height: 1.8))
    c.dot(sx - 7.8, y - 23 + wave * 0.4, 1.3, rgb(0xF7F7F7))
    // Thùng xe đỏ viền vàng, mũi cong
    let body = CGMutablePath()
    body.move(to: CGPoint(x: x - 1, y: y - 9)); body.addLine(to: CGPoint(x: x + 2, y: y + 3)); body.addLine(to: CGPoint(x: x + 30, y: y + 3))
    body.addQuadCurve(to: CGPoint(x: x + 37, y: y - 5), control: CGPoint(x: x + 37, y: y + 3))
    body.addQuadCurve(to: CGPoint(x: x + 32, y: y - 3), control: CGPoint(x: x + 34, y: y - 7))
    body.addLine(to: CGPoint(x: x + 9, y: y - 3)); body.addLine(to: CGPoint(x: x + 5, y: y - 9)); body.closeSubpath()
    c.addPath(body); c.setFillColor(red); c.fillPath()
    c.addPath(body); c.setStrokeColor(gold); c.setLineWidth(0.9); c.strokePath()
    c.setFillColor(gold); c.fill(CGRect(x: x + 4, y: y - 0.8, width: 24, height: 1))
    // Ván trượt
    c.setStrokeColor(gold); c.setLineWidth(1.1)
    c.move(to: CGPoint(x: x + 5, y: y + 3)); c.addLine(to: CGPoint(x: x + 5, y: y + 6.5))
    c.move(to: CGPoint(x: x + 25, y: y + 3)); c.addLine(to: CGPoint(x: x + 25, y: y + 6.5))
    c.move(to: CGPoint(x: x - 3, y: y + 6.5)); c.addLine(to: CGPoint(x: x + 33, y: y + 6.5))
    c.addQuadCurve(to: CGPoint(x: x + 38, y: y + 1.5), control: CGPoint(x: x + 39, y: y + 6.5))
    c.strokePath()
}

func santa(_ c: CGContext, _ t: Double) {
    snowScene(c, t)
    snowFar.draw(c, t)
    // Bay ngang qua cả dải mỗi vòng lặp, qua trước mặt trăng, nhấp nhô nhẹ
    func pos(_ tt: Double) -> CGPoint {
        let u = tt / loop
        return CGPoint(x: CGFloat(u) * (W + 420) - 260, y: 25 + CGFloat(4 * osc(tt, 3) + 2 * osc(tt, 7, 0.3)))
    }
    let p = pos(t)
    // Vệt bụi sao vàng phía sau xe
    var g = RNG(s: 301)
    for k in 0..<60 {
        let age = Double(k) * 0.035 + g.r(0, 0.03)
        let q = pos(t - age)
        let jx = CGFloat(g.r(-2, 2)), jy = CGFloat(g.r(-3, 6) + age * 10)
        let a = CGFloat(max(0, 1 - age / 2.1)) * CGFloat(0.6 + 0.4 * osc(t, 30, Double(k) / 9))
        c.glow(q.x - 2 + jx, q.y + 4 + jy, 2.6, rgb(0xFFE38A, 0.5 * a))
        c.dot(q.x - 2 + jx, q.y + 4 + jy, CGFloat(g.r(0.35, 0.8)), rgb(0xFFF4C8, a))
    }
    // Dây cương nối xe với ba con tuần lộc
    let deer = [CGPoint(x: p.x + 56, y: p.y - 3), CGPoint(x: p.x + 84, y: p.y - 5), CGPoint(x: p.x + 112, y: p.y - 7)]
    c.setStrokeColor(rgb(0xE8B13A)); c.setLineWidth(0.7)
    for d in deer { c.move(to: CGPoint(x: p.x + 28, y: p.y - 9)); c.addLine(to: CGPoint(x: d.x + 5.5, y: d.y - 1.8)) }
    c.strokePath()
    sleigh(c, p.x, p.y, t)
    for (i, d) in deer.enumerated() {
        let bob = CGFloat(osc(t, 24, Double(i) * 0.18)) * 0.8
        reindeer(c, d.x, d.y + bob, (24 * t / loop + Double(i) * 0.18).truncatingRemainder(dividingBy: 1), lead: i == 2)
    }
    snowNear.draw(c, t)
}

// MARK: Giáng sinh

let xmasSnow = Snow(seed: 31, count: 150, size: 0.5...1.3, speed: 1...3, alpha: 0.5...0.9)

func christmas(_ c: CGContext, _ t: Double) {
    c.vgradient(0x0B2A1E, 0x061A16)
    // Đốm sáng nhoè phía xa
    var g = RNG(s: 41)
    let warm: [UInt32] = [0xFFC15A, 0xFF5A4E, 0x6BE38A, 0xFFE9A8]
    for _ in 0..<40 {
        let x = g.r(0, Double(W)) + 30 * osc(t, 1, g.next()), y = g.r(8, 52), r = g.r(5, 12)
        c.glow(CGFloat(x), CGFloat(y), CGFloat(r), rgb(warm[g.i(0, 3)], CGFloat(0.12 + 0.06 * osc(t, 2, g.next()))))
    }
    xmasSnow.draw(c, t)
    // Dây đèn võng thành từng nhịp
    let span: CGFloat = 155, bulbs: [UInt32] = [0xFF3B3B, 0xFFD23F, 0x3BD16F, 0x4FA8FF, 0xFF8AD8]
    var k = 0
    var x0: CGFloat = -40
    while x0 < W {
        let path = CGMutablePath()
        for i in 0...20 {
            let u = CGFloat(i) / 20, x = x0 + span * u, y = 3 + 13 * 4 * u * (1 - u)
            i == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
        }
        c.addPath(path); c.setStrokeColor(rgb(0x1E3B26)); c.setLineWidth(1); c.strokePath()
        for j in 1..<8 {
            let u = CGFloat(j) / 8, x = x0 + span * u, y = 3 + 13 * 4 * u * (1 - u)
            let col = bulbs[(k + j) % bulbs.count]
            // Nhấp nháy lần lượt theo nhóm
            let on = CGFloat(0.55 + 0.45 * max(0, osc(t, 3, Double((k + j) % 4) / 4)))
            c.glow(x, y + 3.5, 10 * on, rgb(col, 0.45 * on))
            c.setFillColor(rgb(0x2B2B2B)); c.fill(CGRect(x: x - 0.9, y: y, width: 1.8, height: 1.4))
            c.setFillColor(mix(col, 0xFFFFFF, 0.25 * on))
            c.fillEllipse(in: CGRect(x: x - 1.8, y: y + 1.2, width: 3.6, height: 4.6))
        }
        k += 3
        x0 += span
    }
    // Cây thông nhỏ đội sao dưới đáy
    for tx in stride(from: CGFloat(260), to: W, by: 520) {
        for (i, s) in [CGFloat(1), 0.78, 0.56].enumerated() {
            let y = H - 2 - CGFloat(i) * 8
            c.poly([CGPoint(x: tx - 11 * s, y: y), CGPoint(x: tx, y: y - 13 * s), CGPoint(x: tx + 11 * s, y: y)], rgb(0x1F6B3A))
        }
        let tw = CGFloat(0.7 + 0.3 * osc(t, 4, Double(tx)))
        c.glow(tx, H - 31, 8, rgb(0xFFE07A, 0.6 * tw))
        c.dot(tx, H - 31, 1.6, rgb(0xFFF2B0))
        for (dx, dy, col) in [(-5.0, -6.0, 0xFF4040), (4.0, -10.0, 0x4FA8FF), (-2.0, -16.0, 0xFFD23F), (6.0, -4.0, 0xFFD23F)] as [(Double, Double, UInt32)] {
            c.dot(tx + CGFloat(dx), H + CGFloat(dy), 1, rgb(col, tw))
        }
    }
}

// MARK: Halloween

func halloween(_ c: CGContext, _ t: Double) {
    c.vgradient(0x12061F, 0x3B1036)
    c.glow(W * 0.5, H + 30, 700, rgb(0xFF6A1A, 0.18))
    stars(c, t, seed: 5, count: 70, maxY: 30)
    moon(c, 420, 20, 11, 0xFFE3A3)
    // Dơi bay ngang
    var g = RNG(s: 51)
    for _ in 0..<9 {
        let n = Double(g.i(1, 2)), y0 = g.r(8, 30), x0 = g.next(), flapN = Double(g.i(16, 28)), s = g.r(0.7, 1.2)
        let x = CGFloat((x0 + n * t / loop).truncatingRemainder(dividingBy: 1)) * (W + 80) - 40
        let y = CGFloat(y0 + 3 * osc(t, n * 3, x0))
        let flap = CGFloat(osc(t, flapN, x0)) * 4 * CGFloat(s)
        let w = 8 * CGFloat(s)
        c.poly([CGPoint(x: x, y: y), CGPoint(x: x - w * 0.5, y: y - 1 - flap), CGPoint(x: x - w, y: y - flap * 0.6),
                CGPoint(x: x - w * 0.7, y: y + 1), CGPoint(x: x - w * 0.35, y: y + 0.3), CGPoint(x: x, y: y + 2),
                CGPoint(x: x + w * 0.35, y: y + 0.3), CGPoint(x: x + w * 0.7, y: y + 1), CGPoint(x: x + w, y: y - flap * 0.6),
                CGPoint(x: x + w * 0.5, y: y - 1 - flap)], rgb(0x0A0410))
        c.dot(x, y + 0.8, 1.6 * CGFloat(s), rgb(0x0A0410))
    }
    // Mộ và hàng rào
    c.vgradient(0x1A0820, 0x0A030D, from: H - 7, to: H)
    for gx in stride(from: CGFloat(90), to: W, by: 300) {
        c.setFillColor(rgb(0x241530))
        c.addPath(CGPath(roundedRect: CGRect(x: gx, y: H - 15, width: 9, height: 12), cornerWidth: 4, cornerHeight: 4, transform: nil)); c.fillPath()
        c.setFillColor(rgb(0x3A2A48)); c.fill(CGRect(x: gx + 4, y: H - 13, width: 1, height: 5)); c.fill(CGRect(x: gx + 2.5, y: H - 11.5, width: 4, height: 1))
    }
    // Bí ngô phát sáng
    var p = RNG(s: 61)
    var px: CGFloat = 40
    while px < W {
        let s = CGFloat(p.r(0.8, 1.25)), cx = px, cy = H - 9 * s
        let flick = CGFloat(0.8 + 0.12 * osc(t, Double(p.i(7, 11)), p.next()) + 0.08 * osc(t, 23, p.next()))
        c.glow(cx, cy, 26 * s, rgb(0xFF7A1A, 0.28 * flick))
        for (dx, rx) in [(-5.0, 6.5), (5.0, 6.5), (0.0, 7.5)] as [(Double, Double)] {
            c.setFillColor(mix(0xC4500F, 0xF07A1E, dx == 0 ? 1 : 0.4))
            c.fillEllipse(in: CGRect(x: cx + CGFloat(dx) * s - CGFloat(rx) * s, y: cy - 8 * s, width: CGFloat(rx) * 2 * s, height: 16 * s))
        }
        c.setFillColor(rgb(0x3D5A1E)); c.fill(CGRect(x: cx - 1 * s, y: cy - 11 * s, width: 2 * s, height: 4 * s))
        let face = mix(0xFFB300, 0xFFF1A0, flick - 0.7)
        c.poly([CGPoint(x: cx - 6 * s, y: cy - 1 * s), CGPoint(x: cx - 3.5 * s, y: cy - 5 * s), CGPoint(x: cx - 1 * s, y: cy - 1 * s)], face)
        c.poly([CGPoint(x: cx + 1 * s, y: cy - 1 * s), CGPoint(x: cx + 3.5 * s, y: cy - 5 * s), CGPoint(x: cx + 6 * s, y: cy - 1 * s)], face)
        c.poly([CGPoint(x: cx - 7 * s, y: cy + 1.5 * s), CGPoint(x: cx - 4.5 * s, y: cy + 3 * s), CGPoint(x: cx - 3 * s, y: cy + 1.8 * s),
                CGPoint(x: cx - 1.5 * s, y: cy + 3.5 * s), CGPoint(x: cx, y: cy + 2 * s), CGPoint(x: cx + 1.5 * s, y: cy + 3.5 * s),
                CGPoint(x: cx + 3 * s, y: cy + 1.8 * s), CGPoint(x: cx + 4.5 * s, y: cy + 3 * s), CGPoint(x: cx + 7 * s, y: cy + 1.5 * s),
                CGPoint(x: cx + 4 * s, y: cy + 5.5 * s), CGPoint(x: cx - 4 * s, y: cy + 5.5 * s)], face)
        px += CGFloat(p.r(120, 260))
    }
    // Sương mù trôi
    for i in 0..<14 {
        let x = (CGFloat(i) / 14 + CGFloat(t / loop)).truncatingRemainder(dividingBy: 1) * (W + 300) - 150
        c.glow(x, H - 4, 90, rgb(0xB9A3D6, 0.07))
    }
}

// MARK: Hoa anh đào

func petal(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ angle: CGFloat, _ col: CGColor) {
    c.saveGState(); c.translateBy(x: x, y: y); c.rotate(by: angle)
    c.setFillColor(col)
    c.beginPath(); c.move(to: CGPoint(x: 0, y: -r))
    c.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: r * 1.1, y: 0))
    c.addQuadCurve(to: CGPoint(x: 0, y: -r), control: CGPoint(x: -r * 1.1, y: 0))
    c.fillPath(); c.restoreGState()
}

func blossom(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ rot: CGFloat, _ shade: CGFloat) {
    for i in 0..<5 {
        let a = rot + CGFloat(i) * .pi * 2 / 5
        petal(c, x + cos(a) * r * 0.55, y + sin(a) * r * 0.55, r * 0.6, a + .pi / 2, mix(0xFFC7DA, 0xF58DB1, shade))
    }
    c.dot(x, y, r * 0.22, rgb(0xC2386E))
}

func sakura(_ c: CGContext, _ t: Double) {
    c.vgradient(0x6FA4DA, 0xE9A9C4)
    c.glow(W * 0.62, H * 0.2, 520, rgb(0xFFFFFF, 0.22))
    // Tán hoa nhoè phía xa
    var bk = RNG(s: 72)
    for _ in 0..<70 {
        let x = bk.r(0, Double(W)) + 8 * osc(t, 1, bk.next()), y = bk.r(30, 66)
        c.glow(CGFloat(x), CGFloat(y), CGFloat(bk.r(14, 30)), mix(0xFFC2D6, 0xF48FB5, CGFloat(bk.next()), 0.45))
    }
    // Cành từ hai mép và giữa, nở kín hoa
    func branch(_ pts: [CGPoint], _ width: CGFloat) {
        let p = CGMutablePath(); p.move(to: pts[0])
        for i in stride(from: 1, to: pts.count - 1, by: 2) { p.addQuadCurve(to: pts[i + 1], control: pts[i]) }
        c.addPath(p); c.setStrokeColor(rgb(0x4A2A26)); c.setLineWidth(width); c.setLineCap(.round); c.strokePath()
    }
    var g = RNG(s: 71)
    let branches: [[CGPoint]] = [
        [CGPoint(x: -10, y: 4), CGPoint(x: 120, y: 30), CGPoint(x: 260, y: 14), CGPoint(x: 360, y: 2), CGPoint(x: 470, y: 22)],
        [CGPoint(x: 700, y: -4), CGPoint(x: 760, y: 22), CGPoint(x: 900, y: 18), CGPoint(x: 1000, y: 14), CGPoint(x: 1080, y: 34)],
        [CGPoint(x: 1380, y: -4), CGPoint(x: 1450, y: 26), CGPoint(x: 1560, y: 12), CGPoint(x: 1650, y: 0), CGPoint(x: 1760, y: 18)],
        [CGPoint(x: W + 10, y: 10), CGPoint(x: 2060, y: 34), CGPoint(x: 1960, y: 22), CGPoint(x: 1880, y: 14), CGPoint(x: 1800, y: 38)],
    ]
    for b in branches {
        branch(b, 3.2)
        // Hoa bám dọc cành
        for i in stride(from: 0, to: b.count - 1, by: 2) {
            let p0 = b[i], p1 = b[i + 1], p2 = b[i + 2]
            for _ in 0..<55 {
                let u = CGFloat(g.next())
                let x = (1 - u) * (1 - u) * p0.x + 2 * u * (1 - u) * p1.x + u * u * p2.x + CGFloat(g.r(-10, 10))
                let y = (1 - u) * (1 - u) * p0.y + 2 * u * (1 - u) * p1.y + u * u * p2.y + CGFloat(g.r(-9, 9))
                let sway = CGFloat(osc(t, 1, Double(x) / 600)) * 0.8
                blossom(c, x + sway, y, CGFloat(g.r(3.6, 6.2)), CGFloat(g.r(0, 6.28)), CGFloat(g.next()))
            }
        }
    }
    // Cánh hoa rơi, xoay và trôi theo gió
    var f = RNG(s: 81)
    for _ in 0..<260 {
        let x0 = f.r(0, Double(W)), y0 = f.next(), k = Double(f.i(1, 3)), drift = f.r(30, 90)
        let y = (y0 + k * t / loop).truncatingRemainder(dividingBy: 1) * (Double(H) + 10) - 5
        let x = (x0 + drift * (y + 5) / Double(H) + 6 * osc(t, k * 2, f.next())).truncatingRemainder(dividingBy: Double(W))
        let spin = CGFloat(tau * (k * 2 * t / loop + f.next()))
        petal(c, CGFloat(x), CGFloat(y), CGFloat(f.r(1.6, 3.0)), spin, mix(0xFFD1E0, 0xF48FB5, CGFloat(f.next()), 0.92))
    }
}

// MARK: Pháo hoa Tết

func fireworks(_ c: CGContext, _ t: Double) {
    c.vgradient(0x04040E, 0x1B0D24)
    stars(c, t, seed: 9, count: 60, maxY: 45)
    // Lịch nổ: mỗi phát có thời điểm, vị trí, màu; tuổi tính vòng quanh để nối liền vòng lặp
    var g = RNG(s: 91)
    let palette: [[UInt32]] = [[0xFF2E2E, 0xFFD23F], [0xFFD23F, 0xFFF4C2], [0xFF4D6D, 0xFFB3C1], [0xFF7A1A, 0xFFD23F], [0x7CF2FF, 0xFFFFFF], [0xC06BFF, 0xFFD6FF]]
    for i in 0..<56 {
        let t0 = Double(i) / 56 * loop + g.r(-0.1, 0.1)
        let x = CGFloat(g.r(40, Double(W) - 40)), y = CGFloat(g.r(14, 30)), cols = palette[g.i(0, palette.count - 1)]
        let n = g.i(36, 56), speed = g.r(20, 32), seed = g.s
        var age = (t - t0).truncatingRemainder(dividingBy: loop); if age < 0 { age += loop }
        // Đường bay lên trước khi nổ
        let rise = 0.55
        let ageR = age > loop - rise ? age - loop : age   // đang bay lên ở cuối vòng trước
        if ageR < 0 {
            let u = CGFloat(1 + ageR / rise)
            let yy = H + (y - H) * u
            c.glow(x, yy, 4, rgb(0xFFE6A0, 0.5)); c.dot(x, yy, 0.8, rgb(0xFFF6D5))
            continue
        }
        guard age < 2.2 else { continue }
        if age < 0.35 { c.glow(x, y, CGFloat(40 * (1 - age / 0.35)), rgb(cols[1], 0.45)) }
        c.glow(x, y, 34, rgb(cols[0], CGFloat(0.12 * max(0, 1 - age / 1.5))))
        var pg = RNG(s: seed)
        for j in 0..<n {
            let a = Double(j) / Double(n) * tau + pg.r(-0.15, 0.15), v = speed * (j % 3 == 0 ? pg.r(0.3, 0.6) : pg.r(0.7, 1.05))
            let fade = max(0, 1 - age / 2.0)
            for trail in 0..<6 {
                let ta = max(0, age - Double(trail) * 0.05)
                let d = v * (1 - exp(-3 * ta))
                let px = x + CGFloat(cos(a) * d), py = y + CGFloat(sin(a) * d * 0.85 + 6 * ta * ta)
                let alpha = CGFloat(fade * (1 - Double(trail) * 0.16) * (0.75 + 0.25 * osc(t, 40, Double(j) / 7)))
                let col = mix(cols[1], cols[0], CGFloat(min(1, age * 1.4)), alpha)
                if trail == 0 { c.glow(px, py, 4, col.copy(alpha: alpha * 0.55)!) }
                c.dot(px, py, trail == 0 ? 1.1 : 0.7, col)
            }
        }
    }
    // Phố đêm dưới đáy, cửa sổ sáng ấm
    var b = RNG(s: 93)
    var bx: CGFloat = 0
    while bx < W {
        let bw = CGFloat(b.r(14, 34)), bh = CGFloat(b.r(5, 14))
        c.setFillColor(rgb(0x0A0814)); c.fill(CGRect(x: bx, y: H - bh, width: bw, height: bh))
        for wx in stride(from: bx + 3, to: bx + bw - 3, by: 4) where b.next() < 0.35 {
            c.setFillColor(rgb(0xFFC766, 0.7)); c.fill(CGRect(x: wx, y: H - bh + 3, width: 1.5, height: 1.5))
        }
        bx += bw + CGFloat(b.r(0, 4))
    }
    // Đèn lồng đỏ treo hai bên, đung đưa
    for (i, lx) in [CGFloat(70), 520, 1080, 1640, 2100].enumerated() {
        let sw = CGFloat(osc(t, 2, Double(i) / 5)) * 2
        c.setStrokeColor(rgb(0x6B4A1E)); c.setLineWidth(0.6)
        c.move(to: CGPoint(x: lx, y: 0)); c.addLine(to: CGPoint(x: lx + sw, y: 6)); c.strokePath()
        c.glow(lx + sw, 12, 16, rgb(0xFF3020, 0.35))
        c.setFillColor(rgb(0xD91E1E)); c.fillEllipse(in: CGRect(x: lx + sw - 6, y: 6, width: 12, height: 12))
        c.setFillColor(rgb(0xFF6A3D, 0.6)); c.fillEllipse(in: CGRect(x: lx + sw - 3, y: 6.5, width: 6, height: 11))
        c.setFillColor(rgb(0xF2C14E)); c.fill(CGRect(x: lx + sw - 3.5, y: 5, width: 7, height: 1.6)); c.fill(CGRect(x: lx + sw - 3.5, y: 17.4, width: 7, height: 1.6))
        c.setStrokeColor(rgb(0xF2C14E)); c.setLineWidth(0.6)
        for k in 0..<3 { c.move(to: CGPoint(x: lx + sw - 1.5 + CGFloat(k) * 1.5, y: 19)); c.addLine(to: CGPoint(x: lx + sw - 1.5 + CGFloat(k) * 1.5 + sw * 0.3, y: 25)) }
        c.strokePath()
    }
}

// MARK: Sóng biển

func waves(_ c: CGContext, _ t: Double) {
    c.vgradient(0x7EC8E8, 0xBFE6F2, from: 0, to: 14)
    c.glow(1500, 4, 220, rgb(0xFFF6D8, 0.5))
    let layers: [(base: CGFloat, amp: CGFloat, len: Double, n: Double, top: UInt32, bottom: UInt32)] = [
        (12, 1.6, 140, 1, 0x3F8FC2, 0x2C79AC),
        (20, 2.6, 210, 2, 0x2A78AE, 0x1C5F90),
        (30, 3.6, 300, 2, 0x1D6596, 0x134B75),
        (41, 4.6, 380, 3, 0x145482, 0x0C3A60),
        (52, 4.2, 460, 3, 0x0D4670, 0x082E4E),
    ]
    for (li, L) in layers.enumerated() {
        func y(_ x: Double) -> CGFloat {
            let ph = L.n * t / loop
            return L.base + L.amp * CGFloat(sin(tau * (x / L.len - ph)) + 0.35 * sin(tau * (x / (L.len * 0.43) + ph * 2 + Double(li) * 0.3)))
        }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: H))
        for i in stride(from: 0, through: Int(W), by: 4) { path.addLine(to: CGPoint(x: CGFloat(i), y: y(Double(i)))) }
        path.addLine(to: CGPoint(x: W, y: H)); path.closeSubpath()
        c.saveGState(); c.addPath(path); c.clip()
        c.vgradient(L.top, L.bottom, from: L.base - L.amp * 1.4, to: H)
        c.restoreGState()
        // Bọt trắng trên đỉnh sóng
        let crest = CGMutablePath()
        for i in stride(from: 0, through: Int(W), by: 4) {
            let p = CGPoint(x: CGFloat(i), y: y(Double(i)))
            i == 0 ? crest.move(to: p) : crest.addLine(to: p)
        }
        c.addPath(crest); c.setStrokeColor(rgb(0xE8F7FF, 0.55 - CGFloat(li) * 0.05)); c.setLineWidth(1.1); c.strokePath()
        var g = RNG(s: UInt64(100 + li))
        for _ in 0..<70 {
            let x = g.r(0, Double(W)), up = y(x)
            let tw = CGFloat(max(0, osc(t, Double(g.i(2, 5)), g.next())))
            c.dot(CGFloat(x), up + 0.6, CGFloat(g.r(0.5, 1.2)), rgb(0xFFFFFF, 0.8 * tw))
        }
    }
    // Ánh nắng lấp lánh trên mặt nước
    var s = RNG(s: 7)
    for _ in 0..<90 {
        let x = s.r(1300, 1720), yy = s.r(16, 40)
        let tw = CGFloat(max(0, osc(t, Double(s.i(3, 7)), s.next())))
        c.glow(CGFloat(x), CGFloat(yy), 3, rgb(0xFFF8E0, 0.7 * tw))
    }
}

// MARK: Xuất khung hình

let themes: [String: (CGContext, Double) -> Void] = [
    "snow-night": snowNight, "santa": santa, "christmas": christmas, "halloween": halloween,
    "sakura": sakura, "fireworks-tet": fireworks, "waves": waves,
]
guard CommandLine.arguments.count > 1, let draw = themes[CommandLine.arguments[1]] else {
    FileHandle.standardError.write("Cần tên nền: \(themes.keys.sorted().joined(separator: ", "))\n".data(using: .utf8)!)
    exit(1)
}
let pw = Int(W * S), ph = Int(H * S)
var buf = [UInt8](repeating: 0, count: pw * ph * 4)
let only = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) : nil   // chỉ xuất 1 khung (xem thử)
for f in 0..<frames where only == nil || only == f {
    buf.withUnsafeMutableBytes { raw in
        let ctx = CGContext(data: raw.baseAddress, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: pw * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(ph)); ctx.scaleBy(x: S, y: -S)   // gốc trên trái, đơn vị = điểm Touch Bar
        ctx.setFillColor(rgb(0x000000)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        draw(ctx, Double(f) / fps)
    }
    FileHandle.standardOutput.write(Data(buf))
}
