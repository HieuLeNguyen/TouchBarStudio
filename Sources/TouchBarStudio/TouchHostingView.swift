import AppKit
import SwiftUI

/// Nhận diện chạm / vuốt trên thanh, tách khỏi giao diện để kiểm thử (xem Tests/).
///
/// Các vùng từ trái sang phải:
/// - Vùng nhạc (đĩa than + lời): chạm = dừng/phát, chạm 2 lần = bài tiếp,
///   vuốt sang phải = bài trước, vuốt sang trái = bài tiếp.
/// - Vùng đồng hồ (đo âm + thời gian): kéo ngang để chỉnh lệch lời.
/// - Mép phải: chạm rồi nhấc tay (không trượt) để trả lại Touch Bar mặc định; trượt từ đây là vuốt bình thường.
struct BarGesture {
    enum Action: Equatable { case hide, tap, swipeLeft, swipeRight, scrub(Int) }
    private enum Zone { case media, clock, hide, none }

    var width: CGFloat = Bar.width
    var hideWidth: CGFloat = Bar.hideWidth
    static let swipeDistance: CGFloat = 40
    static let tapSlop: CGFloat = 12
    static let scrubStepPoints: CGFloat = 14

    private var zone = Zone.none
    private var startX: CGFloat = 0
    private var lastX: CGFloat = 0
    private var handled = false
    private var scrubAnchor: CGFloat = 0

    /// Vùng đồng hồ bắt đầu từ thanh đo âm.
    private var clockStart: CGFloat { width - hideWidth - 250 }

    mutating func begin(at x: CGFloat, scrubEnabled: Bool) {
        startX = x
        lastX = x
        handled = false
        // Không ẩn ngay khi chạm: vuốt sang trái hay bắt đầu từ mép phải, ẩn ngay thì một cú vuốt là mất thanh
        if x >= width - hideWidth - 4 { zone = .hide; return }
        if x >= clockStart && scrubEnabled { zone = .clock; scrubAnchor = x; return }
        zone = .media
    }

    mutating func move(to x: CGFloat) -> Action? {
        lastX = x
        switch zone {
        case .media:
            guard !handled else { return nil }
            let dx = x - startX
            if dx >= Self.swipeDistance { handled = true; return .swipeRight }
            if dx <= -Self.swipeDistance { handled = true; return .swipeLeft }
            return nil
        case .clock:
            let steps = Int((x - scrubAnchor) / Self.scrubStepPoints)
            guard steps != 0 else { return nil }
            scrubAnchor += CGFloat(steps) * Self.scrubStepPoints
            return .scrub(steps)
        case .hide:
            // Trượt khỏi chỗ chạm: không phải bấm ›, xử lý như vuốt trên vùng nhạc
            guard abs(x - startX) >= Self.tapSlop else { return nil }
            zone = .media
            return move(to: x)
        case .none:
            return nil
        }
    }

    mutating func end() -> Action? {
        defer { zone = .none }
        if zone == .hide { return .hide }
        guard zone == .media, !handled, abs(lastX - startX) < Self.tapSlop else { return nil }
        return .tap
    }

    mutating func cancel() { zone = .none }
}

/// Bọc giao diện SwiftUI và tự nhận chạm (Touch Bar) hoặc click (cửa sổ xem trước).
final class TouchHostingView: NSHostingView<AnyView> {
    /// Hệ số phóng to (cửa sổ xem trước phóng to nên các vùng chạm cũng lớn theo).
    var scale: CGFloat = 1
    var onHide: (() -> Void)?
    var onTap: (() -> Void)?
    var onDoubleTap: (() -> Void)?
    var onSwipeRight: (() -> Void)?
    var onSwipeLeft: (() -> Void)?
    /// Kéo ngang trên vùng đồng hồ: mỗi bước +-1 (sang phải = lời chạy trễ hơn).
    var onScrubStep: ((Int) -> Void)?
    /// Vùng kéo chỉnh lệch lời có đang dùng không (chỉ khi hiện lời); không thì vùng đó vuốt như vùng nhạc.
    var scrubEnabled: () -> Bool = { true }

    private var gesture = BarGesture()
    private var tapTimer: Timer?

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
    override func touchesEnded(with event: NSEvent) { perform(gesture.end()) }
    override func touchesCancelled(with event: NSEvent) { gesture.cancel() }

    // Chuột (cửa sổ xem trước)
    override func mouseDown(with event: NSEvent) { begin(at: convert(event.locationInWindow, from: nil).x) }
    override func mouseDragged(with event: NSEvent) { move(to: convert(event.locationInWindow, from: nil).x) }
    override func mouseUp(with event: NSEvent) { perform(gesture.end()) }

    private func begin(at rawX: CGFloat) { gesture.begin(at: rawX / scale, scrubEnabled: scrubEnabled()) }
    private func move(to rawX: CGFloat) { perform(gesture.move(to: rawX / scale)) }

    private func perform(_ action: BarGesture.Action?) {
        switch action {
        case .hide: onHide?()
        case .swipeLeft: onSwipeLeft?()
        case .swipeRight: onSwipeRight?()
        case .scrub(let n): onScrubStep?(n)
        case .tap: tapped()
        case nil: break
        }
    }

    private func tapped() {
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
