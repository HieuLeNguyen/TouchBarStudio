import AppKit
import Darwin

/// Trạng thái hoạt động của Claude, suy ra từ mức CPU (không cần quyền gì thêm).
/// Tách riêng để kiểm thử: nhận các mẫu CPU theo thời gian, trả về trạng thái.
struct ClaudeActivity {
    enum State: Equatable { case idle, thinking, done }

    private(set) var state = State.idle
    /// Lúc bắt đầu nghĩ (để hiện thời gian đã chạy) và lúc xong.
    private(set) var startedAt: Date?
    private(set) var finishedAt: Date?
    private(set) var level = 0.0
    private var aboveSince: Date?
    private var smoothAboveSince: Date?
    private var belowSince: Date?

    /// CPU trung bình trên ngưỡng này đủ lâu thì coi là đang trả lời.
    static let startLevel = 10.0
    static let stopLevel = 4.0
    static let startAfter = 1.0
    static let stopAfter = 2.5
    /// Hiện "Xong rồi!" trong vài giây rồi về nghỉ.
    static let doneFor = 4.0

    /// `cpu`: tổng % CPU của các tiến trình Claude trong lần đo này.
    mutating func feed(cpu: Double, at now: Date) {
        // Làm mượt để một cú giật CPU lẻ (mở cửa sổ, cuộn) không bật hiệu ứng
        level = level * 0.6 + cpu * 0.4
        // Phải ở trên ngưỡng bật liên tục mới bật, ở dưới ngưỡng tắt liên tục mới tắt
        // Bật khi số đo thật trên ngưỡng liên tục 1 giây, hoặc mức làm mượt trên ngưỡng 2 giây
        // (khi trả lời CPU hay dao động). Một cú giật lẻ không đủ cả hai điều kiện.
        aboveSince = cpu >= Self.startLevel ? (aboveSince ?? now) : nil
        smoothAboveSince = level >= Self.startLevel ? (smoothAboveSince ?? now) : nil
        belowSince = level <= Self.stopLevel ? (belowSince ?? now) : nil

        switch state {
        case .idle, .done:
            let raw = aboveSince.flatMap { now.timeIntervalSince($0) >= Self.startAfter ? $0 : nil }
            let smooth = smoothAboveSince.flatMap { now.timeIntervalSince($0) >= Self.startAfter * 2 ? $0 : nil }
            if let a = raw ?? smooth {
                state = .thinking
                startedAt = a
                finishedAt = nil
            } else if state == .done, let f = finishedAt, now.timeIntervalSince(f) >= Self.doneFor {
                state = .idle
            }
        case .thinking:
            if let b = belowSince, now.timeIntervalSince(b) >= Self.stopAfter {
                state = .done
                finishedAt = b   // lúc CPU hạ xuống, không tính thời gian chờ xác nhận
            }
        }
    }

    /// Thời gian đã nghĩ (đang nghĩ: tới bây giờ; xong: cả lượt).
    func elapsed(at now: Date) -> TimeInterval {
        guard let s = startedAt else { return 0 }
        return (finishedAt ?? now).timeIntervalSince(s)
    }
}

/// Theo dõi ứng dụng Claude (cửa sổ chat, Claude Code) mỗi nửa giây.
@MainActor
final class ClaudeWatcher: ObservableObject {
    @Published private(set) var state = ClaudeActivity.State.idle
    @Published private(set) var startedAt: Date?
    @Published private(set) var finishedAt: Date?
    /// Claude đang mở (có tiến trình), để hiện màn chờ đúng nội dung.
    @Published private(set) var running = false

    private var activity = ClaudeActivity()
    private var timer: Timer?
    private let queue = DispatchQueue(label: "claude-watcher", qos: .utility)
    /// Thời gian CPU lần trước của từng tiến trình (giây), để tính % CPU giữa hai lần đo.
    nonisolated(unsafe) private var lastCPU: [pid_t: Double] = [:]
    nonisolated(unsafe) private var lastAt = Date()
    nonisolated(unsafe) private var knownPIDs: [pid_t] = []
    nonisolated(unsafe) private var scans = 0

    func start() {
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        queue.async { [weak self] in
            guard let self else { return }
            let (cpu, found) = self.sample()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.activity.feed(cpu: cpu, at: Date())
                    if self.running != found { self.running = found }
                    if self.state != self.activity.state {
                        self.state = self.activity.state
                        self.startedAt = self.activity.startedAt
                        self.finishedAt = self.activity.finishedAt
                    }
                }
            }
        }
    }

    func elapsed(at now: Date) -> TimeInterval { activity.elapsed(at: now) }

    /// Tổng % CPU của Claude: phần hiển thị chat (Renderer) và Claude Code (tiến trình "claude").
    nonisolated private func sample() -> (Double, Bool) {
        let now = Date()
        let dt = max(0.1, now.timeIntervalSince(lastAt))
        lastAt = now
        var total = 0.0, found = false, seen: [pid_t: Double] = [:]
        // Quét mọi tiến trình (~vài trăm) mỗi 4 giây; giữa các lần chỉ đo các tiến trình Claude đã biết
        scans += 1
        if scans % 8 == 1 || knownPIDs.isEmpty && scans % 4 == 1 {
            knownPIDs = Self.allPIDs().filter { Self.path($0).map(Self.isClaude) == true }
        }
        for pid in knownPIDs {
            guard let t = Self.cpuSeconds(pid) else { continue }   // tiến trình đã thoát
            found = true
            seen[pid] = t
            if let prev = lastCPU[pid] { total += max(0, t - prev) / dt * 100 }
        }
        lastCPU = seen
        return (total, found)
    }

    nonisolated static func isClaude(_ path: String) -> Bool {
        let name = (path as NSString).lastPathComponent
        if name == "claude" { return true }                      // Claude Code (trong app hoặc terminal)
        return path.contains("/Claude.app/") && name == "Claude Helper (Renderer)"
    }

    nonisolated private static func allPIDs() -> [pid_t] {
        let n = proc_listallpids(nil, 0)
        guard n > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(n) + 64)
        let got = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(Int(max(0, got))))
    }

    nonisolated private static func path(_ pid: pid_t) -> String? {
        var buf = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { return nil }
        return String(cString: buf)
    }

    nonisolated private static let timebase: Double = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return Double(tb.numer) / Double(tb.denom)
    }()

    nonisolated private static func cpuSeconds(_ pid: pid_t) -> Double? {
        var info = rusage_info_v2()
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
        }
        guard ok == 0 else { return nil }
        return Double(info.ri_user_time + info.ri_system_time) * timebase / 1e9
    }
}
