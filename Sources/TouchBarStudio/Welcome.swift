import AppKit
import ApplicationServices
import SwiftUI

// Lần đầu mở app: cửa sổ "Bắt đầu" gom mọi quyền cần cấp vào một chỗ, mỗi mục có trạng thái và nút làm ngay.
// Danh sách này dùng chung với trang Quyền truy cập trong Cài đặt.

/// Kiểm tra / xin quyền. Các hàm có thể chờ người dùng trả lời hộp thoại nên chạy ở luồng nền.
enum Permissions {
    struct Player: Identifiable, Hashable {
        let id: String      // bundle id
        let name: String
        /// Trình duyệt cần bật "cho phép JavaScript từ Apple Events" mới đọc được trang nhạc.
        var browser: Bool { id != "com.spotify.client" && id != "com.apple.Music" }
    }

    static let players: [Player] = [
        Player(id: "com.google.Chrome", name: "Chrome"), Player(id: "com.apple.Safari", name: "Safari"),
        Player(id: "company.thebrowser.Browser", name: "Arc"), Player(id: "com.brave.Browser", name: "Brave"),
        Player(id: "com.microsoft.edgemac", name: "Edge"), Player(id: "com.spotify.client", name: "Spotify"),
        Player(id: "com.apple.Music", name: "Nhạc"),
    ]

    static var installedPlayers: [Player] {
        players.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.id) != nil }
    }

    static func isRunning(_ id: String) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty }

    enum Automation { case granted, denied, notAsked, notRunning }

    /// Quyền gửi Apple Events tới app `id`; `ask` = hiện hộp thoại hỏi nếu chưa hỏi lần nào.
    static func automation(_ id: String, ask: Bool) -> Automation {
        guard isRunning(id) else { return .notRunning }
        let target = NSAppleEventDescriptor(bundleIdentifier: id)
        guard let desc = target.aeDesc else { return .notAsked }
        switch AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, ask) {
        case noErr: return .granted
        case OSStatus(errAEEventNotPermitted): return .denied
        case OSStatus(procNotFound): return .notRunning
        default: return .notAsked
        }
    }

    /// Trình duyệt đã bật "cho phép JavaScript từ Apple Events" chưa (nil = chưa biết: không có cửa sổ nào mở).
    static func browserJavaScript(_ id: String) -> Bool? {
        guard isRunning(id) else { return nil }
        let src = id == "com.apple.Safari"
            ? "tell application id \"\(id)\" to if (count of documents) > 0 then do JavaScript \"1+1\" in front document"
            : "tell application id \"\(id)\" to if (count of windows) > 0 then execute active tab of front window javascript \"1+1\""
        guard let out = Script.run(src, timeout: 3) else { return false }   // lỗi = chưa bật
        return out == "2" ? true : (out.isEmpty ? nil : false)
    }

    static var accessibility: Bool { AXIsProcessTrusted() }

    static func askAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// App đang chạy ngay trong file .dmg (hoặc bản macOS chép tạm vì chưa chuyển vào Applications):
    /// quyền cấp lúc này gắn với bản tạm nên macOS không nhớ.
    static func runningFromDiskImage(_ path: String = Bundle.main.bundlePath) -> Bool {
        path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/")
    }

    static func openPrivacy(_ pane: String) {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(u) }
    }
}

/// Trạng thái các quyền, làm mới vài giây một lần khi danh sách đang hiện.
@MainActor
final class PermissionModel: ObservableObject {
    struct PlayerState: Identifiable {
        let player: Permissions.Player
        var automation: Permissions.Automation
        var javaScript: Bool?
        var id: String { player.id }
    }

    @Published private(set) var players: [PlayerState] = []
    @Published private(set) var accessibility = Permissions.accessibility
    @Published var meterAsked = UserDefaults.standard.bool(forKey: "meterAsked")
    private var refreshing = false
    private static let queue = DispatchQueue(label: "permission-check", qos: .userInitiated)

