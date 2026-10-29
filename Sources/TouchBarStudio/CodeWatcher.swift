import AppKit
import ApplicationServices

/// Đọc dòng code đang có con trỏ trong trình soạn code đang mở (Xcode, VS Code, Cursor…)
/// qua Accessibility. Chỉ chạy khi một trình soạn code đang ở trước mặt.
@MainActor
final class CodeWatcher: ObservableObject {
    /// Đang gõ code gần đây: Touch Bar chuyển sang chế độ code.
    @Published private(set) var active = false
    @Published private(set) var line = ""
    @Published private(set) var lineNumber: Int?
    @Published private(set) var column = 0
    @Published private(set) var fileName = ""
    @Published private(set) var language = Language.plain
    @Published private(set) var editorName = ""
    /// Lần cuối nội dung dòng hoặc con trỏ thay đổi.
    @Published private(set) var lastChange = Date.distantPast
    /// Trình soạn code đang mở nhưng chưa có quyền Trợ năng.
    @Published private(set) var needsPermission = false

    static let editors: [String: String] = [
        "com.apple.dt.Xcode": "Xcode",
        "com.microsoft.VSCode": "VS Code",
        "com.microsoft.VSCodeInsiders": "VS Code",
        "com.todesktop.230313mzl4w4u92": "Cursor",
        "dev.zed.Zed": "Zed",
        "com.sublimetext.4": "Sublime Text",
        "com.jetbrains.intellij": "IntelliJ",
        "com.google.android.studio": "Android Studio",
    ]

    /// Hết gõ quá chừng này giây thì trả Touch Bar về chế độ nhạc.
    private let idleTimeout: TimeInterval = 20
    private var timer: Timer?
    private var lastKey = ""
    private var lastStatusScan = Date.distantPast
    private var promptedPermission = false

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 0.03
    }

    private func tick() {
        // Đã tắt chế độ Code thì không đọc trình soạn thảo (đỡ gọi Accessibility 8 lần/giây)
        guard Settings.shared.isEnabled(.code) else {
            if active { active = false }
            return
        }
        guard let app = NSWorkspace.shared.frontmostApplication,
              let bundle = app.bundleIdentifier, let name = Self.editors[bundle] else {
            if active { active = false }
            return
        }
        guard AXIsProcessTrusted() else {
            needsPermission = true
            if !promptedPermission {
                promptedPermission = true
                let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(opts)
            }
            return
        }
        needsPermission = false
        editorName = name

        let appEl = AXUIElementCreateApplication(app.processIdentifier)
        guard let focused: AXUIElement = Self.attr(appEl, kAXFocusedUIElementAttribute),
              let read = Self.currentLine(focused) else {
            active = active && Date().timeIntervalSince(lastChange) < idleTimeout
            return
        }

        // Tên file: thuộc tính tài liệu của cửa sổ, không có thì lấy từ tiêu đề cửa sổ
        if let win: AXUIElement = Self.attr(appEl, kAXFocusedWindowAttribute) {
            let doc: String? = Self.attr(win, kAXDocumentAttribute)
            let title: String = Self.attr(win, kAXTitleAttribute) ?? ""
            let file = doc.flatMap { URL(string: $0)?.lastPathComponent } ?? Self.fileFromTitle(title)
            if file != fileName {
                fileName = file
                language = Language(fileName: file)
            }
        }

        var lineNo = read.lineNumber
        // VS Code / Cursor chỉ đưa ra vài dòng quanh con trỏ nên số dòng lấy từ thanh trạng thái
        if bundle != "com.apple.dt.Xcode" {
            if Date().timeIntervalSince(lastStatusScan) > 0.5, let win: AXUIElement = Self.attr(appEl, kAXFocusedWindowAttribute) {
                lastStatusScan = Date()
                statusLine = Self.statusBarLine(win)
            }
            lineNo = statusLine
        }

        let key = "\(fileName)|\(read.text)|\(read.column)"
        if key != lastKey {
            lastKey = key
            line = read.text
            column = read.column
            lineNumber = lineNo
            lastChange = Date()
        } else if lineNo != lineNumber {
            lineNumber = lineNo
        }
        let typing = Date().timeIntervalSince(lastChange) < idleTimeout
        if active != typing { active = typing }
    }

    private var statusLine: Int?

    // MARK: Accessibility

    private static func attr<T>(_ el: AXUIElement, _ name: String) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success else { return nil }
        return v as? T
    }

    private static func param<T>(_ el: AXUIElement, _ name: String, _ arg: CFTypeRef) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(el, name as CFString, arg, &v) == .success else { return nil }
        return v as? T
    }

    /// Dòng chứa con trỏ: (nội dung, số dòng tính từ 1, cột).
    private static func currentLine(_ el: AXUIElement) -> (text: String, lineNumber: Int?, column: Int)? {
        var rv: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &rv) == .success,
              let rv, CFGetTypeID(rv) == AXValueGetTypeID() else { return nil }
        var sel = CFRange()
        guard AXValueGetValue(rv as! AXValue, .cfRange, &sel) else { return nil }

        // Cách nhanh: hỏi thẳng dòng của vị trí con trỏ
        if let lineIdx: NSNumber = param(el, kAXLineForIndexParameterizedAttribute, sel.location as CFNumber) {
            var r = CFRange()
            if let rr: AXValue = param(el, kAXRangeForLineParameterizedAttribute, lineIdx),
               AXValueGetValue(rr, .cfRange, &r) {
                var rangeCopy = r
                let rangeVal = AXValueCreate(.cfRange, &rangeCopy)!
                if let s: String = param(el, kAXStringForRangeParameterizedAttribute, rangeVal) {
                    return (s.trimmingCharacters(in: .newlines), lineIdx.intValue + 1, max(0, sel.location - r.location))
                }
            }
        }
        // Cách dự phòng: lấy cả văn bản rồi tự tách dòng
        guard let all: String = attr(el, kAXValueAttribute), all.utf16.count < 400_000 else { return nil }
        let ns = all as NSString
        let loc = min(sel.location, ns.length)
        let lr = ns.lineRange(for: NSRange(location: loc, length: 0))
        let text = ns.substring(with: lr).trimmingCharacters(in: .newlines)
        let lineNo = ns.substring(to: lr.location).reduce(1) { $1 == "\n" ? $0 + 1 : $0 }
        return (text, lineNo, loc - lr.location)
    }

    /// "Ln 42, Col 7" trên thanh trạng thái VS Code / Cursor (duyệt cây giới hạn số nút).
    private static func statusBarLine(_ win: AXUIElement) -> Int? {
        var queue: [AXUIElement] = [win]
        var seen = 0
        let re = try! NSRegularExpression(pattern: #"(?:Ln|Line|Dòng)\s*(\d+),\s*(?:Col|Column|Cột)\s*\d+"#)
        while !queue.isEmpty && seen < 1500 {
            let el = queue.removeFirst()
            seen += 1
            for key in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] {
                if let s: String = attr(el, key), s.count < 60,
                   let m = re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) {
                    return Int((s as NSString).substring(with: m.range(at: 1)))
                }
            }
            if let kids: [AXUIElement] = attr(el, kAXChildrenAttribute) { queue.append(contentsOf: kids) }
        }
        return nil
    }

    private static func fileFromTitle(_ title: String) -> String {
        // "CameraView.swift — collection_camera" (Xcode, VS Code) hoặc "● file.ts - project"
        let first = title.components(separatedBy: CharacterSet(charactersIn: "—–-")).first ?? title
        return first.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "●•")))
    }
}

