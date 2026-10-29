import Foundation

// Các quy tắc quyết định hiện gì trên Touch Bar, tách khỏi giao diện để kiểm thử (xem Tests/).

/// Chọn nguồn khi nhiều nơi cùng phát. Quy tắc giống "Đang phát" của macOS:
/// 1. Nguồn ghim trên menu luôn thắng (khi còn mở).
/// 2. Nguồn bắt đầu phát gần nhất thắng; nguồn đang hiện giữ nguyên nếu không có nguồn nào mới bật.
/// 3. Bắt đầu gần như cùng lúc (< 2 giây) thì ưu tiên app/trang nhạc, rồi YouTube Music, rồi video khác.
/// 4. Video chắc chắn không phải nhạc (YouTube báo thể loại Gaming, Tin tức…) bị bỏ qua.
struct SourcePicker {
    enum Pick { case use(MediaSnapshot), keep, none }

    /// Mỗi nguồn bắt đầu phát từ lúc nào (chỉ cập nhật khi quét toàn bộ).
    private(set) var playingSince: [String: Date] = [:]
    private(set) var currentKey: String?
    var pinnedKey: String?
    /// Các nguồn đang phát, để hiện trong menu.
    private(set) var playing: [(key: String, label: String)] = []

    /// - showing: đang hiện một nguồn; lastSeen: lần cuối còn thấy nguồn đó.
    mutating func pick(_ snaps: [MediaSnapshot], now: Date, showing: Bool, lastSeen: Date) -> Pick {
        let music = snaps.filter { $0.isMusic != false }
        // Đọc nhanh một tab (cùng nguồn đang hiện) thì không cập nhật danh sách nguồn
        let fullScan = snaps.count != 1 || snaps.first?.key != currentKey
        if fullScan {
            let playingKeys = Set(music.filter(\.isPlaying).map(\.key))
            playingSince = playingSince.filter { playingKeys.contains($0.key) }
            for k in playingKeys where playingSince[k] == nil { playingSince[k] = now }
            playing = music.filter(\.isPlaying).map { ($0.key, $0.label) }
        }

        if let pinned = pinnedKey {
            if let s = music.first(where: { $0.key == pinned }) { return use(s) }
            if fullScan { pinnedKey = nil }   // nguồn ghim đã đóng: quay về tự chọn
        }

        let live = music.filter(\.isPlaying)
        if !live.isEmpty {
            let started = playingSince, cur0 = currentKey
            let since = { (s: MediaSnapshot) in started[s.key] ?? .distantPast }
            let best = live.max { a, b in
                let ta = since(a), tb = since(b)
                if abs(ta.timeIntervalSince(tb)) < 2 {
                    if a.priority != b.priority { return a.priority < b.priority }
                    return b.key == cur0   // hoà: giữ nguồn đang hiện
                }
                return ta < tb
            }!
            // Nguồn đang hiện vẫn phát và không có nguồn nào bật sau nó: giữ nguyên, khỏi nhảy qua lại
            if let cur = live.first(where: { $0.key == currentKey }), since(best) <= since(cur) || best.key == cur.key {
                return use(cur)
            }
            return use(best)
        }
        if let same = music.first(where: { $0.key == currentKey }) { return use(same) }
        // Tab đang phát tạm mất video (tải lại trang, chuyển bài): giữ nguyên vài giây,
        // không nhảy sang video đang dừng ở tab khác
        if showing && now.timeIntervalSince(lastSeen) < 6 { return .keep }
        // Video đang dừng ở tab khác chỉ được nhận khi chưa hiện gì
        if !showing, let first = music.first { return use(first) }
        currentKey = nil
        return .none
    }

    private mutating func use(_ s: MediaSnapshot) -> Pick {
        currentKey = s.key
        return .use(s)
    }
}

/// Chọn kiểu hiển thị và xử lý vuốt.
enum ModeRules {
    /// Chế độ tự chọn theo thứ tự ưu tiên; nil = không có gì để hiện (trả Touch Bar mặc định).
    static func auto(order: [DisplayMode], disabled: Set<DisplayMode>,
                     codeActive: Bool, musicOn: Bool, clockWhenIdle: Bool, claudeActive: Bool = false,
                     focusActive: Bool = false) -> DisplayMode? {
        var live: Set<DisplayMode> = []
        if focusActive { live.insert(.focus) }
        if claudeActive { live.insert(.claude) }
        if codeActive { live.insert(.code) }
        if musicOn { live.insert(.lyrics) }
        if clockWhenIdle { live.insert(.clock) }
        return order.first { live.contains($0) && !disabled.contains($0) }
    }

    /// Các chế độ đang bật theo thứ tự ưu tiên (cũng là thứ tự vuốt). Chế độ chưa có nội dung vẫn có
    /// trong danh sách, khi đó hiện màn chờ.
    static func available(order: [DisplayMode], disabled: Set<DisplayMode>) -> [DisplayMode] {
        order.filter { !disabled.contains($0) }
    }

    /// Chế độ đang hiện: người dùng vuốt chọn thì giữ, không thì tự động; mở tay lúc không có gì thì đồng hồ.
    static func shown(manual: DisplayMode?, auto: DisplayMode?, available: [DisplayMode]) -> DisplayMode {
        if let manual, available.contains(manual) { return manual }
        if let auto { return auto }
        return available.contains(.clock) ? .clock : (available.first ?? .clock)
    }

    /// Chế độ kế tiếp (step = 1) hoặc trước (step = -1), quay vòng. nil nếu chỉ có một chế độ.
    static func step(_ list: [DisplayMode], from current: DisplayMode, by step: Int) -> DisplayMode? {
        guard list.count > 1 else { return nil }
        let i = list.firstIndex(of: current) ?? 0
        return list[((i + step) % list.count + list.count) % list.count]
    }

    enum Swipe: Equatable { case nextTrack, previousTrack, mode(DisplayMode), nothing }

    /// Vuốt sang trái (left = true) hoặc sang phải. Điều khiển bài chỉ khi đang hiện lời và có bài.
    static func swipe(left: Bool, mode: DisplayMode, hasTrack: Bool,
                      leftAction: Settings.SwipeLeftAction, rightAction: Settings.SwipeRightAction,
                      list: [DisplayMode]) -> Swipe {
        if mode == .lyrics && hasTrack {
            if left && leftAction == .nextTrack { return .nextTrack }
            if !left && rightAction == .previousTrack { return .previousTrack }
        }
        return step(list, from: mode, by: left ? 1 : -1).map { .mode($0) } ?? .nothing
    }
}
