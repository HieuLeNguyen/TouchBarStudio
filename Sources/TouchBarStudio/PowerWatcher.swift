import Foundation
import IOKit.ps

/// Một lần cắm / rút sạc, để vẽ hiệu ứng trên Touch Bar.
struct ChargeEvent: Equatable {
    let plugged: Bool
    /// Mức pin 0...100 lúc cắm / rút.
    let percent: Int
    let charging: Bool
    let at: Date
}

/// Quy tắc thuần (không đụng IOKit) để kiểm thử: khi nào thì coi là vừa cắm / rút sạc.
enum PowerRules {
    struct Reading: Equatable {
        var onAC: Bool
        /// nil = máy không có pin (Mac để bàn).
        var percent: Int?
        var charging: Bool
    }

    /// Chỉ báo khi đổi giữa điện lưới và pin. Lần đọc đầu (lúc mở app), mức pin nhích lên/xuống,
    /// hay máy không có pin thì không báo gì.
    static func event(from old: Reading?, to new: Reading?, at date: Date) -> ChargeEvent? {
        guard let old, let new, old.onAC != new.onAC, let p = new.percent ?? old.percent else { return nil }
        return ChargeEvent(plugged: new.onAC, percent: min(100, max(0, p)), charging: new.charging, at: date)
    }
}

/// Theo dõi nguồn điện bằng thông báo IOKit (IOPS): không cần xin quyền, không hỏi liên tục.
@MainActor
final class PowerWatcher {
    var onChange: ((ChargeEvent) -> Void)?
    private var last: PowerRules.Reading?
    private var source: CFRunLoopSource?

    func start() {
        guard source == nil else { return }
        last = Self.read()
        let me = Unmanaged.passUnretained(self).toOpaque()
        // IOKit gọi lại mỗi khi nguồn điện đổi (cắm, rút, mức pin); nguồn được gắn vào run loop chính
        guard let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let watcher = Unmanaged<PowerWatcher>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.changed() }
        }, me)?.takeRetainedValue() else { Log.write("power: không tạo được nguồn thông báo IOPS"); return }
        // commonModes: vẫn nhận khi đang mở menu / kéo cửa sổ
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        source = src
        Log.write("power: bắt đầu theo dõi — \(Self.describe(last))")
    }

    private func changed() {
        let now = Self.read()
        defer { last = now }
        let e = PowerRules.event(from: last, to: now, at: Date())
        if last?.onAC != now?.onAC || e != nil {
            Log.write("power: \(Self.describe(last)) → \(Self.describe(now))\(e.map { $0.plugged ? " ⇒ hiệu ứng cắm" : " ⇒ hiệu ứng rút" } ?? "")")
        }
        if let e { onChange?(e) }
    }

    nonisolated static func describe(_ r: PowerRules.Reading?) -> String {
        guard let r else { return "không đọc được" }
        return "\(r.onAC ? "điện lưới" : "pin") \(r.percent.map { "\($0)%" } ?? "?")\(r.charging ? " đang sạc" : "")"
    }

    /// Đọc nguồn đang cấp điện và mức pin trong.
    nonisolated static func read() -> PowerRules.Reading? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return nil }
        let providing = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() as String?
        var r = PowerRules.Reading(onAC: providing == kIOPSACPowerValue, percent: nil, charging: false)
        let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] ?? []
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            if let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 {
                r.percent = Int((Double(cur) / Double(max) * 100).rounded())
            }
            r.charging = d[kIOPSIsChargingKey] as? Bool ?? false
        }
        return r
    }

    /// Sự kiện giả theo mức pin thật, để xem thử hiệu ứng (nút Xem thử, lệnh kiểm thử).
    nonisolated static func sample(plugged: Bool) -> ChargeEvent {
        let r = read()
        return ChargeEvent(plugged: plugged, percent: r?.percent ?? 64, charging: plugged, at: Date())
    }
}
