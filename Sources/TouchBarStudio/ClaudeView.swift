import SwiftUI

/// Màu cam của Claude (dùng cho biểu tượng xoay, vệt sáng).
enum Mochi {
    static let orange = Color(red: 0.96, green: 0.56, blue: 0.40)
}

/// Chế độ Claude: Mochi chạy khi Claude đang trả lời, nhảy mừng khi xong, ngồi chờ khi rảnh.
struct ClaudeLane: View {
    @ObservedObject var claude: ClaudeWatcher
    @ObservedObject var ui: BarUI

    /// Ký tự xoay giống Claude Code.
    private static let spinner = ["·", "✢", "✳", "✶", "✻", "✽", "✻", "✶", "✳", "✢"]

    var body: some View {
        TimelineView(.animation(minimumInterval: Bar.frame, paused: !ui.active)) { ctx in
            Canvas { g, size in draw(g, size, ctx.date) }
        }
    }

    private func draw(_ base: GraphicsContext, _ size: CGSize, _ now: Date) {
        // Chữ có bóng cho dễ đọc; Mochi vẽ ở `base` không bóng để pixel sắc nét
        var g = base
        g.readable()
        let t = now.timeIntervalSinceReferenceDate
        let midY = (size.height / 2).rounded()
        let limit = CGSize(width: CGFloat.infinity, height: size.height)

        // Bên trái: biểu tượng xoay + trạng thái
        let thinking = claude.state == .thinking, done = claude.state == .done
        let icon = thinking ? Self.spinner[Int(t * 8) % Self.spinner.count] : (done ? "✻" : "✻")
        let iconText = g.resolve(Text(icon).font(.system(size: 17, weight: .bold)).foregroundColor(thinking || done ? Mochi.orange : Bar.subtle))
        g.draw(iconText, at: CGPoint(x: 10, y: midY), anchor: .center)
        var x: CGFloat = 26

        let elapsed = Self.fmt(claude.elapsed(at: now))
        let (main, detail): (String, String) = {
            if thinking { return ("Claude đang suy nghĩ" + String(repeating: ".", count: Int(t * 2.5) % 4), elapsed) }
            if done { return ("Xong rồi!", elapsed) }
            return claude.running ? ("Claude đang chờ câu hỏi", "") : ("Mở Claude và gửi câu hỏi", "")
        }()
        let mainText = g.resolve(Text(main).font(.system(size: 14, weight: .semibold)).foregroundColor(.white))
        g.draw(mainText, at: CGPoint(x: x, y: midY), anchor: .leading)
        // Chừa chỗ cố định cho dấu chấm chạy để chữ phía sau không nhảy
        x += max(mainText.measure(in: limit).width, thinking ? 170 : 0).rounded() + 10
        if !detail.isEmpty {
            let d = g.resolve(Text(detail).font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundColor(Bar.subtle))
            g.draw(d, at: CGPoint(x: x, y: midY), anchor: .leading)
            x += d.measure(in: limit).width.rounded() + 16
        }

        // Bên phải: sân chạy của Mochi
        let px: CGFloat = 2.6
        let w = CGFloat(Mascot.cols) * px
        let left = x + 8, right = size.width - w - 6
        guard right > left else { return }
        let groundY = size.height - CGFloat(Mascot.rows) * px - 1
        let mascot = Settings.shared.mascot
        let blink = (t.truncatingRemainder(dividingBy: 3.4)) < 0.12

        if thinking {
            // Chạy qua lại, chân so le, nhún theo bước; vệt tia sáng phía sau
            let speed: CGFloat = 70, span = right - left
            func pos(_ tt: Double) -> (CGFloat, Bool) {
                let d = CGFloat(tt) * speed
                let m = d.truncatingRemainder(dividingBy: span * 2)
                return m < span ? (left + m, false) : (left + span * 2 - m, true)
            }
            for k in 1...5 {
                let (tx, _) = pos(t - Double(k) * 0.11)
                let spark = g.resolve(Text("✻").font(.system(size: 9 - CGFloat(k), weight: .bold))
                    .foregroundColor(Mochi.orange.opacity(0.9 - Double(k) * 0.16)))
                g.draw(spark, at: CGPoint(x: tx + w / 2, y: midY + CGFloat(sin(t * 9 + Double(k))) * 4), anchor: .center)
            }
            let (mx, back) = pos(t)
            let step = Int(t * 7) % 2 == 0
            MascotRenderer.draw(base, id: mascot, at: CGPoint(x: mx.rounded(), y: groundY - (step ? px : 0)), px: px,
                       pose: step ? .walkA : .walkB, blink: blink, flip: back)
        } else if done {
            // Nhảy hai lần ở giữa sân, pháo sáng toả ra
            let since = now.timeIntervalSince(claude.finishedAt ?? now)
            let cx = (left + right) / 2
            let hop = since < 1.2 ? CGFloat(abs(sin(since / 0.6 * .pi))) * 6 : 0
            for i in 0..<10 {
                let a = Double(i) / 10 * 2 * .pi + 0.3
                let r = CGFloat(min(1, since / 0.9)) * 22
                let op = max(0, 1 - since / 1.6)
                let c: Color = [Mochi.orange, .white, Color(red: 1, green: 0.85, blue: 0.4)][i % 3]
                let s = g.resolve(Text("✦").font(.system(size: 8, weight: .bold)).foregroundColor(c.opacity(op)))
                g.draw(s, at: CGPoint(x: cx + w / 2 + CGFloat(cos(a)) * r, y: midY + CGFloat(sin(a)) * r * 0.5), anchor: .center)
            }
            MascotRenderer.draw(base, id: mascot, at: CGPoint(x: cx.rounded(), y: groundY - hop.rounded()), px: px, pose: .happy, blink: false, flip: false)
        } else {
            // Ngồi chờ: thở nhẹ, chớp mắt, thỉnh thoảng nhún một cái
            let phase = t.truncatingRemainder(dividingBy: 6)
            let hop = phase < 0.4 ? CGFloat(sin(phase / 0.4 * .pi)) * 4 : 0
            MascotRenderer.draw(base, id: mascot, at: CGPoint(x: left.rounded(), y: groundY - hop.rounded()), px: px, pose: .stand, blink: blink, flip: false)
        }
    }

    static func fmt(_ s: TimeInterval) -> String {
        let v = max(0, Int(s))
        return "\(v / 60):" + String(format: "%02d", v % 60)
    }
}
