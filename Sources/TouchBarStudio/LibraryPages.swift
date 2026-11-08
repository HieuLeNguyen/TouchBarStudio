import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

// Các trang Thư viện trong cửa sổ cài đặt: Linh vật, Sticker Studio, Hiệu ứng, chỉnh vùng cắt nền.

private func pickImage(_ message: String) -> URL? {
    let p = NSOpenPanel()
    p.allowedContentTypes = [.image]
    p.message = message
    return p.runModal() == .OK ? p.url : nil
}

// MARK: Linh vật

/// Xem trước một linh vật đang đi, vẽ to để chọn.
struct MascotPreview: View {
    let id: String
    var px: CGFloat = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12)) { ctx in
            Canvas { g, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let step = Int(t * 4) % 2 == 0
                let blink = t.truncatingRemainder(dividingBy: 3.1) < 0.15
                let w = CGFloat(Mascot.cols) * px, h = CGFloat(Mascot.rows) * px
                MascotRenderer.draw(g, id: id, at: CGPoint(x: (size.width - w) / 2, y: (size.height - h) / 2 - (step ? px / 2 : 0)),
                                    px: px, pose: step ? .walkA : .walkB, blink: blink, flip: false)
            }
        }
        .frame(height: CGFloat(Mascot.rows) * px + 10)
    }
}

struct MascotsPage: View {
    @ObservedObject var settings = Settings.shared
    @State private var photoReady = PhotoMascot.grid() != nil
    @State private var error: String?
    @State private var busy = false
    @State private var confirmDelete = false

    private let columns = [GridItem(.adaptive(minimum: 140), spacing: 12)]

    var body: some View {
        Card(title: "Chọn linh vật", footer: "Linh vật chạy trên Touch Bar khi Claude đang trả lời (chế độ Claude).") {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(Mascot.all) { m in tile(id: m.id, name: m.name, blurb: m.blurb) }
                if photoReady { tile(id: "photo", name: "Từ ảnh của bạn", blurb: "Làm từ ảnh bạn chọn") }
            }
        }
        Card(title: "Linh vật từ ảnh của bạn",
             footer: "Chọn ảnh có một chủ thể rõ (thú cưng, đồ vật, người…). App tự tách nền rồi thu thành linh vật pixel 14×10 ô. Ảnh chỉ xử lý trên máy.") {
            HStack {
                Button { makeFromPhoto() } label: { Label(photoReady ? "Đổi ảnh khác…" : "Chọn ảnh…", systemImage: "photo") }
                    .disabled(busy)
                if photoReady {
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Xoá linh vật này", systemImage: "trash") }
                        .disabled(busy)
                        .confirmationDialog("Xoá linh vật làm từ ảnh?", isPresented: $confirmDelete) {
                            Button("Chuyển vào Thùng rác", role: .destructive) {
                                PhotoMascot.remove()
                                photoReady = false
                            }
                        } message: { Text("Ảnh linh vật được chuyển vào Thùng rác, khôi phục lại được. Đang dùng linh vật này thì app quay về Mochi.") }
                }
                if busy { ProgressView().controlSize(.small) }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
            }
        }
    }

    private func tile(id: String, name: String, blurb: String) -> some View {
        Button { settings.mascot = id } label: {
            VStack(spacing: 6) {
                MascotPreview(id: id)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.black))
                Text(name).font(.body.weight(.semibold))
                Text(blurb).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 10).strokeBorder(settings.mascot == id ? Color.accentColor : Color.primary.opacity(0.1),
                                                                        lineWidth: settings.mascot == id ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func makeFromPhoto() {
        guard let url = pickImage("Chọn ảnh để làm linh vật") else { return }
        busy = true
        error = nil
        Task.detached {
            do {
                _ = try PhotoMascot.make(from: url)
                await MainActor.run { busy = false; photoReady = true; settings.mascot = "photo" }
            } catch {
                let msg = error.localizedDescription
                await MainActor.run { busy = false; self.error = msg }
            }
        }
    }
}

// MARK: Sticker Studio

struct StickerStudioPage: View {
    @ObservedObject var settings = Settings.shared
    @State private var subject: CGImage?
    @State private var border: Double = 3
    @State private var borderColor = Color.white
    @State private var text = ""
    @State private var textColor = Color.white
    @State private var library = Sticker.all
    @State private var error: String?
    @State private var busy = false
    @State private var pendingDelete: URL?

