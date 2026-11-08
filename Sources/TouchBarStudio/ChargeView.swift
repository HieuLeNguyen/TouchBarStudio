import SwiftUI

/// Hiệu ứng cắm / rút sạc: phủ lên cả thanh vài giây rồi trả lại chế độ đang hiện.
/// Cắm: vệt sáng quét qua, pin đầy dần tới mức thật, tia sét bật lên, dòng điện chạy từ phích cắm về pin.
/// Rút: phích cắm trượt ra, dây tắt dần, pin hiện mức còn lại (vàng / đỏ khi yếu).
struct ChargeOverlay: View {
    /// Thời gian hiện trên thanh (giây).
    static let duration: Double = 3.4
    static let green = Color(red: 0.33, green: 0.89, blue: 0.45)

    let event: ChargeEvent
    @ObservedObject var ui: BarUI

    var body: some View {
        TimelineView(.animation(minimumInterval: Bar.frame, paused: !ui.active)) { ctx in
            Canvas { g, size in draw(g, size, max(0, ctx.date.timeIntervalSince(event.at))) }
        }
        .allowsHitTesting(false)
    }

    private var tint: Color {
        if event.plugged { return Self.green }
        if event.percent <= 10 { return Color(red: 1, green: 0.33, blue: 0.3) }
        if event.percent <= 20 { return Color(red: 1, green: 0.67, blue: 0.22) }
        return Color(white: 0.92)
    }

    private var title: String {
        if event.plugged { return event.percent >= 100 ? "Pin đầy" : "Đang sạc" }
        return "Đã rút sạc"
    }

    private var detail: String {
        if event.plugged { return event.percent >= 100 ? "Rút sạc được rồi" : "Đã nối nguồn điện" }
        return event.percent <= 20 ? "Pin yếu, nên cắm sạc sớm" : "Đang dùng pin"
    }

    private func ease(_ x: Double) -> Double { let u = min(1, max(0, x)); return 1 - pow(1 - u, 3) }

