import AppKit
import SwiftUI

/// Hướng dẫn cài đặt bằng hình, từng bước một (Back / Next, phím ← →).
/// Ảnh vẽ sẵn bởi Tools/InstallGuide.swift, nằm trong Resources/Guide (cùng nội dung với Install Guide.pdf trong .dmg).
struct GuideView: View {
    @State private var index = 0
    private let pages: [URL] = Self.pages()

    static func pages(in bundle: Bundle = .main) -> [URL] {
        guard let dir = bundle.resourceURL?.appendingPathComponent("Guide"),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.lastPathComponent.hasPrefix("step-") && $0.pathExtension == "png" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                if pages.isEmpty {
                    Text("Không tìm thấy ảnh hướng dẫn trong app.").foregroundStyle(.secondary)
                } else if let img = NSImage(contentsOf: pages[index]) {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fit)
                        .id(index)
                        .transition(.opacity)
                        .accessibilityLabel("Bước \(index + 1) trên \(pages.count)")
                }
            }
            .animation(.easeInOut(duration: 0.2), value: index)
            Divider()
            HStack {
                Button { index -= 1 } label: { Label("Back", systemImage: "chevron.left") }
                    .disabled(index == 0)
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Spacer()
                HStack(spacing: 6) {
                    ForEach(pages.indices, id: \.self) { i in
                        Circle().fill(i == index ? Color.accentColor : Color.secondary.opacity(0.35))
                            .frame(width: 7, height: 7)
                            .onTapGesture { index = i }
                    }
                }
                Spacer()
                if index + 1 < pages.count {
                    Button { index += 1 } label: { Label("Next", systemImage: "chevron.right").labelStyle(TrailingIcon()) }
                        .keyboardShortcut(.rightArrow, modifiers: [])
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Done") { NSApp.keyWindow?.close() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(12)
        }
        .frame(minWidth: 720, minHeight: 500)
    }
}

/// Chữ trước, mũi tên sau (cho nút Next).
private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { configuration.title; configuration.icon }
    }
}
