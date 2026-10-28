import AppKit
import SwiftUI

/// Bọc giao diện SwiftUI và tự nhận chạm (Touch Bar) hoặc click (cửa sổ xem trước).
///
/// Các vùng từ trái sang phải:
/// - Vùng nhạc (phím esc + đĩa than + lời): chạm = dừng/phát, chạm 2 lần = bài tiếp,
///   vuốt sang phải = bài trước, vuốt sang trái = bài tiếp. Chạm gọn vào phím esc vẫn là esc.
/// - Vùng đồng hồ (đo âm + thời gian): kéo ngang để chỉnh lệch lời.
/// - Mép phải: trả lại Touch Bar mặc định.
final class TouchHostingView: NSHostingView<AnyView> {
    /// Hệ số phóng to (cửa sổ xem trước phóng to nên các vùng chạm cũng lớn theo).
    var scale: CGFloat = 1
    var onEsc: (() -> Void)?
    var onHide: (() -> Void)?
    var onTap: (() -> Void)?
    var onDoubleTap: (() -> Void)?
    var onSwipeRight: (() -> Void)?
    var onSwipeLeft: (() -> Void)?
    /// Kéo ngang trên vùng đồng hồ: mỗi bước +-1 (sang phải = lời chạy trễ hơn).
    var onScrubStep: ((Int) -> Void)?

    private enum Zone { case media, clock, none }

    private var zone = Zone.none
    private var startX: CGFloat = 0
    private var lastX: CGFloat = 0
    private var startedOnEsc = false
    private var handled = false
    private var tapTimer: Timer?
    private var scrubAnchor: CGFloat = 0

    private let swipeDistance: CGFloat = 40
    private let tapSlop: CGFloat = 12
    private let scrubStepPoints: CGFloat = 14

    /// Vùng đồng hồ bắt đầu từ thanh đo âm.
    private static let clockStart = Bar.width - Bar.hideWidth - 250

    required init(rootView: AnyView) {
        super.init(rootView: rootView)
        allowedTouchTypes = [.direct]
    }

    @MainActor required init?(coder: NSCoder) { fatalError() }

    // Touch Bar
    override func touchesBegan(with event: NSEvent) {
        if let t = event.touches(matching: .began, in: self).first { begin(at: t.location(in: self).x) }
    }
    override func touchesMoved(with event: NSEvent) {
        if let t = event.touches(matching: .moved, in: self).first { move(to: t.location(in: self).x) }
    }
    override func touchesEnded(with event: NSEvent) { end() }
    override func touchesCancelled(with event: NSEvent) { zone = .none }

    // Chuột (cửa sổ xem trước)
    override func mouseDown(with event: NSEvent) { begin(at: convert(event.locationInWindow, from: nil).x) }
    override func mouseDragged(with event: NSEvent) { move(to: convert(event.locationInWindow, from: nil).x) }
    override func mouseUp(with event: NSEvent) { end() }

    private func begin(at rawX: CGFloat) {
        let x = rawX / scale
        startX = x
        lastX = x
        handled = false
        if x >= Bar.width - Bar.hideWidth - 4 { zone = .none; onHide?(); return }
        if x >= Self.clockStart { zone = .clock; scrubAnchor = x; return }
        zone = .media
        startedOnEsc = x <= Bar.escWidth + 4
    }

    private func move(to rawX: CGFloat) {
        let x = rawX / scale
        lastX = x
        switch zone {
        case .media:
            guard !handled else { return }
            let dx = x - startX
            if dx >= swipeDistance { handled = true; onSwipeRight?() }
            else if dx <= -swipeDistance { handled = true; onSwipeLeft?() }
        case .clock:
            let steps = Int((x - scrubAnchor) / scrubStepPoints)
            guard steps != 0 else { return }
            scrubAnchor += CGFloat(steps) * scrubStepPoints
            onScrubStep?(steps)
        case .none:
            break
        }
    }

    private func end() {
        defer { zone = .none }
        guard zone == .media, !handled, abs(lastX - startX) < tapSlop else { return }
        if startedOnEsc { onEsc?(); return }
        if let pending = tapTimer, pending.isValid {
            pending.invalidate()
            tapTimer = nil
            onDoubleTap?()
        } else {
            // Hẹn giờ chạy cả khi run loop đang ở chế độ theo dõi chạm
            let t = Timer(timeInterval: 0.26, repeats: false) { [weak self] _ in
                self?.tapTimer = nil
                self?.onTap?()
            }
            RunLoop.main.add(t, forMode: .common)
            tapTimer = t
        }
    }
}
