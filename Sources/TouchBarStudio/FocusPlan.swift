import Foundation

/// Bộ thời gian tập trung / nghỉ (phút) và cách chấm độ hợp lý. Không phụ thuộc giao diện để kiểm thử.
///
/// Mốc tham khảo: Pomodoro 25/5 (nghỉ ~17%), 52/17 của DeskTime (~25%), nhịp 90 phút (ultradian).
/// Phiên làm nên 25–50 phút; nghỉ ngắn ~15–35% phiên làm; nghỉ dài ít nhất gấp đôi nghỉ ngắn;
/// tổng nghỉ trong một vòng ~15–30%.
struct FocusPlan: Equatable {
    var work: Int
    var shortBreak: Int
    var longBreak: Int
    var rounds: Int

    struct Preset: Identifiable {
        let id: String
        let name: String
        let detail: String
        let plan: FocusPlan
    }

    static let presets: [Preset] = [
        Preset(id: "pomodoro", name: "Pomodoro", detail: "25 phút làm · 5 nghỉ · nghỉ dài 15 sau 4 lượt",
               plan: FocusPlan(work: 25, shortBreak: 5, longBreak: 15, rounds: 4)),
        Preset(id: "deep", name: "Làm sâu", detail: "50 phút làm · 10 nghỉ · nghỉ dài 30 sau 3 lượt",
               plan: FocusPlan(work: 50, shortBreak: 10, longBreak: 30, rounds: 3)),
        Preset(id: "5217", name: "52 / 17", detail: "52 phút làm · 17 nghỉ (theo DeskTime)",
               plan: FocusPlan(work: 52, shortBreak: 17, longBreak: 30, rounds: 3)),
        Preset(id: "ultradian", name: "Nhịp 90 phút", detail: "90 phút làm · 20 nghỉ, cho việc cần tập trung rất sâu",
               plan: FocusPlan(work: 90, shortBreak: 20, longBreak: 30, rounds: 2)),
        Preset(id: "short", name: "Khởi động", detail: "15 phút làm · 3 nghỉ, khi khó bắt đầu",
               plan: FocusPlan(work: 15, shortBreak: 3, longBreak: 15, rounds: 4)),
    ]

    /// Một vòng: `rounds` phiên làm, giữa chúng là nghỉ ngắn, cuối vòng nghỉ dài.
    var cycleMinutes: Int { rounds * work + max(0, rounds - 1) * shortBreak + longBreak }
    var workShare: Double { cycleMinutes > 0 ? Double(rounds * work) / Double(cycleMinutes) : 0 }
    var breakShare: Double { 1 - workShare }

    struct Issue: Equatable {
        enum Kind { case tooShort, tooLong, restTooLittle, restTooMuch, longBreak, cycle }
        let kind: Kind
        let penalty: Int
        let message: String
    }

    struct Report: Equatable {
        let score: Int
        let issues: [Issue]
        var verdict: String { score >= 85 ? "Rất hợp lý" : score >= 65 ? "Tạm ổn" : "Chưa hợp lý" }
    }