    private func draw(_ base: GraphicsContext, _ size: CGSize, _ t: Double) {
        var g = base
        let midY = (size.height / 2).rounded()
        let full = Path(CGRect(origin: .zero, size: size))
        // Nền tối che chế độ bên dưới cho hiệu ứng nổi rõ
        g.fill(full, with: .color(.black))

        // Vệt sáng quét ngang: cắm thì trái → phải, rút thì phải → trái
        if t < 0.75 {
            let band: CGFloat = 280
            let p = CGFloat(ease(t / 0.75))
            let travel = size.width + band * 2
            let cx = event.plugged ? -band + travel * p : size.width + band - travel * p
            let a = 0.34 * (1 - t / 0.75 * 0.6)
            g.fill(full, with: .linearGradient(
                Gradient(stops: [.init(color: .clear, location: 0), .init(color: tint.opacity(a), location: 0.5), .init(color: .clear, location: 1)]),
                startPoint: CGPoint(x: cx - band / 2, y: 0), endPoint: CGPoint(x: cx + band / 2, y: 0)))
        }

        // Pin
        let body = CGRect(x: 14, y: midY - 7.5, width: 31, height: 15)
        if event.plugged {
            let pulse = 0.22 + 0.12 * sin(t * 5)
            g.fill(Path(body.insetBy(dx: -14, dy: -8)), with: .radialGradient(
                Gradient(colors: [tint.opacity(pulse), .clear]), center: CGPoint(x: body.midX, y: body.midY), startRadius: 0, endRadius: 28))
        }
        g.stroke(Path(roundedRect: body, cornerRadius: 4, style: .continuous), with: .color(.white.opacity(0.85)), lineWidth: 1.3)
        g.fill(Path(roundedRect: CGRect(x: body.maxX + 1.5, y: midY - 3.5, width: 2.5, height: 7), cornerRadius: 1.2),
               with: .color(.white.opacity(0.6)))
        let level = Double(event.percent) / 100 * (event.plugged ? ease(t / 0.9) : 1)
        let inner = body.insetBy(dx: 2.5, dy: 2.5)
        if level > 0 {
            let w = max(2, inner.width * CGFloat(level))
            g.fill(Path(roundedRect: CGRect(x: inner.minX, y: inner.minY, width: w, height: inner.height), cornerRadius: 2), with: .color(tint))
        }
        // Tia sét bật lên giữa pin (phóng quá tay một chút rồi thu về)
        if event.plugged {
            let u = (t - 0.12) / 0.32
            let pop: CGFloat = u <= 0 ? 0 : u >= 1 ? 1 : (u < 0.6 ? CGFloat(u / 0.6) * 1.3 : 1.3 - 0.3 * CGFloat((u - 0.6) / 0.4))
            if pop > 0 {
                var b = g
                b.translateBy(x: body.midX, y: midY)
                b.scaleBy(x: pop, y: pop)
                b.stroke(Self.bolt, with: .color(.black), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                b.fill(Self.bolt, with: .color(.white))
            }
        }

        // Chữ: trạng thái, mức pin, ghi chú
        var x = body.maxX + 16
        x += g.drawText(title, BarFont(size: 14, weight: .semibold), .white, at: CGPoint(x: x, y: midY)).rounded() + 8
        x += g.drawText("\(event.percent)%", BarFont(size: 14, weight: .semibold, monoDigits: true), tint, at: CGPoint(x: x, y: midY)).rounded() + 12
        x += g.drawText(detail, BarFont(size: 12.5, weight: .medium), Bar.subtle, at: CGPoint(x: x, y: midY)).rounded()

        // Dây sạc: từ chữ tới phích cắm ở mép phải
        let plugX = size.width - 22
        let left = x + 22, right = plugX - 14
        guard right - left > 80 else { return }
        let plug = g.resolve(Text(Image(systemName: "powerplug.fill")).font(.system(size: 13, weight: .semibold)).foregroundColor(.white))
        if event.plugged {
            let a = min(1, t / 0.3)
            g.fill(Path(roundedRect: CGRect(x: left, y: midY - 0.5, width: right - left, height: 1), cornerRadius: 0.5),
                   with: .color(tint.opacity(0.28 * a)))
            // Ba luồng điện chạy về phía pin, mờ ở hai đầu dây
            if t > 0.25 {
                for k in 0..<3 {
                    let phase = ((t - 0.25) * 1.1 + Double(k) / 3).truncatingRemainder(dividingBy: 1)
                    let head = right - (right - left) * CGFloat(phase)
                    let op = sin(phase * .pi)
                    let tail: CGFloat = 90
                    g.fill(Path(roundedRect: CGRect(x: head, y: midY - 1, width: min(tail, right - head), height: 2), cornerRadius: 1),
                           with: .linearGradient(Gradient(colors: [tint.opacity(op), .clear]),
                                                 startPoint: CGPoint(x: head, y: 0), endPoint: CGPoint(x: head + tail, y: 0)))
                    g.fill(Path(ellipseIn: CGRect(x: head - 2, y: midY - 2, width: 4, height: 4)), with: .color(.white.opacity(op)))
                }
            }
            var p = g
            p.opacity = a
            p.draw(plug, at: CGPoint(x: plugX, y: midY), anchor: .center)
        } else {
            // Rút: dây tắt dần, phích cắm trượt ra phải và mờ đi
            let fade = max(0, 1 - t / 0.6)
            if fade > 0 {
                g.fill(Path(roundedRect: CGRect(x: left, y: midY - 0.5, width: right - left, height: 1), cornerRadius: 0.5),
                       with: .color(.white.opacity(0.25 * fade)))
                var p = g
                p.opacity = fade
                p.draw(plug, at: CGPoint(x: plugX + 16 * CGFloat(ease(t / 0.6)), y: midY), anchor: .center)
            }
        }
    }

    /// Tia sét, tâm (0, 0), cao ~14 điểm.
    private static let bolt: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 1.6, y: -7))
        p.addLine(to: CGPoint(x: -4.2, y: 1.2))
        p.addLine(to: CGPoint(x: -0.4, y: 1.2))
        p.addLine(to: CGPoint(x: -1.6, y: 7))
        p.addLine(to: CGPoint(x: 4.2, y: -1.2))
        p.addLine(to: CGPoint(x: 0.4, y: -1.2))
        p.closeSubpath()
        return p
    }()
}
