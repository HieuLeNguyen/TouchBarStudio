import AppKit
import CoreImage
import Vision

/// Tách chủ thể khỏi nền ảnh bằng Vision (giống "nhấc chủ thể" của Ảnh trên macOS).
enum SubjectLift {
    enum Failure: LocalizedError {
        case unreadable, noSubject
        var errorDescription: String? {
            switch self {
            case .unreadable: "Không đọc được ảnh"
            case .noSubject: "Không tìm thấy chủ thể trong ảnh"
            }
        }
    }

    /// Ảnh chủ thể đã bỏ nền, cắt sát khung chủ thể.
    static func cutout(_ url: URL) throws -> CGImage {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldAllowFloat: false] as CFDictionary) else {
            throw Failure.unreadable
        }
        return try cutout(img)
    }

    static func cutout(_ img: CGImage) throws -> CGImage {
        let req = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: img)
        try handler.perform([req])
        guard let obs = req.results?.first, !obs.allInstances.isEmpty else { throw Failure.noSubject }
        let buf = try obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler, croppedToInstancesExtent: true)
        let ci = CIImage(cvPixelBuffer: buf)
        guard let out = CIContext().createCGImage(ci, from: ci.extent) else { throw Failure.noSubject }
        return out
    }
}