    var body: some View {
        Card(title: "Tạo sticker",
             footer: "Chọn ảnh, app tự tách chủ thể khỏi nền (như \"nhấc chủ thể\" trong Ảnh), thêm viền và chữ. Ảnh chỉ xử lý trên máy.") {
            HStack {
                Button { pick() } label: { Label(subject == nil ? "Chọn ảnh…" : "Đổi ảnh…", systemImage: "photo.badge.plus") }.disabled(busy)
                if busy { ProgressView().controlSize(.small) }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
            }
            if subject != nil {
                // Xem trước trên nền đen đúng chiều cao Touch Bar (phóng 2 lần cho dễ nhìn)
                HStack {
                    if let img = rendered { Image(nsImage: NSImage(cgImage: img, size: NSSize(width: CGFloat(img.width) / 2, height: 30)))
                        .resizable().interpolation(.high).frame(width: CGFloat(img.width), height: 60) }
                    Spacer()
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black))
                HStack {
                    Text("Viền")
                    Slider(value: $border, in: 0...6, step: 1).frame(width: 160)
                    ColorPicker("", selection: $borderColor, supportsOpacity: false).labelsHidden()
                    Spacer()
                }
                HStack {
                    TextField("Chữ trên sticker (không bắt buộc)", text: $text).textFieldStyle(.roundedBorder).frame(maxWidth: 280)
                    ColorPicker("", selection: $textColor, supportsOpacity: false).labelsHidden()
                    Spacer()
                    Button("Lưu và dán lên Touch Bar") { save() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        Card(title: "Sticker của bạn", footer: "Bấm một sticker để dán / bỏ dán. Sticker nằm trên nền, sau chữ, nên không che lời bài hát. Nút thùng rác dưới mỗi sticker để xoá.") {
            if library.isEmpty {
                Text("Chưa có sticker nào").foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(library, id: \.self) { url in
                            VStack(spacing: 4) {
                                Button { settings.sticker = settings.sticker == url.lastPathComponent ? "" : url.lastPathComponent } label: {
                                    Image(nsImage: NSImage(contentsOf: url) ?? NSImage())
                                        .resizable().aspectRatio(contentMode: .fit).frame(height: 40)
                                        .padding(6)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black))
                                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(settings.sticker == url.lastPathComponent ? Color.accentColor : .clear, lineWidth: 2))
                                }
                                .buttonStyle(.plain)
                                .contextMenu { Button("Xoá sticker…", role: .destructive) { pendingDelete = url } }
                                Button { pendingDelete = url } label: { Image(systemName: "trash") }
                                    .buttonStyle(.borderless)
                                    .help("Xoá sticker này")
                            }
                        }
                    }
                }
                .confirmationDialog("Xoá sticker này?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
                    Button("Chuyển vào Thùng rác", role: .destructive) {
                        if let u = pendingDelete { Sticker.remove(u); library = Sticker.all }
                        pendingDelete = nil
                    }
                } message: { Text("Sticker được chuyển vào Thùng rác, khôi phục lại được.") }
                HStack {
                    Text("Vị trí")
                    Slider(value: $settings.stickerX, in: 0...1)
                    Button("Bỏ dán") { settings.sticker = "" }.disabled(settings.sticker.isEmpty)
                }
            }
        }
    }

    private var rendered: CGImage? {
        guard let subject else { return nil }
        return Sticker.render(subject, border: border, borderColor: NSColor(borderColor), text: text, textColor: NSColor(textColor))
    }

    private func pick() {
        guard let url = pickImage("Chọn ảnh để làm sticker") else { return }
        busy = true
        error = nil
        Task.detached {
            do {
                let cut = try SubjectLift.cutout(url)
                await MainActor.run { subject = cut; busy = false }
            } catch {
                let msg = error.localizedDescription
                await MainActor.run { self.error = msg; busy = false }
            }
        }
    }

    private func save() {
        guard let img = rendered else { return }
        do {
            let url = try Sticker.save(img)
            library = Sticker.all
            settings.sticker = url.lastPathComponent
        } catch { self.error = "Không lưu được sticker" }
    }
}

// MARK: Hiệu ứng

extension Notification.Name {
    /// Nút Xem thử hiệu ứng sạc (object: true = cắm, false = rút).
    static let previewCharge = Notification.Name("TouchBarStudio.previewCharge")
}

struct EffectsPage: View {
    @ObservedObject var settings = Settings.shared

