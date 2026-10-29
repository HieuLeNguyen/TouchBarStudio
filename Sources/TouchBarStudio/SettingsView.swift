import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// Các trang trong cửa sổ cài đặt, chia nhóm ở thanh bên.
/// Thêm trang mới: thêm một case, đặt vào nhóm trong `groups`, rồi trả view trong `SettingsView.page`.
enum SettingsPage: String, Hashable, CaseIterable {
    case overview, order
    case lyrics, code, clock, focus, claude
    case backgrounds, stickers, mascots, effects
    case gestures, sources, permissions

    var title: String {
        switch self {
        case .overview: "Tổng quan"
        case .order: "Thứ tự hiển thị"
        case .lyrics: "Lời bài hát"
        case .code: "Code"
        case .clock: "Đồng hồ"
        case .focus: "Tập trung & nghỉ"
        case .claude: "Linh vật Claude"
        case .backgrounds: "Nền"
        case .stickers: "Sticker"
        case .mascots: "Linh vật"
        case .effects: "Hiệu ứng"
        case .gestures: "Cử chỉ"
        case .sources: "Nguồn phát"
        case .permissions: "Quyền truy cập"
        }
    }

    var icon: String {
        switch self {
        case .overview: "rectangle.inset.filled"
        case .order: "list.number"
        case .lyrics: "music.note"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .clock: "clock"
        case .focus: "timer"
        case .claude: "sparkles"
        case .backgrounds: "photo.on.rectangle"
        case .stickers: "face.smiling"
        case .mascots: "pawprint"
        case .effects: "wand.and.stars"
        case .gestures: "hand.draw"
        case .sources: "dot.radiowaves.left.and.right"
        case .permissions: "lock.shield"
        }
    }

    /// Trang chưa làm: hiện nhãn "Sắp có" trong thanh bên.
    var comingSoon: Bool { false }

    static let groups: [(String, [SettingsPage])] = [
        ("Touch Bar", [.overview, .order]),
        ("Chế độ", [.lyrics, .code, .clock, .focus, .claude]),
        ("Thư viện", [.backgrounds, .stickers, .mascots, .effects]),
        ("Hệ thống", [.gestures, .sources, .permissions]),
    ]
}

struct SettingsView: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: BarUI
    @ObservedObject var code: CodeWatcher
    let meter: AudioMeter
    @ObservedObject var claude: ClaudeWatcher
    @ObservedObject var focus: FocusTimer
    @ObservedObject var settings = Settings.shared
    @State private var page: SettingsPage = .overview

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                ForEach(SettingsPage.groups, id: \.0) { group, pages in
                    Section(group) {
                        ForEach(pages, id: \.self) { p in
                            HStack {
                                Label(p.title, systemImage: p.icon)
                                if p.comingSoon {
                                    Spacer()
                                    Text("Sắp có").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            .tag(p)
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
        } detail: {
            VStack(spacing: 0) {
                BarPreview(np: np, ui: ui, code: code, meter: meter, claude: claude, focus: focus)
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                Divider()
                ScrollView {
                    // Cột nội dung căn giữa, không dàn quá rộng trên màn hình lớn
                    pageView
                        .frame(maxWidth: 760, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .padding(24)
                }
            }
            .navigationTitle(page.title)
        }
    }

    @ViewBuilder private var pageView: some View {
        switch page {
        case .overview: OverviewPage(np: np, code: code, ui: ui, page: $page)
        case .order: OrderPage()
        case .lyrics: LyricsPage(np: np)
        case .code: CodePage(code: code)
        case .clock: ClockPage()
        case .backgrounds: BackgroundsPage()
        case .gestures: GesturesPage()
        case .sources: SourcesPage(np: np)
        case .permissions: PermissionsPage(); EdgeTestCard(ui: ui)
        case .claude: ClaudePage(claude: claude)
        case .focus: FocusPage(focus: focus)
        case .mascots: MascotsPage()
        case .stickers: StickerStudioPage()
        case .effects: EffectsPage()
        }
    }
}

// MARK: Xem trước Touch Bar (ghim ở đầu mọi trang)

struct BarPreview: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: BarUI
    @ObservedObject var code: CodeWatcher
    let meter: AudioMeter
    let claude: ClaudeWatcher
    let focus: FocusTimer

    /// Cửa sổ lớn thì phóng thanh xem trước tối đa 1,6 lần cỡ thật, không kéo dài khung trống.
    static let maxScale: CGFloat = 1.6

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Touch Bar").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("Chế độ: \(ui.mode.title)").font(.caption).foregroundStyle(.secondary)
            }
            // Khung luôn đúng tỉ lệ Touch Bar; thanh co giãn theo bề ngang khung
            GeometryReader { geo in
                let scale = geo.size.width / Bar.width
                LyricsBarView(np: np, ui: ui, code: code, meter: meter, claude: claude, focus: focus)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    .clipShape(RoundedRectangle(cornerRadius: 4 * scale))
                    .allowsHitTesting(false)
            }
            .aspectRatio(Bar.width / Bar.height, contentMode: .fit)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black))
        }
        .frame(maxWidth: Bar.width * Self.maxScale + 12)
        .frame(maxWidth: .infinity)
    }
}

