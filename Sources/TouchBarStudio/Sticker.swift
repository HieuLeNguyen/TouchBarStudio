import AppKit
import ImageIO

/// Vùng cắt của ảnh/video nền trên ảnh gốc: tâm (0...1, tính từ góc trên trái) và độ phóng.
struct Crop: Equatable {
    var x = 0.5, y = 0.5, zoom = 1.0

    var array: [Double] { [x, y, zoom] }
    init(x: Double = 0.5, y: Double = 0.5, zoom: Double = 1) { self.x = x; self.y = y; self.zoom = zoom }
    init(_ a: [Double]?) {
        guard let a, a.count == 3 else { return }
        x = a[0]; y = a[1]; zoom = a[2]
    }

    /// Khung cắt (đơn vị 0...1 của ảnh gốc, gốc trên trái) có đúng tỉ lệ dải Touch Bar.
    /// Phóng 1 = lấy hết chiều ngang; tâm bị giữ để khung không ra ngoài ảnh.
    static func rect(media: CGSize, bar: CGSize, crop: Crop) -> CGRect {
        guard media.width > 0, media.height > 0, bar.width > 0, bar.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let barAspect = bar.width / bar.height, mediaAspect = media.width / media.height
        var w = 1 / CGFloat(max(1, crop.zoom))
        var h = w * mediaAspect / barAspect
        // Ảnh còn dẹt hơn cả Touch Bar: lấy hết chiều cao
        if h > 1 { h = 1; w = barAspect / mediaAspect / CGFloat(max(1, crop.zoom)); h = w * mediaAspect / barAspect }
        let cx = min(max(CGFloat(crop.x), w / 2), 1 - w / 2)
        let cy = min(max(CGFloat(crop.y), h / 2), 1 - h / 2)
        return CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
    }
}

/// Đọc ảnh tiết kiệm: chỉ giải mã ở cỡ cần dùng (ImageIO thu nhỏ ngay lúc giải mã),
/// thay vì giải mã nguyên ảnh gốc (ảnh iPhone 12 MP ≈ 48 MB RAM) rồi mới thu nhỏ.
enum ImageLoad {
    /// Cỡ điểm ảnh đã xoay theo EXIF (ảnh dọc chụp từ iPhone).
    static func pixelSize(_ url: URL) -> CGSize? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let o = p[kCGImagePropertyOrientation] as? Int ?? 1
        return o >= 5 ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
    }

    /// Ảnh có cạnh dài nhất không quá `maxPixel` (không phóng to ảnh nhỏ), đã xoay đúng chiều.
    static func thumbnail(_ url: URL, maxPixel: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixel),
                                                            kCGImageSourceCreateThumbnailWithTransform: true,
                                                            kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    /// Đúng vùng cắt của ảnh, đúng cỡ `pixels`: chỉ giải mã đủ nét cho vùng đó rồi vẽ vào ảnh nhỏ.
    /// Kết quả cho thanh 2008×60 chỉ ~0,5 MB dù ảnh gốc lớn cỡ nào.
    static func cropped(_ url: URL, crop: Crop, pixels: CGSize) -> CGImage? {
        guard pixels.width >= 1, pixels.height >= 1, let full = pixelSize(url), full.width > 0 else { return nil }
        let r = Crop.rect(media: full, bar: pixels, crop: crop)
        // Vùng cắt rộng r.width của ảnh gốc phải đủ `pixels.width` điểm ảnh
        let f = min(1, pixels.width / max(1, r.width * full.width))
        let longSide = max(full.width, full.height)
        guard let img = thumbnail(url, maxPixel: Int((longSide * f).rounded(.up)) + 2) else { return nil }
        let W = CGFloat(img.width), H = CGFloat(img.height)
        let px = CGRect(x: r.minX * W, y: r.minY * H, width: r.width * W, height: r.height * H).integral
            .intersection(CGRect(x: 0, y: 0, width: W, height: H))
        guard let cut = img.cropping(to: px) else { return nil }
        let w = Int(pixels.width.rounded()), h = Int(pixels.height.rounded())
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cut, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }
}

/// Sticker: chủ thể đã tách nền + viền + chữ, cao vừa Touch Bar (60 px = 30 điểm).
enum Sticker {
    static let pixelHeight = 60

