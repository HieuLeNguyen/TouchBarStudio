import AppKit

// Kiểm tra tìm lời từ dòng lệnh, chỉ in số câu tìm được:
// TouchBarStudio --test-lyrics "Tên bài" "Ca sĩ" 256
if let i = CommandLine.arguments.firstIndex(of: "--test-lyrics"), CommandLine.arguments.count > i + 3 {
    let a = CommandLine.arguments
    let sem = DispatchSemaphore(value: 0)
    Task {
        let r = await LyricsService().lyrics(title: a[i + 1], artist: a[i + 2], duration: Double(a[i + 3]) ?? 0)
        print("lines=\(r.lines.count) failed=\(r.failed)")
        sem.signal()
    }
    sem.wait()
    usleep(300_000) // chờ ghi xong log
    exit(0)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