// MARK: Các khối dùng chung

/// Một khối có tiêu đề, giống nhóm trong Cài đặt hệ thống.
struct Card<Content: View>: View {
    let title: String
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
            if let footer {
                Text(footer).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 18)
    }
}

/// Dòng bật/tắt có mô tả nhỏ bên dưới.
struct ToggleRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
            Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden()
        }
    }
}

/// Bật/tắt một chế độ hiển thị.
private func modeBinding(_ m: DisplayMode) -> Binding<Bool> {
    Binding { Settings.shared.isEnabled(m) } set: { Settings.shared.setEnabled(m, $0) }
}

// MARK: Tổng quan

struct OverviewPage: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var code: CodeWatcher
    @ObservedObject var ui: BarUI
    @Binding var page: SettingsPage
    @ObservedObject var settings = Settings.shared

    var body: some View {
        Card(title: "Đang diễn ra") {
            statusRow(icon: "music.note", title: np.hasTrack ? np.title : "Chưa phát nhạc",
                      detail: np.hasTrack ? [np.artist, np.source?.label ?? "", lyricsState].filter { !$0.isEmpty }.joined(separator: " · ") : "Mở YouTube, Spotify, Music… để hiện lời",
                      go: .lyrics)
            Divider()
            statusRow(icon: "chevron.left.forwardslash.chevron.right",
                      title: code.active ? "\(code.editorName) · \(code.fileName)" : "Không gõ code",
                      detail: code.active ? "Dòng \(code.lineNumber.map(String.init) ?? "?") · \(code.language.label)" : "Mở Xcode, VS Code, Cursor… và gõ code",
                      go: .code)
        }
        BarLookCard()
        Card(title: "Hiển thị nhanh") {
            ToggleRow(title: "Lời bài hát", detail: "Hiện khi nghe nhạc", isOn: modeBinding(.lyrics))
            ToggleRow(title: "Code", detail: "Hiện dòng đang gõ", isOn: modeBinding(.code))
            ToggleRow(title: "Linh vật Claude", detail: "Mochi chạy khi Claude đang trả lời", isOn: modeBinding(.claude))
            ToggleRow(title: "Giữ đồng hồ khi rảnh", detail: "Không nghe nhạc, không gõ code thì vẫn hiện đồng hồ thay vì trả lại Touch Bar mặc định",
                      isOn: $settings.clockWhenIdle)
        }
        Card(title: "Nền") {
            HStack {
                Text(Backdrop.find(settings.background)?.name ?? "Đen")
                Spacer()
                Button("Đổi nền…") { page = .backgrounds }
            }
        }
    }

    private var lyricsState: String {
        np.lyricsLoading ? "đang tìm lời" : (np.lyrics.isEmpty ? "không có lời đồng bộ" : "\(np.lyrics.count) câu")
    }

    private func statusRow(icon: String, title: String, detail: String, go: SettingsPage) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).frame(width: 28).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button { page = go } label: { Image(systemName: "chevron.right") }.buttonStyle(.borderless)
        }
    }
}

/// Độ sáng, bật/tắt nền, bật/tắt chữ (cũng có trên menu đĩa).
struct BarLookCard: View {
    @ObservedObject var settings = Settings.shared

    var body: some View {
        Card(title: "Touch Bar",
             footer: "Độ sáng ở đây làm tối hình bằng phần mềm (30–100%). Độ sáng phần cứng của Touch Bar do macOS tự chỉnh theo ánh sáng xung quanh, app không chỉnh được.") {
            HStack {
                Image(systemName: "sun.min")
                Slider(value: $settings.barBrightness, in: 0.3...1)
                Image(systemName: "sun.max.fill")
                Text("\(Int(settings.barBrightness * 100))%").monospacedDigit().frame(width: 44, alignment: .trailing)
            }
            ToggleRow(title: "Hiện nền", detail: "Tắt thì nền đen, vẫn nhớ nền đã chọn", isOn: $settings.showBackground)
            ToggleRow(title: "Hiện chữ", detail: "Tắt thì chỉ còn nền, đĩa than và thanh đo âm", isOn: $settings.showText)
        }
    }
}

// MARK: Thứ tự hiển thị

struct OrderPage: View {
    @ObservedObject var settings = Settings.shared

