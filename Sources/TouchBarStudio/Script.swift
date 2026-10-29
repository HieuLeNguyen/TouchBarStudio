import Foundation

/// Chạy AppleScript qua osascript (ổn định hơn NSAppleScript khi gọi từ luồng nền).
enum Script {
    @discardableResult
    static func run(_ source: String, timeout: TimeInterval = 3) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-"]
        let input = Pipe(), output = Pipe()
        p.standardInput = input
        p.standardOutput = output
        p.standardError = FileHandle.nullDevice
        // Chờ tiến trình xong bằng tín hiệu thay vì vòng lặp ngủ 10 ms (đỡ đánh thức CPU 100 lần/giây)
        let done = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in done.signal() }
        do { try p.run() } catch { return nil }
        input.fileHandleForWriting.write(source.data(using: .utf8)!)
        try? input.fileHandleForWriting.close()

        // Đọc kết quả song song để tiến trình không kẹt khi kết quả lớn hơn bộ đệm ống
        final class Box: @unchecked Sendable { var data = Data() }
        let box = Box(), read = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async { box.data = output.fileHandleForReading.readDataToEndOfFile(); read.signal() }
        if done.wait(timeout: .now() + timeout) == .timedOut { p.terminate(); return nil }
        read.wait()
        return String(data: box.data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Đặt chuỗi vào trong dấu ngoặc kép của AppleScript.
    static func quote(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
