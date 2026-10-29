import SwiftUI

/// Các kiểu hiển thị trên Touch Bar. Thêm chế độ mới: thêm một case ở đây,
/// một tên hiển thị và một view trong LyricsBarView.
enum DisplayMode: String, CaseIterable {
    case lyrics, code, clock, claude, focus

    var title: String {
        switch self {
        case .lyrics: "Lời bài hát"
        case .code: "Code"
        case .clock: "Đồng hồ"
        case .claude: "Claude"
        case .focus: "Tập trung"
        }
    }

    var icon: String {
        switch self {
        case .lyrics: "music.note"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .clock: "clock"
        case .claude: "sparkles"
        case .focus: "timer"
        }
    }
}

/// Chế độ đồng hồ: giờ lớn, ngày tháng tiếng Việt, vạch giây chạy êm.
struct ClockLane: View {
    @ObservedObject var ui: BarUI

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.dateFormat = "EEEE, d 'tháng' M"
        return f
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: Bar.frame, paused: !ui.active)) { ctx in
            // Vẽ cả giờ và ngày trong Canvas: trên Touch Bar thật, Text bị đo hẹp lại và cắt thành "08:…"
            Canvas { g, size in draw(g, size, ctx.date) }
                .padding(.trailing, 6)
        }
    }

    private func draw(_ g: GraphicsContext, _ size: CGSize, _ d: Date) {
        var g = g
        g.readable()
        let c = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: d)
        let sec = Double(c.second ?? 0) + Double(c.nanosecond ?? 0) / 1e9
        let midY = (size.height / 2).rounded()
        let limit = CGSize(width: CGFloat.infinity, height: size.height)

        let time = g.resolve(Text(String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0))
            .font(.system(size: 19, weight: .semibold, design: .rounded)).monospacedDigit()
            .foregroundColor(.white))
        g.draw(time, at: CGPoint(x: Bar.textInset, y: midY), anchor: .leading)
        var x = Bar.textInset + time.measure(in: limit).width.rounded() + 14

        let day = g.resolve(Text(Self.dayFormat.string(from: d).capitalized(with: Locale(identifier: "vi_VN")))
            .font(.system(size: 13, weight: .medium)).foregroundColor(Bar.subtle))
        g.draw(day, at: CGPoint(x: x, y: midY), anchor: .leading)
        x += day.measure(in: limit).width.rounded() + 14

        // Vạch giây: 60 chấm nhỏ, chấm đang tới sáng dần
        guard Settings.shared.clockSeconds, size.width - x > 120 else { return }
        let n = 60, gap: CGFloat = 2
        let w = (size.width - x - gap * CGFloat(n - 1)) / CGFloat(n)
        for i in 0..<n {
            let lit = min(1, max(0, sec - Double(i)))
            let h: CGFloat = i % 5 == 0 ? 10 : 6
            let r = CGRect(x: x + CGFloat(i) * (w + gap), y: midY - h / 2, width: w, height: h)
            g.fill(Path(roundedRect: r, cornerRadius: 1), with: .color(Color(white: 0.18 + 0.72 * lit)))
        }
    }
}

/// Màn chờ của một chế độ chưa có nội dung (vuốt tới khi chưa nghe nhạc / chưa gõ code).
struct EmptyMode: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        // Vẽ bằng Canvas: Text thường bị Touch Bar đo hẹp và cắt chữ
        Canvas { g, size in
            var g = g
            g.readable()
            let midY = (size.height / 2).rounded()
            let limit = CGSize(width: CGFloat.infinity, height: size.height)
            var x: CGFloat = 4
            for (t, gap) in [(Text(Image(systemName: icon)).font(.system(size: 14, weight: .semibold)).foregroundColor(Bar.subtle), 10.0),
                             (Text(title).font(.system(size: 14, weight: .semibold)).foregroundColor(.white), 12.0),
                             (Text(detail).font(.system(size: 12.5)).foregroundColor(Bar.subtle), 0.0)] {
                let r = g.resolve(t)
                g.draw(r, at: CGPoint(x: x, y: midY), anchor: .leading)
                x += r.measure(in: limit).width.rounded() + gap
            }
        }
    }
}

/// Tên chế độ hiện thoáng qua khi vuốt đổi kiểu hiển thị.
struct ModeToast: View {
    let mode: DisplayMode

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: mode.icon).font(.system(size: 11, weight: .semibold))
            Text(mode.title).font(.system(size: 12.5, weight: .semibold))
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 10)
        .frame(height: 22)
        .background(Capsule().fill(Color.white))
    }
}