    func refresh() {
        guard !refreshing else { return }
        refreshing = true
        accessibility = Permissions.accessibility
        let list = Permissions.installedPlayers
        Self.queue.async {
            let states = list.map { p -> PlayerState in
                let a = Permissions.automation(p.id, ask: false)
                return PlayerState(player: p, automation: a, javaScript: p.browser && a == .granted ? Permissions.browserJavaScript(p.id) : nil)
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.players = states; self.refreshing = false } }
        }
    }

    func askAutomation(_ id: String) {
        Self.queue.async {
            _ = Permissions.automation(id, ask: true)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.refresh() } }
        }
    }

    func open(_ id: String) {
        guard let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: u, configuration: .init()) { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { self.refresh() } }
        }
    }
}

/// Danh sách việc cần làm để app chạy đủ tính năng, mỗi dòng có dấu xong / chưa và nút làm ngay.
struct PermissionChecklist: View {
    @ObservedObject var model: PermissionModel
    /// Bật thử thanh đo âm (macOS hỏi quyền ghi âm thanh hệ thống ở lần đầu).
    let startMeter: () -> Void
    private let tick = Timer.publish(every: 3, on: .main, in: .common).autoconnect()

    var body: some View {
        Card(title: "Đọc bài đang phát",
             footer: "Mở app nghe nhạc hoặc trình duyệt rồi bấm Cho phép, macOS sẽ hỏi một lần. Trình duyệt còn cần bật \"cho phép JavaScript từ Apple Events\" (một lần) để đọc trang nhạc như YouTube, Spotify web.") {
            if model.players.isEmpty {
                Text("Đang kiểm tra…").foregroundStyle(.secondary)
            }
            ForEach(model.players) { s in
                row(s)
                if s.id != model.players.last?.id { Divider() }
            }
        }
        Card(title: "Thanh đo âm", footer: "Cần quyền ghi âm thanh hệ thống. App chỉ đọc mức âm lượng để vẽ cột nhảy theo nhạc, không ghi lại gì. Không cấp thì cột chạy hiệu ứng mẫu.") {
            HStack {
                status(model.meterAsked ? .done : .todo)
                Text(model.meterAsked ? "Đã hỏi quyền" : "Chưa bật")
                Spacer()
                Button("Bật thanh đo âm") {
                    startMeter()
                    model.meterAsked = true
                    UserDefaults.standard.set(true, forKey: "meterAsked")
                }
                Button("Mở cài đặt") { Permissions.openPrivacy("Privacy_ScreenCapture") }
            }
        }
        Card(title: "Chế độ Code (tuỳ chọn)", footer: "Cần quyền Trợ năng để đọc dòng đang gõ trong VS Code, Cursor… Không dùng chế độ Code thì bỏ qua. Vừa cài bản mới mà công tắc đã bật vẫn báo chưa cấp: chọn Barlume trong danh sách Trợ năng, bấm − để xoá, rồi bấm Cấp quyền lại.") {
            HStack {
                status(model.accessibility ? .done : .todo)
                Text(model.accessibility ? "Đã cấp quyền Trợ năng" : "Chưa cấp quyền Trợ năng")
                Spacer()
                if !model.accessibility {
                    Button("Cấp quyền") { Permissions.askAccessibility() }
                }
            }
        }
        .onAppear { model.refresh() }
        .onReceive(tick) { _ in model.refresh() }
    }

    private enum Mark { case done, todo, warn }

    private func status(_ m: Mark) -> some View {
        Image(systemName: m == .done ? "checkmark.circle.fill" : m == .warn ? "exclamationmark.circle.fill" : "circle")
            .foregroundStyle(m == .done ? Color.green : m == .warn ? Color.orange : Color.secondary)
    }