    var body: some View {
        Card(title: "Chuyển cảnh", footer: "Cách câu hát mới và chế độ mới xuất hiện.") {
            Picker("", selection: $settings.transition) {
                Text("Lật hộp").tag(Settings.Transition.cube)
                Text("Trượt lên").tag(Settings.Transition.slide)
                Text("Mờ dần").tag(Settings.Transition.fade)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        Card(title: "Hoà vào viền Touch Bar",
             footer: "Bo góc hình và làm tối dần ở mép cho liền với viền kính đen quanh Touch Bar. Chỉ phủ lên nền, chữ vẫn sáng rõ.") {
            HStack {
                Text("Độ tối mép")
                Slider(value: $settings.edgeFade, in: 0...1)
                Text(settings.edgeFade == 0 ? "Tắt" : "\(Int(settings.edgeFade * 100))%").monospacedDigit().frame(width: 44, alignment: .trailing)
            }
        }
        Card(title: "Trang trí nền", footer: "Hạt sáng và nhịp nền tốn thêm một chút CPU khi Touch Bar đang hiện.") {
            ToggleRow(title: "Hạt sáng", detail: "Những đốm sáng nhỏ trôi chậm, lấp lánh", isOn: $settings.particles)
            ToggleRow(title: "Nền theo nhịp", detail: "Nền ửng sáng theo tiếng trống (cần quyền ghi âm thanh hệ thống như thanh đo âm)",
                      isOn: $settings.beatPulse)
        }
        Card(title: "Cắm sạc", footer: "Đọc trạng thái nguồn điện của macOS, không cần cấp quyền. Touch Bar đang tắt thanh custom thì hiệu ứng vẫn hiện rồi tự trả lại.") {
            ToggleRow(title: "Hiệu ứng khi cắm / rút sạc",
                      detail: "Pin đầy dần, tia sét và dòng điện chạy khi cắm; mức pin còn lại khi rút",
                      isOn: $settings.chargeEffect)
            HStack {
                Spacer()
                Button("Xem thử cắm sạc") { NotificationCenter.default.post(name: .previewCharge, object: true) }
                Button("Xem thử rút sạc") { NotificationCenter.default.post(name: .previewCharge, object: false) }
            }
        }
    }
}

// MARK: Chỉnh vùng cắt nền

/// Ảnh gốc của nền, khung đúng tỉ lệ Touch Bar để kéo chọn vùng hiện; phóng to để lấy vùng nhỏ hơn.
struct CropEditor: View {
    let backdrop: Backdrop
    /// Kích thước vùng hiện (cả thanh, hoặc một ô của băng chuyền).
    var target = CGSize(width: Bar.width, height: Bar.height)
    @ObservedObject var settings = Settings.shared
    @State private var thumb: NSImage?
    @State private var start: Crop?

    var body: some View {
        let crop = settings.crop(for: backdrop.id)
        VStack(alignment: .leading, spacing: 10) {
            if let thumb {
                GeometryReader { geo in
                    let size = fit(thumb.size, in: geo.size)
                    let r = Crop.rect(media: thumb.size, bar: target, crop: crop)
                    let box = CGRect(x: r.minX * size.width, y: r.minY * size.height, width: r.width * size.width, height: r.height * size.height)
                    ZStack(alignment: .topLeading) {
                        Image(nsImage: thumb).resizable().frame(width: size.width, height: size.height)
                        // Làm tối phần bị cắt bỏ, khung sáng là phần hiện trên Touch Bar
                        Path { p in
                            p.addRect(CGRect(origin: .zero, size: size))
                            p.addRect(box)
                        }
                        .fill(Color.black.opacity(0.6), style: FillStyle(eoFill: true))
                        Rectangle().strokeBorder(Color.accentColor, lineWidth: 2)
                            .frame(width: box.width, height: max(4, box.height))
                            .offset(x: box.minX, y: box.minY)
                    }
                    .frame(width: size.width, height: size.height)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            let s = start ?? crop
                            if start == nil { start = crop }
                            var c = s
                            c.x = s.x + Double(v.translation.width / size.width)
                            c.y = s.y + Double(v.translation.height / size.height)
                            settings.setCrop(clamped(c, media: thumb.size), for: backdrop.id)
                        }
                        .onEnded { _ in start = nil })
                }
                .frame(height: 300)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
            HStack {
                Image(systemName: "minus.magnifyingglass")
                Slider(value: Binding(get: { crop.zoom }, set: { z in
                    var c = crop; c.zoom = z
                    settings.setCrop(clamped(c, media: thumb?.size ?? .zero), for: backdrop.id)
                }), in: 1...6)
                Image(systemName: "plus.magnifyingglass")
                Button("Đặt lại") { settings.setCrop(Crop(), for: backdrop.id) }
            }
            Text("Kéo khung trên ảnh để chọn phần hiện trên Touch Bar; kéo thanh để phóng to. Xem ngay ở khung Touch Bar phía trên.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task(id: backdrop.id) { thumb = await Self.original(backdrop) }
    }

    /// Ảnh vừa khung, giữ tỉ lệ.
    private func fit(_ img: CGSize, in box: CGSize) -> CGSize {
        guard img.width > 0, img.height > 0 else { return box }
        let s = min(box.width / img.width, box.height / img.height)
        return CGSize(width: img.width * s, height: img.height * s)
    }

    /// Giữ tâm trong phạm vi để khung không ra ngoài ảnh (khỏi phải kéo ngược lại).
    private func clamped(_ c: Crop, media: CGSize) -> Crop {
        let r = Crop.rect(media: media, bar: target, crop: c)
        return Crop(x: Double(r.midX), y: Double(r.midY), zoom: c.zoom)
    }

    /// Ảnh gốc (ảnh) hoặc một khung hình (video) để chỉnh.
    static func original(_ b: Backdrop) async -> NSImage? {
        if b.isVideo {
            let gen = AVAssetImageGenerator(asset: AVURLAsset(url: b.url))
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 1400, height: 1400)
            guard let cg = try? await gen.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image else { return nil }
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
        guard let src = CGImageSourceCreateWithURL(b.url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                   kCGImageSourceThumbnailMaxPixelSize: 1400,
                                                                   kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}
