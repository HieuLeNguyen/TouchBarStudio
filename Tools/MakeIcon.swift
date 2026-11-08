// Dựng icon app theo khuôn macOS từ ảnh logo gốc (ChatGPT vẽ, icon nằm trên nền trắng).
//   make-icon <ảnh gốc> <ra 1024.png>
// Tìm khung icon trong ảnh (phần khác nền trắng), cắt sát rồi đặt vào lưới icon macOS:
// canvas 1024, thân bo góc 824 cách lề 100, bán kính ~185, bóng đổ mềm phía dưới.
// Tools/make-icon.sh gọi lệnh này rồi xuất đủ cỡ thành Support/AppIcon.icns.
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let src = NSImage(contentsOfFile: args[1])?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    FileHandle.standardError.write(Data("dùng: make-icon <ảnh gốc> <ra 1024.png>\n".utf8)); exit(2)
}
let w = src.width, h = src.height
let rgb = CGColorSpaceCreateDeviceRGB()
let read = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: rgb,
                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
read.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
let px = read.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
let bg = (Int(px[0]), Int(px[1]), Int(px[2]))
func fg(_ x: Int, _ y: Int) -> Bool {
    let i = (y * w + x) * 4
    return abs(Int(px[i]) - bg.0) + abs(Int(px[i + 1]) - bg.1) + abs(Int(px[i + 2]) - bg.2) > 110
}
// Hàng / cột có nhiều điểm khác nền = thuộc thân icon (bỏ bóng mờ, vụn lẻ)
var rows: [Int] = [], cols: [Int] = []
for y in 0..<h { var c = 0; for x in stride(from: 0, to: w, by: 2) where fg(x, y) { c += 1 }; if c > w / 10 { rows.append(y) } }
for x in 0..<w { var c = 0; for y in stride(from: 0, to: h, by: 2) where fg(x, y) { c += 1 }; if c > h / 10 { cols.append(x) } }
guard let top = rows.first, let bottom = rows.last, let left = cols.first, let right = cols.last else {
    FileHandle.standardError.write(Data("không tìm thấy icon trong ảnh\n".utf8)); exit(1)
}
// Cắt vào trong một chút để bỏ mép nền trắng / viền răng cưa
let inset = max(2, (right - left) / 80)
let crop = CGRect(x: left + inset, y: top + inset, width: right - left - inset * 2, height: bottom - top - inset * 2)
guard let art = read.makeImage()?.cropping(to: crop) else { exit(1) }

let size = 1024
let out = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
out.interpolationQuality = .high
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
// Bóng đổ mềm như icon hệ thống
out.saveGState()
out.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: CGColor(gray: 0, alpha: 0.32))
out.addPath(shape); out.setFillColor(CGColor(gray: 0.1, alpha: 1)); out.fillPath()
out.restoreGState()
out.saveGState()
out.addPath(shape); out.clip()
// Phóng nhẹ để mép bo của ảnh gốc nằm ngoài khuôn, góc không lộ nền trắng
let grow: CGFloat = 1.06
out.draw(art, in: body.insetBy(dx: -body.width * (grow - 1) / 2, dy: -body.height * (grow - 1) / 2))
out.restoreGState()
// Viền sáng mảnh phía trong
out.addPath(CGPath(roundedRect: body.insetBy(dx: 1, dy: 1), cornerWidth: 184, cornerHeight: 184, transform: nil))
out.setStrokeColor(CGColor(gray: 1, alpha: 0.18)); out.setLineWidth(2); out.strokePath()

let rep = NSBitmapImageRep(cgImage: out.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
print("✓ \(args[2]) (cắt \(Int(crop.width))×\(Int(crop.height)) từ \(w)×\(h))")
