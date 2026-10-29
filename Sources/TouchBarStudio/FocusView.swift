import AppKit
import SwiftUI

/// Đồng hồ Pomodoro thuần (không giao diện) để kiểm thử: tập trung → nghỉ ngắn → … → nghỉ dài.
struct FocusClock: Equatable {
    enum Phase: String { case idle, work, shortBreak, longBreak }

    var work: TimeInterval = 25 * 60
    var shortBreak: TimeInterval = 5 * 60
    var longBreak: TimeInterval = 15 * 60
    /// Số lượt tập trung trước một lần nghỉ dài.
    var rounds = 4

    private(set) var phase = Phase.idle
    /// Lượt tập trung thứ mấy (1...rounds) của vòng hiện tại.
    private(set) var round = 1
    private(set) var endsAt: Date?
    /// Đang tạm dừng: số giây còn lại lúc dừng.
    private(set) var pausedRemaining: TimeInterval?

    var running: Bool { phase != .idle }
    var paused: Bool { pausedRemaining != nil }

    func length(_ p: Phase) -> TimeInterval {
        switch p {
        case .idle: 0
        case .work: work
        case .shortBreak: shortBreak
        case .longBreak: longBreak
        }
    }

    func remaining(at now: Date) -> TimeInterval {
        if let p = pausedRemaining { return p }
        guard let e = endsAt else { return 0 }
        return max(0, e.timeIntervalSince(now))
    }

    /// 0...1 đã qua của giai đoạn hiện tại.
    func progress(at now: Date) -> Double {
        let len = length(phase)
        return len > 0 ? min(1, max(0, 1 - remaining(at: now) / len)) : 0
    }

    mutating func start(at now: Date) {
        phase = .work
        round = 1
        endsAt = now.addingTimeInterval(work)
        pausedRemaining = nil
    }

    mutating func togglePause(at now: Date) {
        guard running else { start(at: now); return }
        if let p = pausedRemaining {
            endsAt = now.addingTimeInterval(p)
            pausedRemaining = nil
        } else {
            pausedRemaining = remaining(at: now)
        }
    }

    mutating func stop() {
        phase = .idle
        round = 1
        endsAt = nil
        pausedRemaining = nil
    }

    /// Sang giai đoạn kế tiếp ngay (bỏ qua phần còn lại).
    mutating func skip(at now: Date) {
        guard running else { return }
        switch phase {
        case .work:
            phase = round >= rounds ? .longBreak : .shortBreak
        case .shortBreak:
            phase = .work
            round += 1
        case .longBreak, .idle:
            phase = .work
            round = 1
        }
        pausedRemaining = nil
        endsAt = now.addingTimeInterval(length(phase))
    }

    /// Gọi định kỳ: hết giờ thì tự sang giai đoạn kế, trả về giai đoạn vừa bắt đầu (nil nếu không đổi).
    mutating func tick(at now: Date) -> Phase? {
        guard running, !paused, let e = endsAt, now >= e else { return nil }
        // Tính từ lúc hết giờ (không phải lúc gọi) để không trôi giờ khi máy ngủ một chút
        skip(at: e)
        return phase
    }
}

/// Bộ đếm Pomodoro của app: đọc độ dài từ cài đặt, kêu chuông khi đổi giai đoạn.
@MainActor
final class FocusTimer: ObservableObject {
    @Published private(set) var clock = FocusClock()
    /// Thống kê thực tế hôm nay (lưu theo ngày).
    @Published private(set) var today = FocusDay()
    private var todayKey = ""
    private var lastTick = Date()
    private var unsaved = 0.0
    private var timer: Timer?

    init() { loadToday() }

    private static func key(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "focusDay.\(c.year!)-\(c.month!)-\(c.day!)"
    }

    private func loadToday() {
        todayKey = Self.key(Date())
        today = FocusDay(UserDefaults.standard.array(forKey: todayKey) as? [Double])
    }

    private func saveToday() {
        UserDefaults.standard.set(today.array, forKey: todayKey)
        unsaved = 0
    }

    /// Cộng thời gian đã trôi vào phút làm / nghỉ của hôm nay.
    private func record(at now: Date) {
        let dt = min(5, max(0, now.timeIntervalSince(lastTick)))
        lastTick = now
        if Self.key(now) != todayKey { saveToday(); loadToday() }
        guard clock.running, !clock.paused else { return }
        if clock.phase == .work { today.workSeconds += dt } else { today.restSeconds += dt }
        unsaved += dt
        if unsaved > 15 { saveToday() }
    }
    /// Gọi khi đổi giai đoạn (để AppDelegate báo trên Touch Bar).
    var onPhaseChange: ((FocusClock.Phase) -> Void)?

    func start() {
        applySettings()
        lastTick = Date()
        clock.start(at: Date())
        ensureTimer()
        onPhaseChange?(clock.phase)
    }

    func togglePause() {
        applySettings()
        record(at: Date())
        if clock.running && !clock.paused { today.pauses += 1; saveToday() }
        let was = clock.running
        clock.togglePause(at: Date())
        ensureTimer()
        if !was { onPhaseChange?(clock.phase) }
    }

    func skip() {
        record(at: Date())
        if clock.phase == .shortBreak || clock.phase == .longBreak { today.skippedBreaks += 1; saveToday() }
        clock.skip(at: Date())
        onPhaseChange?(clock.phase)
    }