    func evaluate() -> Report {
        var issues: [Issue] = []
        func add(_ k: Issue.Kind, _ p: Int, _ m: String) { issues.append(Issue(kind: k, penalty: p, message: m)) }
        let pct = { (x: Double) in "\(Int((x * 100).rounded()))%" }

        // Độ dài phiên làm
        if work < 15 { add(.tooShort, 25, "Phiên làm \(work) phút quá ngắn: dễ bị ngắt quãng, chưa kịp vào guồng (nên 25–50 phút).") }
        else if work < 20 { add(.tooShort, 10, "Phiên làm \(work) phút hơi ngắn, hợp khi khó bắt đầu; quen rồi nên tăng lên 25 phút.") }
        else if work > 90 { add(.tooLong, 30, "Làm liền \(work) phút là quá lâu: mỏi mắt, giảm tập trung (nên tối đa 50–90 phút).") }
        else if work > 60 { add(.tooLong, 10, "Phiên làm \(work) phút khá dài: hợp việc cần làm sâu nhưng cần nghỉ đủ sau đó.") }

        // Nghỉ ngắn so với phiên làm
        let ratio = work > 0 ? Double(shortBreak) / Double(work) : 0
        if shortBreak < 3 || ratio < 0.1 { add(.restTooLittle, 20, "Nghỉ ngắn \(shortBreak) phút quá ít so với \(work) phút làm (nên khoảng \(Self.idealShort(work)) phút).") }
        else if ratio > 0.5 { add(.restTooMuch, 20, "Nghỉ ngắn \(shortBreak) phút quá nhiều so với \(work) phút làm, dễ mất mạch (nên khoảng \(Self.idealShort(work)) phút).") }
        else if ratio > 0.35 { add(.restTooMuch, 8, "Nghỉ ngắn hơi nhiều (\(pct(ratio)) thời gian làm).") }

        // Nghỉ dài
        if longBreak < shortBreak * 2 { add(.longBreak, 10, "Nghỉ dài \(longBreak) phút nên dài ít nhất gấp đôi nghỉ ngắn (≥ \(shortBreak * 2) phút).") }
        else if longBreak > 45 { add(.longBreak, 10, "Nghỉ dài \(longBreak) phút quá lâu, khó quay lại làm (nên 15–30 phút).") }

        // Tổng thể cả vòng
        if breakShare < 0.12 { add(.restTooLittle, 20, "Tổng thời gian nghỉ chỉ \(pct(breakShare)) cả vòng: làm quá nhiều, thiếu nghỉ (nên 15–30%).") }
        else if breakShare < 0.15 { add(.restTooLittle, 5, "Tổng nghỉ \(pct(breakShare)) hơi ít (nên 15–30%).") }
        else if breakShare > 0.4 { add(.restTooMuch, 20, "Nghỉ chiếm \(pct(breakShare)) cả vòng: nghỉ quá nhiều so với làm (nên 15–30%).") }
        else if breakShare > 0.3 { add(.restTooMuch, 5, "Tổng nghỉ \(pct(breakShare)) hơi nhiều (nên 15–30%).") }

        let beforeLong = rounds * work + max(0, rounds - 1) * shortBreak
        if beforeLong > 200 { add(.cycle, 10, "Phải làm \(beforeLong / 60) giờ \(beforeLong % 60) phút mới tới nghỉ dài; nên giảm số lượt.") }

        return Report(score: max(0, 100 - issues.map(\.penalty).reduce(0, +)), issues: issues)
    }

    /// Nghỉ ngắn hợp lý cho một phiên làm: ~20%, trong khoảng 3–10 phút (phiên rất dài thì tới 20).
    static func idealShort(_ work: Int) -> Int { min(work > 60 ? 20 : 10, max(3, Int((Double(work) * 0.2).rounded()))) }

    /// Tự tính bộ thời gian hợp lý, giữ gần nhất với độ dài phiên làm người dùng muốn.
    func suggested() -> FocusPlan {
        let w = min(60, max(20, Int((Double(work) / 5).rounded()) * 5))
        let s = Self.idealShort(w)
        let l = min(30, max(15, Int((Double(w) * 0.6 / 5).rounded()) * 5, s * 2))
        return FocusPlan(work: w, shortBreak: s, longBreak: l, rounds: w <= 30 ? 4 : 3)
    }
}

/// Thống kê tập trung thực tế theo ngày: phút làm, phút nghỉ, số lần tạm dừng (gián đoạn), số lần bỏ qua nghỉ.
struct FocusDay: Equatable {
    var workSeconds: Double = 0
    var restSeconds: Double = 0
    var pauses = 0
    var skippedBreaks = 0

    var array: [Double] { [workSeconds, restSeconds, Double(pauses), Double(skippedBreaks)] }
    init() {}
    init(_ a: [Double]?) {
        guard let a, a.count == 4 else { return }
        workSeconds = a[0]; restSeconds = a[1]; pauses = Int(a[2]); skippedBreaks = Int(a[3])
    }

    var restShare: Double { workSeconds + restSeconds > 0 ? restSeconds / (workSeconds + restSeconds) : 0 }

    /// Nhận xét về cách dùng thực tế hôm nay.
    func notes() -> [String] {
        var out: [String] = []
        let hours = workSeconds / 3600
        if hours >= 0.5 && Double(pauses) / hours > 4 { out.append("Hay bị gián đoạn: tạm dừng \(pauses) lần trong \(Self.fmt(workSeconds)) làm. Thử tắt thông báo, hoặc dùng phiên ngắn hơn.") }
        if skippedBreaks >= 2 { out.append("Đã bỏ qua giờ nghỉ \(skippedBreaks) lần. Nghỉ đủ giúp giữ sức tập trung cho phiên sau.") }
        if workSeconds >= 2 * 3600 && restShare < 0.1 { out.append("Làm \(Self.fmt(workSeconds)) mà nghỉ chưa tới 10%: nên đứng dậy, rời màn hình vài phút.") }
        if restSeconds > 0 && restShare > 0.45 { out.append("Thời gian nghỉ đang nhiều hơn dự kiến (\(Int(restShare * 100))%).") }
        return out
    }

    static func fmt(_ s: Double) -> String {
        let m = Int(s / 60)
        return m >= 60 ? "\(m / 60) giờ \(m % 60) phút" : "\(m) phút"
    }
}