    var body: some View {
        Card(title: "Ưu tiên khi nhiều chế độ cùng có nội dung",
             footer: "Mặc định Touch Bar hiện chế độ đứng trên trong số chế độ đang có nội dung (vd. vừa nghe nhạc vừa gõ code). Vuốt trên Touch Bar để chọn chế độ khác theo đúng thứ tự này: chọn rồi thì giữ nguyên, không tự đổi. Đóng thanh (chạm › hoặc ⌃⌥T) rồi mở lại để về tự động.") {
            ForEach(Array(settings.modeOrder.enumerated()), id: \.element) { i, m in
                HStack(spacing: 12) {
                    Text("\(i + 1)").font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 16)
                    Image(systemName: m.icon).frame(width: 22)
                    Text(m.title)
                    Spacer()
                    Button { move(i, -1) } label: { Image(systemName: "chevron.up") }
                        .buttonStyle(.borderless).disabled(i == 0)
                    Button { move(i, 1) } label: { Image(systemName: "chevron.down") }
                        .buttonStyle(.borderless).disabled(i == settings.modeOrder.count - 1)
                    Toggle("", isOn: modeBinding(m)).toggleStyle(.switch).labelsHidden()
                }
                if i < settings.modeOrder.count - 1 { Divider() }
            }
        }
    }

    private func move(_ i: Int, _ by: Int) {
        var o = settings.modeOrder
        o.swapAt(i, i + by)
        withAnimation(.smooth(duration: 0.25)) { settings.modeOrder = o }
    }
}

// MARK: Lời bài hát

struct LyricsPage: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var settings = Settings.shared

    var body: some View {
        Card(title: "Chế độ") {
            ToggleRow(title: "Hiện lời bài hát", detail: "YouTube, YouTube Music, Spotify, SoundCloud, Zing MP3, NhacCuaTui, Music…",
                      isOn: modeBinding(.lyrics))
        }
        Card(title: "Bài đang phát",
             footer: "Lời sớm hay trễ so với giọng hát thì chỉnh ở đây, hoặc kéo ngang trên vùng thời gian của Touch Bar. App nhớ độ lệch riêng cho từng bài.") {
            if np.hasTrack {
                Text(np.title).font(.body.weight(.medium))
                Text(np.artist.isEmpty ? (np.source?.label ?? "") : np.artist).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text(offsetText).monospacedDigit()
                    Spacer()
                    Button { np.adjustOffset(by: -0.5) } label: { Label("Sớm hơn", systemImage: "minus") }
                    Button { np.adjustOffset(by: 0.5) } label: { Label("Trễ hơn", systemImage: "plus") }
                    Button("Đặt lại") { np.resetOffset() }.disabled(np.lyricOffset == 0)
                }
                if np.calibrating {
                    Label("Đang tự căn lời theo phụ đề…", systemImage: "waveform").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Chưa phát nhạc").foregroundStyle(.secondary)
            }
        }
        Card(title: "Hiển thị") {
            ToggleRow(title: "Đĩa than", detail: "Xoay khi phát, chạm để dừng/phát", isOn: $settings.showDisc)
            ToggleRow(title: "Thanh đo âm", isOn: $settings.showMeter)
            ToggleRow(title: "Bài tiếp theo", detail: "Gần hết bài thì đổi thời gian thành tên bài kế tiếp", isOn: $settings.showUpNext)
        }
        Card(title: "Đồng bộ",
             footer: "Với video YouTube có phụ đề, app bật phụ đề ở chế độ ẩn vài chục giây để đo lời sớm hay trễ rồi trả phụ đề về như cũ. Chỉ chạy một lần cho mỗi bài.") {
            ToggleRow(title: "Tự căn lời theo phụ đề YouTube", isOn: $settings.autoCalibrate)
        }
    }

    private var offsetText: String {
        let o = np.lyricOffset
        return o == 0 ? "Lời khớp nhạc" : String(format: "Lời %@ %.1f giây", o > 0 ? "trễ" : "sớm", abs(o))
    }
}

// MARK: Code

struct CodePage: View {
    @ObservedObject var code: CodeWatcher