    @ViewBuilder private func row(_ s: PermissionModel.PlayerState) -> some View {
        HStack(spacing: 8) {
            switch s.automation {
            case .notRunning:
                status(.todo)
                Text(s.player.name).frame(width: 70, alignment: .leading)
                Text("Chưa mở").foregroundStyle(.secondary)
                Spacer()
                Button("Mở \(s.player.name)") { model.open(s.id) }
            case .notAsked:
                status(.todo)
                Text(s.player.name).frame(width: 70, alignment: .leading)
                Text("Chưa cho phép đọc").foregroundStyle(.secondary)
                Spacer()
                Button("Cho phép") { model.askAutomation(s.id) }
            case .denied:
                status(.warn)
                Text(s.player.name).frame(width: 70, alignment: .leading)
                Text("Đã bị từ chối: bật lại Barlume trong Tự động hoá").foregroundStyle(.secondary)
                Spacer()
                Button("Mở cài đặt") { Permissions.openPrivacy("Privacy_Automation") }
            case .granted:
                if !s.player.browser || s.javaScript == true {
                    status(.done)
                    Text(s.player.name).frame(width: 70, alignment: .leading)
                    Text("Sẵn sàng").foregroundStyle(.secondary)
                    Spacer()
                } else {
                    status(s.javaScript == false ? .warn : .todo)
                    Text(s.player.name).frame(width: 70, alignment: .leading)
                    Text(s.javaScript == false ? jsHint(s.id) : "Mở một cửa sổ \(s.player.name) để kiểm tra JavaScript")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
            }
        }
    }

    private func jsHint(_ id: String) -> String {
        id == "com.apple.Safari"
            ? "Bật: Cài đặt Safari → Nâng cao → Hiện tính năng cho nhà phát triển web, rồi menu Phát triển → Cho phép JavaScript từ Apple Events"
            : "Bật: menu View → Developer → Allow JavaScript from Apple Events"
    }
}

/// Mở app ngay trong cửa sổ .dmg: nhắc kéo vào Applications trước, không thì quyền cấp xong sẽ mất.
struct InstallWarning: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.title3)
            VStack(alignment: .leading, spacing: 6) {
                Text("Bạn đang mở app ngay trong file .dmg").font(.headline)
                Text("macOS sẽ không nhớ quyền cấp cho bản này. Thoát app, kéo Barlume vào thư mục Applications (cửa sổ .dmg có mũi tên chỉ chỗ thả), đẩy file .dmg ra rồi mở lại app từ Applications.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Mở thư mục Applications") { NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications")) }
                    Button("Thoát app") { NSApp.terminate(nil) }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.12)))
    }
}

/// Cửa sổ chào mừng ở lần mở đầu tiên.
struct WelcomeView: View {
    @StateObject private var model = PermissionModel()
    let startMeter: () -> Void
    let openSettings: () -> Void
    let openGuide: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Chào mừng tới Barlume").font(.title2.weight(.semibold))
                            Text("App chạy trên thanh menu (biểu tượng đĩa). Touch Bar tự hiện lời khi có nhạc, đồng hồ, code, linh vật khi Claude trả lời.")
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if Permissions.runningFromDiskImage() { InstallWarning() }
                    Button { openGuide() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "photo.on.rectangle.angled").font(.title2).foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Xem hướng dẫn bằng hình").font(.headline)
                                Text("Từng bước có ảnh màn hình, bấm Next để qua bước sau").font(.callout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.08)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Text("Cấp vài quyền dưới đây là dùng được ngay. Mục có dấu xanh là xong.")
                        .font(.callout)
                    PermissionChecklist(model: model, startMeter: startMeter)
                    Card(title: "Dùng trên Touch Bar") {
                        Text("Vuốt ngang để đổi chế độ · Chạm đĩa để dừng/phát, chạm 2 lần sang bài · Kéo ngang vùng thời gian để chỉnh lời sớm/trễ · Chạm › ở mép phải để trả Touch Bar mặc định, chạm nút đĩa trên Control Strip hoặc ⌃⌥T để mở lại.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20)
            }
            Divider()
            HStack {
                Button("Mở Cài đặt…") { openSettings(); close() }
                Spacer()
                Button("Bắt đầu dùng") { close() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 620, height: 640)
    }
}
