import SwiftUI

/// Bảng màu cú pháp tối, gần giống giao diện tối mặc định của Xcode.
enum CodeColor {
    static let plain = Color(white: 0.92)
    static let keyword = Color(red: 0.99, green: 0.37, blue: 0.64)
    static let string = Color(red: 0.99, green: 0.42, blue: 0.36)
    static let number = Color(red: 0.82, green: 0.75, blue: 0.41)
    static let type = Color(red: 0.36, green: 0.85, blue: 0.80)
    static let call = Color(red: 0.40, green: 0.69, blue: 1.0)
    static var comment: Color { Color(white: Bar.backdropOn ? 0.68 : 0.45) }
    static let caret = Color(red: 0.40, green: 0.69, blue: 1.0)
}

/// Tách một dòng code thành các đoạn có màu. Đơn giản nhưng đủ cho một dòng trên Touch Bar.
enum Highlighter {
    static func tokens(_ line: String, _ lang: Language) -> [(String, Color)] {
        var out: [(String, Color)] = []
        let chars = Array(line)
        var i = 0
        let comment = Array(lang.lineComment)
        let keywords = lang.keywords

        func peek(_ s: [Character]) -> Bool {
            !s.isEmpty && i + s.count <= chars.count && Array(chars[i..<i + s.count]) == s
        }

        while i < chars.count {
            let c = chars[i]
            if peek(comment) || peek(Array("/*")) {
                out.append((String(chars[i...]), CodeColor.comment)); break
            }
            if c == "\"" || c == "'" || c == "`" {
                var j = i + 1
                while j < chars.count && chars[j] != c { j += chars[j] == "\\" ? 2 : 1 }
                j = min(j + 1, chars.count)
                out.append((String(chars[i..<j]), CodeColor.string)); i = j; continue
            }
            if c.isNumber {
                var j = i
                while j < chars.count && (chars[j].isNumber || chars[j] == "." || chars[j] == "_" || chars[j].isHexDigit && j > i) { j += 1 }
                out.append((String(chars[i..<j]), CodeColor.number)); i = j; continue
            }
            if c.isLetter || c == "_" || c == "@" || c == "$" {
                var j = i + 1
                while j < chars.count && (chars[j].isLetter || chars[j].isNumber || chars[j] == "_") { j += 1 }
                let word = String(chars[i..<j])
                let color: Color
                if keywords.contains(word) { color = CodeColor.keyword }
                else if j < chars.count && chars[j] == "(" { color = CodeColor.call }
                else if word.first?.isUppercase == true { color = CodeColor.type }
                else { color = CodeColor.plain }
                out.append((word, color)); i = j; continue
            }
            out.append((String(c), CodeColor.plain)); i += 1
        }
        return out
    }
}

/// Vùng code: dòng đang gõ có tô màu, con trỏ nhấp nháy, tự trượt theo con trỏ.
struct CodeLane: View {
    @ObservedObject var code: CodeWatcher
    @ObservedObject var ui: BarUI

    var body: some View {
        HStack(spacing: 8) {
            fileChip
            if let n = code.lineNumber {
                Text("\(n)")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Bar.subtle)
                    .frame(minWidth: 26, alignment: .trailing)
                    .readable()
            }
            TimelineView(.animation(minimumInterval: Bar.textFrame, paused: !ui.active)) { ctx in
                Canvas { g, size in draw(g, size, date: ctx.date) }
            }
        }
    }

    private var fileChip: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(code.fileName.isEmpty ? code.editorName : code.fileName)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(Color(white: 0.75))
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(white: 0.14)))
        .fixedSize()
    }

    private var icon: String {
        switch code.language {
        case .swift: "swift"
        case .markdown: "doc.richtext"
        case .json, .yaml: "curlybraces"
        default: "chevron.left.forwardslash.chevron.right"
        }
    }

    private func draw(_ g: GraphicsContext, _ size: CGSize, date: Date) {
        var g = g
        g.readable()
        let font = Font.system(size: 14, weight: .regular, design: .monospaced)
        // Bỏ thụt lề đầu dòng cho đỡ tốn chỗ, nhớ số ký tự đã bỏ để đặt con trỏ đúng
        let indent = code.line.prefix { $0 == " " || $0 == "\t" }.count
        let shown = String(code.line.dropFirst(indent))
        let caretIndex = max(0, min(shown.count, code.column - indent))

        let full = Highlighter.tokens(shown, code.language)
            .reduce(Text("")) { $0 + Text($1.0).foregroundColor($1.1) }
            .font(font)
        let resolved = g.resolve(full)
        let prefixWidth = g.resolve(Text(String(shown.prefix(caretIndex))).font(font))
            .measure(in: CGSize(width: .infinity, height: size.height)).width

        // Con trỏ luôn trong khoảng 70% bề rộng, dòng dài thì trượt sang trái
        let shift = max(0, prefixWidth - size.width * 0.7)
        let x = -(shift * 2).rounded() / 2
        let midY = (size.height / 2).rounded()
        g.draw(resolved, at: CGPoint(x: x, y: midY), anchor: .leading)

        // Đang gõ thì con trỏ sáng liên tục, ngừng gõ thì nhấp nháy mỗi nửa giây
        let idle = date.timeIntervalSince(code.lastChange)
        let on = idle < 0.6 || Int(date.timeIntervalSinceReferenceDate * 2) % 2 == 0
        if on {
            let cx = (x + prefixWidth).rounded()
            g.fill(Path(CGRect(x: cx, y: midY - 9, width: 2, height: 18)), with: .color(CodeColor.caret))
        }
    }
}

/// Góc phải trong chế độ code: ngôn ngữ và vị trí con trỏ.
struct CodeInfo: View {
    @ObservedObject var code: CodeWatcher

    var body: some View {
        HStack(spacing: 8) {
            Text(code.language.label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Bar.subtle)
            Text(position)
                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white)
        }
        .readable()
        .frame(width: 168, alignment: .trailing)
    }

    private var position: String {
        if let n = code.lineNumber { return "Ln \(n), Col \(code.column + 1)" }
        return "Col \(code.column + 1)"
    }
}