    func stop() {
        record(at: Date())
        saveToday()
        clock.stop()
        timer?.invalidate()
        timer = nil
        onPhaseChange?(.idle)
    }

    private func applySettings() {
        guard !clock.running else { return }
        let s = Settings.shared
        clock.work = TimeInterval(s.focusWork * 60)
        clock.shortBreak = TimeInterval(s.focusShortBreak * 60)
        clock.longBreak = TimeInterval(s.focusLongBreak * 60)
        clock.rounds = max(1, s.focusRounds)
    }

    private func ensureTimer() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.record(at: Date())
                if let p = self.clock.tick(at: Date()) {
                    if Settings.shared.focusSound { NSSound(named: p == .work ? "Hero" : "Glass")?.play() }
                    self.onPhaseChange?(p)
                }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

extension FocusClock.Phase {
    var title: String {
        switch self {
        case .idle: "Tập trung"
        case .work: "Tập trung"
        case .shortBreak: "Nghỉ ngắn"
        case .longBreak: "Nghỉ dài"
        }
    }

    var color: Color {
        switch self {
        case .idle, .work: Color(red: 1.0, green: 0.42, blue: 0.36)
        case .shortBreak: Color(red: 0.36, green: 0.85, blue: 0.62)
        case .longBreak: Color(red: 0.40, green: 0.69, blue: 1.0)
        }
    }
}

/// Chế độ Tập trung trên Touch Bar: giai đoạn, giờ còn lại, thanh tiến độ, các lượt đã xong.
struct FocusLane: View {
    @ObservedObject var focus: FocusTimer
    @ObservedObject var ui: BarUI

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 10, paused: !ui.active)) { ctx in
            Canvas { g, size in draw(g, size, ctx.date) }
        }
    }

    private func draw(_ g: GraphicsContext, _ size: CGSize, _ now: Date) {
        var g = g
        g.readable()
        let c = focus.clock
        let midY = (size.height / 2).rounded()
        let limit = CGSize(width: CGFloat.infinity, height: size.height)
        var x = Bar.textInset

        guard c.running else {
            let s = Settings.shared
            for (t, gap) in [(Text(Image(systemName: "timer")).font(.system(size: 14, weight: .semibold)).foregroundColor(c.phase.color), 10.0),
                             (Text("Chạm để bắt đầu tập trung \(s.focusWork) phút").font(.system(size: 14, weight: .semibold)).foregroundColor(.white), 12.0),
                             (Text("nghỉ \(s.focusShortBreak) phút sau mỗi lượt").font(.system(size: 12.5)).foregroundColor(Bar.subtle), 0.0)] {
                let r = g.resolve(t)
                g.draw(r, at: CGPoint(x: x, y: midY), anchor: .leading)
                x += r.measure(in: limit).width.rounded() + gap
            }
            return
        }

        let color = c.phase.color
        let icon = c.paused ? "pause.fill" : (c.phase == .work ? "brain.head.profile" : "cup.and.saucer.fill")
        let iconT = g.resolve(Text(Image(systemName: icon)).font(.system(size: 13, weight: .semibold)).foregroundColor(color))
        g.draw(iconT, at: CGPoint(x: x + 8, y: midY), anchor: .center)
        x += 24
        let label = g.resolve(Text(c.paused ? "Tạm dừng" : c.phase.title).font(.system(size: 13, weight: .semibold)).foregroundColor(Bar.subtle))
        g.draw(label, at: CGPoint(x: x, y: midY), anchor: .leading)
        x += max(70, label.measure(in: limit).width.rounded()) + 8

        let left = Int(c.remaining(at: now).rounded(.up))
        // Đang dừng thì giờ nhấp nháy nhẹ
        let blink = c.paused && Int(now.timeIntervalSinceReferenceDate * 1.5) % 2 == 0
        let time = g.resolve(Text(String(format: "%02d:%02d", left / 60, left % 60))
            .font(.system(size: 19, weight: .semibold, design: .rounded)).monospacedDigit()
            .foregroundColor(.white.opacity(blink ? 0.45 : 1)))
        g.draw(time, at: CGPoint(x: x, y: midY), anchor: .leading)
        x += time.measure(in: limit).width.rounded() + 16

        // Các lượt: chấm đặc = đã xong, viền = chưa
        let doneRounds = c.phase == .work ? c.round - 1 : c.round
        for i in 0..<c.rounds {
            let r = CGRect(x: x + CGFloat(i) * 12, y: midY - 4, width: 8, height: 8)
            if i < doneRounds { g.fill(Path(ellipseIn: r), with: .color(color)) }
            else { g.stroke(Path(ellipseIn: r.insetBy(dx: 0.5, dy: 0.5)), with: .color(Bar.subtle), lineWidth: 1) }
        }
        x += CGFloat(c.rounds) * 12 + 14

        // Thanh tiến độ của giai đoạn
        let barW = size.width - x - 8
        guard barW > 40 else { return }
        let track = CGRect(x: x, y: midY - 3, width: barW, height: 6)
        g.fill(Path(roundedRect: track, cornerRadius: 3), with: .color(.white.opacity(0.15)))
        let fill = CGRect(x: x, y: midY - 3, width: max(6, barW * CGFloat(c.progress(at: now))), height: 6)
        g.fill(Path(roundedRect: fill, cornerRadius: 3), with: .color(color))
    }
}