/// Ngôn ngữ theo đuôi file, dùng để chọn từ khoá tô màu.
enum Language: String {
    case swift, kotlin, java, js, ts, python, go, rust, c, cpp, csharp, ruby, php, shell, html, css, json, yaml, markdown, plain

    init(fileName: String) {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "swift": self = .swift
        case "kt", "kts": self = .kotlin
        case "java": self = .java
        case "js", "jsx", "mjs", "cjs": self = .js
        case "ts", "tsx": self = .ts
        case "py": self = .python
        case "go": self = .go
        case "rs": self = .rust
        case "c", "h", "m": self = .c
        case "cpp", "cc", "hpp", "mm": self = .cpp
        case "cs": self = .csharp
        case "rb": self = .ruby
        case "php": self = .php
        case "sh", "zsh", "bash": self = .shell
        case "html", "htm", "vue", "svelte": self = .html
        case "css", "scss": self = .css
        case "json": self = .json
        case "yml", "yaml": self = .yaml
        case "md": self = .markdown
        default: self = .plain
        }
    }

    var label: String {
        switch self {
        case .js: "JavaScript"
        case .ts: "TypeScript"
        case .cpp: "C++"
        case .csharp: "C#"
        case .plain: "Text"
        default: rawValue.capitalized
        }
    }

    var lineComment: String {
        switch self {
        case .python, .ruby, .shell, .yaml: "#"
        case .html, .css, .json, .markdown, .plain: ""
        default: "//"
        }
    }

    var keywords: Set<String> {
        switch self {
        case .swift:
            ["let", "var", "func", "if", "else", "guard", "return", "for", "in", "while", "switch", "case", "default",
             "struct", "class", "enum", "protocol", "extension", "import", "self", "Self", "true", "false", "nil",
             "private", "fileprivate", "public", "internal", "static", "final", "override", "init", "deinit", "some", "any",
             "async", "await", "try", "throws", "throw", "do", "catch", "where", "weak", "unowned", "lazy", "mutating",
             "inout", "typealias", "associatedtype", "defer", "break", "continue", "@State", "@Published", "@MainActor"]
        case .python:
            ["def", "class", "return", "if", "elif", "else", "for", "while", "in", "import", "from", "as", "with",
             "try", "except", "finally", "raise", "lambda", "yield", "None", "True", "False", "and", "or", "not",
             "is", "pass", "break", "continue", "async", "await", "self", "global", "nonlocal"]
        case .go:
            ["func", "package", "import", "var", "const", "type", "struct", "interface", "map", "chan", "go", "defer",
             "return", "if", "else", "for", "range", "switch", "case", "default", "nil", "true", "false", "select"]
        case .rust:
            ["fn", "let", "mut", "pub", "struct", "enum", "impl", "trait", "use", "mod", "match", "if", "else", "for",
             "in", "while", "loop", "return", "self", "Self", "true", "false", "async", "await", "move", "where", "const"]
        default:
            ["const", "let", "var", "function", "return", "if", "else", "for", "while", "switch", "case", "default",
             "class", "interface", "type", "enum", "import", "export", "from", "new", "this", "true", "false", "null",
             "undefined", "async", "await", "try", "catch", "finally", "throw", "public", "private", "protected",
             "static", "void", "int", "fun", "val", "package", "extends", "implements", "override", "struct",
             "def", "end", "do", "then", "fi", "echo", "include", "using", "namespace", "template", "auto", "break"]
        }
    }
}
