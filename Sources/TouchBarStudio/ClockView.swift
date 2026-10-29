import SwiftUI

/// Các kiểu hiển thị trên Touch Bar. Thêm chế độ mới: thêm một case ở đây,
/// một tên hiển thị và một view trong LyricsBarView.
enum DisplayMode: String, CaseIterable {
    case lyrics, code, clock

    var title: String {
        switch self {
        case .lyrics: "Lời bài hát"
        case .code: "Code"
        case .clock: "Đồng hồ"
        }
    }

    var icon: String {
        switch self {
        case .lyrics: "music.note"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .clock: "clock"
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
            let d = ctx.date
            let c = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: d)
            let sec = Double(c.second ?? 0) + Double(c.nanosecond ?? 0) / 1e9
            HStack(spacing: 14) {
                Text(String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0))
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text(Self.dayFormat.string(from: d).capitalized(with: Locale(identifier: "vi_VN")))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(white: 0.55))
                // Vạch giây: 60 chấm nhỏ, chấm đang tới sáng dần
                Canvas { g, size in
                    let n = 60, gap: CGFloat = 2
                    let w = (size.width - gap * CGFloat(n - 1)) / CGFloat(n)
                    for i in 0..<n {
                        let lit = min(1, max(0, sec - Double(i)))
                        let h: CGFloat = i % 5 == 0 ? 10 : 6
                        let r = CGRect(x: CGFloat(i) * (w + gap), y: (size.height - h) / 2, width: w, height: h)
                        g.fill(Path(roundedRect: r, cornerRadius: 1), with: .color(Color(white: 0.18 + 0.72 * lit)))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: Bar.height)
            }
            .padding(.trailing, 6)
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