    static var folder: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TouchBarStudio/Stickers")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static var all: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "png" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Sticker đã lưu theo tên tệp (không liệt kê cả thư mục mỗi lần vẽ; tên lạ như "../x" bị bỏ).
    static func url(named name: String) -> URL? {
        guard !name.isEmpty, name == (name as NSString).lastPathComponent, name.hasSuffix(".png") else { return nil }
        let u = folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    /// Ghép sticker: chủ thể co về chiều cao Touch Bar, viền dày `border` px quanh hình, chữ bên phải có viền cùng màu.
    static func render(_ subject: CGImage, border: CGFloat, borderColor: NSColor, text: String, textColor: NSColor) -> CGImage? {
        let H = CGFloat(pixelHeight)
        let inner = H - border * 2 - 2
        let scale = inner / CGFloat(subject.height)
        let sw = (CGFloat(subject.width) * scale).rounded(), sh = inner.rounded()

        let font = NSFont.systemFont(ofSize: 26, weight: .heavy).rounded
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor]
        let str = NSAttributedString(string: text, attributes: attrs)
        let tw = text.isEmpty ? 0 : ceil(str.size().width) + border * 2 + 8
        let W = Int(sw + border * 2 + 2 + tw)

        guard let ctx = CGContext(data: nil, width: W, height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        let rect = CGRect(x: border + 1, y: (H - sh) / 2, width: sw, height: sh)

        // Viền: vẽ bóng hình chủ thể tô màu viền, xoay vòng quanh theo bán kính `border`
        if border > 0, let mask = tinted(subject, borderColor) {
            for i in 0..<24 {
                let a = Double(i) / 24 * 2 * .pi
                ctx.draw(mask, in: rect.offsetBy(dx: CGFloat(cos(a)) * border, dy: CGFloat(sin(a)) * border))
            }
            ctx.draw(mask, in: rect)
        }
        ctx.draw(subject, in: rect)

        if !text.isEmpty {
            let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = ns
            let origin = CGPoint(x: rect.maxX + border + 8, y: (H - str.size().height) / 2 + 1)
            if border > 0 {
                // Viền chữ: vẽ chữ dày bằng nét, rồi chữ màu lên trên
                let stroke = NSAttributedString(string: text, attributes: [.font: font, .strokeColor: borderColor,
                                                                           .strokeWidth: -Double(border) * 2.2, .foregroundColor: borderColor])
                stroke.draw(at: origin)
            }
            str.draw(at: origin)
            NSGraphicsContext.restoreGraphicsState()
        }
        return ctx.makeImage()
    }

    /// Hình chủ thể nhưng tô kín một màu (giữ độ trong suốt) để làm viền.
    private static func tinted(_ img: CGImage, _ color: NSColor) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let r = CGRect(x: 0, y: 0, width: img.width, height: img.height)
        ctx.clip(to: r, mask: img)
        ctx.setFillColor(color.cgColor)
        ctx.fill(r)
        return ctx.makeImage()
    }

    /// Xoá sticker: vào Thùng rác (khôi phục được); đang dán thì bỏ dán.
    @MainActor static func remove(_ url: URL) {
        if Settings.shared.sticker == url.lastPathComponent { Settings.shared.sticker = "" }
        try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    static func save(_ img: CGImage) throws -> URL {
        let url = folder.appendingPathComponent("sticker-\(Int(Date().timeIntervalSince1970 * 1000)).png")
        try NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?.write(to: url)
        return url
    }
}

private extension NSFont {
    var rounded: NSFont {
        guard let d = fontDescriptor.withDesign(.rounded) else { return self }
        return NSFont(descriptor: d, size: pointSize) ?? self
    }
}

/// Băng chuyền ảnh nền: chia độ rộng theo số ảnh và tính độ dời theo thời gian.
enum Carousel {
    /// Độ rộng một ô: 1 ảnh phủ cả thanh, nhiều ảnh chia đều, nhưng không hẹp hơn ~1/4 thanh.
    static func tileWidth(count: Int, barWidth: CGFloat) -> CGFloat {
        guard count > 0 else { return barWidth }
        return max(barWidth / CGFloat(count), min(barWidth, 240))
    }

    /// Độ dời sang trái (0..<cả vòng) tại thời điểm `t`, chạy đều và nối vòng liền.
    static func shift(count: Int, tile: CGFloat, speed: Double, time t: Double) -> CGFloat {
        let loop = CGFloat(count) * tile
        guard loop > 0, speed > 0 else { return 0 }
        return CGFloat((t * speed).truncatingRemainder(dividingBy: Double(loop)))
    }
}