    var body: some View {
        Card(title: "Chế độ") {
            ToggleRow(title: "Hiện dòng code đang gõ", detail: "Tô màu cú pháp, con trỏ nhấp nháy, tự ẩn sau 20 giây không gõ",
                      isOn: modeBinding(.code))
        }
        Card(title: "Trạng thái") {
            if code.needsPermission {
                Label("Cần quyền Trợ năng để đọc dòng đang gõ", systemImage: "exclamationmark.triangle")
                Button("Mở cài đặt Trợ năng") { openPrivacy("Privacy_Accessibility") }
            } else if code.active {
                Text("\(code.editorName) · \(code.fileName)")
                Text("Dòng \(code.lineNumber.map(String.init) ?? "?"), cột \(code.column + 1) · \(code.language.label)")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Chưa thấy trình soạn code nào đang gõ").foregroundStyle(.secondary)
            }
        }
        Card(title: "Trình soạn code hỗ trợ",
             footer: "VS Code và Cursor cần bật \"editor.accessibilitySupport\": \"on\" trong settings.json để app đọc được dòng đang gõ.") {
            Text(Set(CodeWatcher.editors.values).sorted().joined(separator: " · "))
        }
    }
}

// MARK: Claude

struct ClaudePage: View {
    @ObservedObject var claude: ClaudeWatcher

    var body: some View {
        Card(title: "Chế độ",
             footer: "Khi Claude (ứng dụng Claude hoặc Claude Code trong terminal) đang trả lời, Touch Bar chuyển sang Mochi chạy cùng thời gian đã nghĩ; xong thì Mochi nhảy mừng vài giây rồi trả lại chế độ trước. App nhận biết qua mức CPU của Claude nên không cần cấp quyền gì.") {
            ToggleRow(title: "Linh vật Claude", detail: "Đặt vị trí trong Thứ tự hiển thị để quyết định có chen ngang lời bài hát hay không",
                      isOn: modeBinding(.claude))
        }
        Card(title: "Trạng thái") {
            HStack {
                Text(status)
                Spacer()
                if claude.state == .thinking { ProgressView().controlSize(.small) }
            }
        }
    }

    private var status: String {
        switch claude.state {
        case .thinking: "Claude đang trả lời"
        case .done: "Claude vừa trả lời xong"
        case .idle: claude.running ? "Claude đang mở, đang chờ" : "Chưa mở Claude"
        }
    }
}

// MARK: Tập trung & nghỉ

struct FocusPage: View {
    @ObservedObject var focus: FocusTimer
    @ObservedObject var settings = Settings.shared

    private var plan: FocusPlan {
        FocusPlan(work: settings.focusWork, shortBreak: settings.focusShortBreak, longBreak: settings.focusLongBreak, rounds: settings.focusRounds)
    }

    private func apply(_ p: FocusPlan) {
        withAnimation(.smooth(duration: 0.3)) {
            settings.focusWork = p.work
            settings.focusShortBreak = p.shortBreak
            settings.focusLongBreak = p.longBreak
            settings.focusRounds = p.rounds
        }
    }

    var body: some View {
        Card(title: "Bộ đếm", footer: "Trên Touch Bar, ở chế độ Tập trung: chạm để bắt đầu / tạm dừng, chạm 2 lần để sang giai đoạn kế.") {
            HStack {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let c = focus.clock
                    let left = Int(c.remaining(at: ctx.date))
                    Text(c.running ? "\(c.paused ? "Tạm dừng" : c.phase.title) · lượt \(c.round)/\(c.rounds) · còn \(left / 60):" + String(format: "%02d", left % 60) : "Chưa bắt đầu")
                        .monospacedDigit()
                }
                Spacer()
                if focus.clock.running {
                    Button(focus.clock.paused ? "Tiếp tục" : "Tạm dừng") { focus.togglePause() }
                    Button("Bỏ qua") { focus.skip() }
                    Button("Dừng", role: .destructive) { focus.stop() }
                } else {
                    Button("Bắt đầu") { focus.start() }.keyboardShortcut(.defaultAction)
                }
            }
        }

