import AppKit
import SwiftUI

/// Kiểu chữ vẽ trên thanh: cỡ, độ đậm, kiểu (thường / bo tròn / đơn cách), số đều nhau.
struct BarFont: Hashable {
    enum Design: Hashable { case normal, rounded, mono }
    var size: CGFloat
    var weight: NSFont.Weight = .regular
    var design = Design.normal
    var monoDigits = false

    var nsFont: NSFont {
        switch design {
        case .mono: return .monospacedSystemFont(ofSize: size, weight: weight)
        case .normal, .rounded:
            var f = monoDigits ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
            if design == .rounded, let d = f.fontDescriptor.withDesign(.rounded) { f = NSFont(descriptor: d, size: size) ?? f }
            return f
        }
    }
}

/// Chữ đã dàn sẵn thành ảnh (2x), dùng lại giữa các khung hình.
///
/// Dàn chữ (typesetting) là phần tốn CPU nhất khi Canvas vẽ lại 30 lần/giây: cùng một câu
/// "Claude đang suy nghĩ…" bị dàn lại từ đầu mỗi khung. Ở đây mỗi câu chỉ dàn một lần, các khung
/// sau chỉ vẽ lại ảnh (rất nhẹ). Bóng chữ của `readable()` vẫn áp lên ảnh như với chữ thường.
enum TextCache {
    private struct Key: Hashable { let text: String; let font: BarFont; let rgba: [CGFloat] }
    nonisolated(unsafe) private static var cache: [Key: (image: Image, size: CGSize)] = [:]
    static let scale: CGFloat = 2

    static func entry(_ text: String, _ font: BarFont, _ color: Color) -> (image: Image, size: CGSize) {
        let ns = NSColor(color).usingColorSpace(.deviceRGB) ?? .white
        let key = Key(text: text, font: font, rgba: [ns.redComponent, ns.greenComponent, ns.blueComponent, ns.alphaComponent])
        if let e = cache[key] { return e }
        // Đồng hồ / thời gian đổi liên tục: giữ bộ đệm nhỏ, đầy thì làm lại từ đầu
        if cache.count > 160 { cache.removeAll(keepingCapacity: true) }

        let str = NSAttributedString(string: text, attributes: [.font: font.nsFont, .foregroundColor: ns])
        let sz = str.size()
        let size = CGSize(width: ceil(sz.width), height: ceil(sz.height))
        let w = max(1, Int(size.width * scale)), h = max(1, Int(size.height * scale))
        var image = Image(decorative: CGImage.empty, scale: scale)
        if let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.scaleBy(x: scale, y: scale)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            str.draw(at: .zero)
            NSGraphicsContext.restoreGraphicsState()
            if let cg = ctx.makeImage() { image = Image(decorative: cg, scale: scale) }
        }
        cache[key] = (image, size)
        return (image, size)
    }
}

private extension CGImage {
    static let empty: CGImage = {
        let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }()
}

extension GraphicsContext {
    /// Vẽ chữ qua bộ đệm ảnh tại `p` theo điểm neo `anchor`; trả về độ rộng chữ.
    @discardableResult
    func drawText(_ text: String, _ font: BarFont, _ color: Color, at p: CGPoint, anchor: UnitPoint = .leading) -> CGFloat {
        let e = TextCache.entry(text, font, color)
        // Làm tròn theo điểm ảnh (2x) cho chữ sắc nét
        let x = ((p.x - e.size.width * anchor.x) * 2).rounded() / 2
        let y = ((p.y - e.size.height * anchor.y) * 2).rounded() / 2
        draw(e.image, in: CGRect(x: x, y: y, width: e.size.width, height: e.size.height))
        return e.size.width
    }

    /// Độ rộng chữ (dùng bộ đệm, không dàn lại).
    func textWidth(_ text: String, _ font: BarFont) -> CGFloat {
        TextCache.entry(text, font, .white).size.width
    }
}