        Card(title: "Chọn nhanh") {
            ForEach(FocusPlan.presets) { p in
                Button { apply(p.plan) } label: {
                    HStack {
                        Image(systemName: plan == p.plan ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(plan == p.plan ? Color.accentColor : .secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name)
                            Text(p.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(p.plan.evaluate().score)%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }

        Card(title: "Tự đặt", footer: "Đổi thời lượng áp dụng từ lần bắt đầu sau.") {
            Stepper("Tập trung: \(settings.focusWork) phút", value: $settings.focusWork, in: 5...180, step: 5)
            Stepper("Nghỉ ngắn: \(settings.focusShortBreak) phút", value: $settings.focusShortBreak, in: 1...45)
            Stepper("Nghỉ dài: \(settings.focusLongBreak) phút", value: $settings.focusLongBreak, in: 5...90, step: 5)
            Stepper("Nghỉ dài sau \(settings.focusRounds) lượt", value: $settings.focusRounds, in: 1...8)
        }

        FocusPlanReport(plan: plan) { apply(plan.suggested()) }

        FocusTodayCard(day: focus.today)

        Card(title: "Thông báo") {
            ToggleRow(title: "Chuông khi đổi giai đoạn", isOn: $settings.focusSound)
            ToggleRow(title: "Chế độ Tập trung", detail: "Tắt thì không hiện trên Touch Bar (bộ đếm vẫn chạy nếu đã bắt đầu)", isOn: modeBinding(.focus))
        }
    }
}

/// Biểu đồ một vòng tập trung + điểm hợp lý + chẩn đoán.
struct FocusPlanReport: View {
    let plan: FocusPlan
    let fix: () -> Void

    private static let work = FocusClock.Phase.work.color
    private static let short = FocusClock.Phase.shortBreak.color
    private static let long = FocusClock.Phase.longBreak.color

    var body: some View {
        let r = plan.evaluate()
        Card(title: "Độ hợp lý") {
            HStack(alignment: .center, spacing: 18) {
                // Vòng điểm
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.1), lineWidth: 8)
                    Circle().trim(from: 0, to: CGFloat(r.score) / 100)
                        .stroke(scoreColor(r.score), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(r.score)%").font(.title2.weight(.bold)).monospacedDigit()
                        Text(r.verdict).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 86, height: 86)
                .animation(.smooth(duration: 0.4), value: r.score)

                VStack(alignment: .leading, spacing: 8) {
                    // Một vòng: các khối làm / nghỉ theo đúng tỉ lệ thời gian
                    GeometryReader { geo in
                        let total = CGFloat(max(1, plan.cycleMinutes))
                        HStack(spacing: 1.5) {
                            ForEach(0..<plan.rounds, id: \.self) { i in
                                block(Self.work, CGFloat(plan.work) / total * geo.size.width)
                                if i < plan.rounds - 1 { block(Self.short, CGFloat(plan.shortBreak) / total * geo.size.width) }
                            }
                            block(Self.long, CGFloat(plan.longBreak) / total * geo.size.width)
                        }
                    }
                    .frame(height: 18)
                    HStack(spacing: 14) {
                        legend(Self.work, "Làm \(Int((plan.workShare * 100).rounded()))%")
                        legend(Self.short, "Nghỉ ngắn")
                        legend(Self.long, "Nghỉ dài")
                        Text("Nghỉ \(Int((plan.breakShare * 100).rounded()))% · một vòng \(FocusDay.fmt(Double(plan.cycleMinutes * 60)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    // Thang tỉ lệ nghỉ: vùng xanh 15–30% là hợp lý
                    GeometryReader { geo in
                        let w = geo.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.08))
                            // 15–30% trên thang 0–60% = đoạn 1/4 → 1/2 chiều dài
                            Capsule().fill(Color.green.opacity(0.35)).frame(width: w * 0.25).offset(x: w * 0.25)
                            Circle().fill(scoreColor(r.score)).frame(width: 10, height: 10)
                                .offset(x: min(w - 10, max(0, w * CGFloat(plan.breakShare) / 0.6 - 5)))
                        }
                    }
                    .frame(height: 10)
                    Text("Tỉ lệ nghỉ trên thang 0–60%, vùng xanh 15–30% là hợp lý").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            if r.issues.isEmpty {
                Label("Bộ thời gian cân bằng: đủ dài để vào guồng, đủ nghỉ để không đuối.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
            } else {
                ForEach(r.issues.indices, id: \.self) { i in
                    let issue = r.issues[i]
                    Label(issue.message, systemImage: issue.penalty >= 20 ? "exclamationmark.triangle.fill" : "info.circle")
                        .foregroundStyle(issue.penalty >= 20 ? Color.orange : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                let s = plan.suggested()
                HStack {
                    Text("Gợi ý: \(s.work) phút làm · \(s.shortBreak) nghỉ · nghỉ dài \(s.longBreak) sau \(s.rounds) lượt (\(s.evaluate().score)%)")
                        .font(.callout)
                    Spacer()
                    Button("Tự tính cho hợp lý", action: fix)
                }
            }
        }
    }

    private func block(_ c: Color, _ w: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(c).frame(width: max(2, w - 1.5))
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Circle().fill(c).frame(width: 8, height: 8); Text(t).font(.caption) }
    }

    private func scoreColor(_ s: Int) -> Color { s >= 85 ? .green : s >= 65 ? .yellow : .orange }
}

/// Thống kê thực tế hôm nay.
struct FocusTodayCard: View {
    let day: FocusDay

    var body: some View {
        Card(title: "Hôm nay", footer: "Tính khi bộ đếm đang chạy. Tạm dừng giữa phiên làm được tính là một lần gián đoạn.") {
            HStack(spacing: 24) {
                stat("Đã tập trung", FocusDay.fmt(day.workSeconds))
                stat("Đã nghỉ", FocusDay.fmt(day.restSeconds))
                stat("Tỉ lệ nghỉ", day.workSeconds + day.restSeconds > 0 ? "\(Int((day.restShare * 100).rounded()))%" : "—")
                stat("Gián đoạn", "\(day.pauses) lần")
                stat("Bỏ qua nghỉ", "\(day.skippedBreaks) lần")
            }
            ForEach(day.notes(), id: \.self) { n in
                Label(n, systemImage: "exclamationmark.bubble").foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: Đồng hồ

struct ClockPage: View {
    @ObservedObject var settings = Settings.shared

    var body: some View {
        Card(title: "Chế độ") {
            ToggleRow(title: "Đồng hồ", detail: "Có trong danh sách khi vuốt đổi chế độ", isOn: modeBinding(.clock))
            ToggleRow(title: "Giữ đồng hồ khi rảnh", detail: "Không nghe nhạc, không gõ code thì vẫn hiện đồng hồ",
                      isOn: $settings.clockWhenIdle)
        }
        Card(title: "Hiển thị") {
            ToggleRow(title: "Vạch giây", detail: "60 vạch nhỏ sáng dần theo giây", isOn: $settings.clockSeconds)
        }
    }
}

// MARK: Nền

struct BackgroundsPage: View {
    @ObservedObject var settings = Settings.shared
    @State private var user = Backdrop.user
    @State private var error: String?
    /// Ảnh đang chỉnh vùng cắt khi ở chế độ băng chuyền.
    @State private var editing = ""

    var body: some View {
        Card(title: "Độ tối phủ lên nền", footer: "Phủ tối giúp chữ luôn dễ đọc trên nền sáng.") {
            HStack {
                Image(systemName: "sun.max")
                Slider(value: $settings.backgroundDim, in: 0...0.8)
                Image(systemName: "moon.fill")
                Text("\(Int(settings.backgroundDim * 100))%").monospacedDigit().frame(width: 40, alignment: .trailing)
            }
        }
        Card(title: "Kiểu nền", footer: settings.backgroundMode == .carousel
             ? "Các ảnh của bạn (không gồm video) chạy nối đuôi nhau thành vòng liên tục; mỗi ảnh rộng theo số ảnh. Chọn một ảnh bên dưới để chỉnh vùng cắt của nó."
             : "Một ảnh hoặc video làm nền.") {
            Picker("", selection: $settings.backgroundMode) {
                Text("Một nền").tag(Settings.BackgroundMode.single)
                Text("Băng chuyền ảnh").tag(Settings.BackgroundMode.carousel)
            }
            .pickerStyle(.segmented).labelsHidden()
            if settings.backgroundMode == .carousel {
                HStack {
                    Image(systemName: "tortoise")
                    Slider(value: $settings.carouselSpeed, in: 6...90)
                    Image(systemName: "hare")
                }
                let n = user.filter { !$0.isVideo }.count
                Text(n == 0 ? "Chưa có ảnh nào: thêm ảnh ở mục Của bạn." : "\(n) ảnh, mỗi ảnh rộng \(Int(Carousel.tileWidth(count: n, barWidth: Bar.width))) điểm trên Touch Bar.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        if settings.backgroundMode == .carousel, let b = user.first(where: { $0.id == editing && !$0.isVideo }) ?? user.first(where: { !$0.isVideo }) {
            let n = user.filter { !$0.isVideo }.count
            Card(title: "Vùng hiện của ảnh — \(b.name)") {
                CropEditor(backdrop: b, target: CGSize(width: Carousel.tileWidth(count: n, barWidth: Bar.width), height: Bar.height))
            }
        } else if settings.backgroundMode == .single, let b = Backdrop.find(settings.background) {
            Card(title: "Vùng hiện trên Touch Bar — \(b.name)") { CropEditor(backdrop: b) }
        }
        Card(title: "Có sẵn", footer: "Video từ Pexels, dùng miễn phí.") {
            BackdropRow(name: "Đen", url: nil, selected: settings.backgroundMode == .single && settings.background.isEmpty) {
                settings.background = ""; settings.backgroundMode = .single
            }
            ForEach(Backdrop.bundled) { b in
                BackdropRow(name: b.name, url: b.url, selected: settings.backgroundMode == .single && settings.background == b.id) {
                    settings.background = b.id; settings.backgroundMode = .single
                }
            }
        }
        Card(title: "Của bạn", footer: "Ảnh, ảnh động hoặc video. Ảnh Live Photo: xuất phần video (.mov) từ ứng dụng Ảnh rồi thêm vào đây. Nền được cắt giữa cho vừa dải Touch Bar.") {
            ForEach(user) { b in
                BackdropRow(name: b.name, url: b.url,
                            selected: settings.backgroundMode == .carousel ? editing == b.id : settings.background == b.id,
                            pick: { if settings.backgroundMode == .carousel { editing = b.id } else { settings.background = b.id } },
                            delete: { remove(b) })
            }
            HStack {
                Button { add() } label: { Label("Thêm ảnh hoặc video…", systemImage: "plus") }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
            }
        }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .movie]
        panel.allowsMultipleSelection = true
        panel.message = "Chọn ảnh hoặc video làm nền Touch Bar"
        guard panel.runModal() == .OK else { return }
        var last: Backdrop?
        for u in panel.urls {
            do { last = try Backdrop.importFile(u) } catch { self.error = "Không thêm được \(u.lastPathComponent)" }
        }
        user = Backdrop.user
        if let last { settings.background = last.id }
    }

    /// Chuyển vào Thùng rác (không xoá hẳn) để còn khôi phục được.
    private func remove(_ b: Backdrop) {
        if settings.background == b.id { settings.background = "" }
        settings.crops[b.id] = nil
        try? FileManager.default.trashItem(at: b.url, resultingItemURL: nil)
        user = Backdrop.user
    }
}

/// Một dòng nền: ảnh thu nhỏ đúng tỉ lệ dải Touch Bar, tên, dấu chọn.
struct BackdropRow: View {
    let name: String
    let url: URL?
    let selected: Bool
    let pick: () -> Void
    /// Có thì hiện nút xoá (nền người dùng thêm).
    var delete: (() -> Void)? = nil
    @State private var thumb: NSImage?
    @State private var confirm = false

    var body: some View {
        HStack {
            row
            if let delete {
                Button { confirm = true } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
                    .help("Xoá ảnh này")
                    .confirmationDialog("Xoá \"\(name)\"?", isPresented: $confirm) {
                        Button("Chuyển vào Thùng rác", role: .destructive, action: delete)
                    } message: { Text("Ảnh được chuyển vào Thùng rác, khôi phục lại được.") }
            }
        }
    }

    private var row: some View {
        Button(action: pick) {
            HStack(spacing: 12) {
                ZStack {
                    Color.black
                    if let thumb { Image(nsImage: thumb).resizable().scaledToFill() }
                }
                .frame(width: 360, height: 20)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
                Text(name)
                Spacer()
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .task(id: url) { thumb = await Self.thumbnail(url) }
    }

    static func thumbnail(_ url: URL?) async -> NSImage? {
        guard let url else { return nil }
        // Nền có sẵn kèm ảnh xem trước cùng tên
        let jpg = url.deletingPathExtension().appendingPathExtension("jpg")
        if url.pathExtension == "mp4", let img = ImageLoad.thumbnail(jpg, maxPixel: 720) { return NSImage(cgImage: img, size: .zero) }
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true {
            let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 720, height: 720)
            guard let cg = try? await gen.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image else { return nil }
            return NSImage(cgImage: cg, size: .zero)
        }
        // Ảnh xem trước nhỏ: không giải mã nguyên ảnh gốc
        return ImageLoad.thumbnail(url, maxPixel: 720).map { NSImage(cgImage: $0, size: .zero) }
    }
}

// MARK: Cử chỉ

struct GesturesPage: View {
    @ObservedObject var settings = Settings.shared

    var body: some View {
        Card(title: "Vuốt khi đang hiện lời bài hát",
             footer: "Ở chế độ Đồng hồ và Code, vuốt hai chiều luôn đổi kiểu hiển thị: sang trái là chế độ kế tiếp, sang phải là chế độ trước. Vuốt được trên cả thanh.") {
            Text("Từ phải sang trái").font(.subheadline.weight(.medium))
            Picker("", selection: $settings.swipeLeftAction) {
                Text("Đổi kiểu hiển thị (chế độ kế tiếp)").tag(Settings.SwipeLeftAction.switchMode)
                Text("Sang bài tiếp theo").tag(Settings.SwipeLeftAction.nextTrack)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Divider()
            Text("Từ trái sang phải").font(.subheadline.weight(.medium))
            Picker("", selection: $settings.swipeRightAction) {
                Text("Về bài trước").tag(Settings.SwipeRightAction.previousTrack)
                Text("Đổi kiểu hiển thị (chế độ trước)").tag(Settings.SwipeRightAction.switchMode)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        }
        Card(title: "Các cử chỉ khác") {
            gesture("Chạm vào đĩa hoặc lời", "Dừng / phát tiếp")
            gesture("Chạm 2 lần", "Sang bài tiếp theo")
            gesture("Kéo ngang trên thanh đo âm và thời gian", "Chỉnh lời sớm / trễ (0,5 giây mỗi nấc)")
            gesture("Chạm › ở mép phải", "Trả lại Touch Bar mặc định")
            gesture("Phím ⌃⌥T (Control + Option + T)", "Mở / đóng thanh TouchBar Studio")
        }
    }

    private func gesture(_ what: String, _ does: String) -> some View {
        HStack { Text(what); Spacer(); Text(does).foregroundStyle(.secondary) }
    }
}

// MARK: Nguồn phát

struct SourcesPage: View {
    @ObservedObject var np: NowPlaying

    var body: some View {
        Card(title: "Đang phát", footer: "Khi nhiều nơi cùng phát, mặc định app lấy nguồn bật gần nhất. Chọn một nguồn để giữ cố định; nguồn đó đóng thì app quay về tự chọn.") {
            sourceRow("Tự chọn (nguồn bật gần nhất)", key: nil)
            ForEach(np.playingSources, id: \.key) { s in
                Divider()
                sourceRow(s.label, key: s.key)
            }
            if np.playingSources.isEmpty {
                Text("Không có nguồn nào đang phát").font(.caption).foregroundStyle(.secondary)
            }
        }
        Card(title: "Nguồn hỗ trợ") {
            Text("Trình duyệt: Chrome, Edge, Brave, Arc, Safari")
            Text("Trang: YouTube, YouTube Music, Spotify, SoundCloud, Zing MP3, NhacCuaTui, Apple Music web…")
                .foregroundStyle(.secondary)
            Text("Ứng dụng: Music, Spotify")
        }
    }

    private func sourceRow(_ label: String, key: String?) -> some View {
        Button { np.pin(key) } label: {
            HStack {
                Image(systemName: np.pinnedKey == key ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(np.pinnedKey == key ? Color.accentColor : .secondary)
                Text(label)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Quyền truy cập

private func openPrivacy(_ pane: String) {
    if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(u) }
}

struct PermissionsPage: View {
    var body: some View {
        Card(title: "Đọc bài đang phát trên trình duyệt",
             footer: "Safari: Cài đặt → Nâng cao → bật \"Hiện tính năng cho nhà phát triển web\", rồi menu Phát triển → \"Cho phép JavaScript từ Apple Events\".") {
            Text("Chrome: menu View → Developer → bật \"Allow JavaScript from Apple Events\".")
            Button("Mở cài đặt Tự động hoá") { openPrivacy("Privacy_Automation") }
        }
        Card(title: "Thanh đo âm", footer: "Cần quyền ghi âm thanh hệ thống. App chỉ đọc mức âm lượng, không ghi lại gì.") {
            Button("Mở cài đặt Ghi màn hình & âm thanh") { openPrivacy("Privacy_ScreenCapture") }
        }
        Card(title: "Chế độ Code", footer: "Cần quyền Trợ năng để đọc dòng đang gõ trong trình soạn code.") {
            Button("Mở cài đặt Trợ năng") { openPrivacy("Privacy_Accessibility") }
        }
    }
}

// MARK: Kiểm tra mép

/// Nút bật viền xanh ở rìa vùng vẽ được trên Touch Bar thật.
struct EdgeTestCard: View {
    let ui: BarUI

    var body: some View {
        Card(title: "Kiểm tra mép Touch Bar",
             footer: "Vùng vẽ được của Touch Bar trên máy này là 1004×30 điểm (2008×60 điểm ảnh). Bật kiểm tra: một viền xanh 1 điểm hiện sát rìa ngoài cùng trong 20 giây. Phần đen nằm ngoài viền xanh là mép kính không có điểm ảnh (phần cứng), app không vẽ tới được.") {
            Button { ui.showEdgeTest() } label: { Label("Hiện viền kiểm tra trên Touch Bar", systemImage: "rectangle.dashed") }
        }
    }
}

// MARK: Sắp có

struct ComingSoonPage: View {
    let page: SettingsPage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: page.icon).font(.system(size: 34)).foregroundStyle(.secondary)
            Text(page.title).font(.title2.weight(.semibold))
            Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Đang làm, sẽ có trong bản sau.").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.top, 20)
    }

    private var detail: String {
        switch page {
        case .focus: "Đếm ngược Pomodoro trên Touch Bar, nhắc nghỉ mắt, tự tắt lời bài hát khi đang tập trung."
        case .claude: "Linh vật chạy trên Touch Bar khi bạn đang trò chuyện với Claude."
        case .stickers: "Chọn ảnh, app tự tách chủ thể, thêm viền và chữ thành sticker dán lên Touch Bar."
        case .mascots: "Bộ linh vật pixel: Mochi, Bơ, Mây, Bíp, Lửa, Bọt, và linh vật làm từ ảnh của bạn."
        case .effects: "Hiệu ứng chữ, hạt sáng, sóng nhạc và chuyển cảnh."
        default: ""
        }
    }
}
