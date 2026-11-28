import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Rak file sementara. Yang disimpan hanya tautan (path), bukan salinan file.
final class ShelfStore: ObservableObject {
    @Published private(set) var files: [URL] = []

    private let key = "shelfPaths"
    static let limit = 12

    init() {
        let paths = UserDefaults.standard.stringArray(forKey: key) ?? []
        files = paths.map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    func add(_ urls: [URL]) {
        var list = files
        for url in urls where !list.contains(url) { list.insert(url, at: 0) }
        files = Array(list.prefix(Self.limit))
        save()
    }

    #if DEBUG
    func preview(_ urls: [URL]) { files = urls }
    #endif

    func remove(_ url: URL) {
        files.removeAll { $0 == url }
        save()
    }

    func clear() {
        files = []
        save()
    }

    private func save() { UserDefaults.standard.set(files.map(\.path), forKey: key) }

    /// Ambil URL file dari item drag & drop.
    static func load(_ providers: [NSItemProvider], into shelf: ShelfStore) {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                let url: URL? = (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) } ?? (item as? URL)
                guard let url else { return }
                DispatchQueue.main.async { shelf.add([url]) }
            }
        }
    }
}

struct ShelfTabView: View {
    @ObservedObject var shelf: ShelfStore
    var p: Palette
    var targeted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(shelf.files.isEmpty ? "File Shelf" : L("\(shelf.files.count) file", "\(shelf.files.count) files"))
                    .font(.system(size: 12, weight: .semibold))
                Text(L("· tarik keluar untuk memindahkan, klik dua kali untuk membuka", "· drag out to move, double-click to open"))
                    .font(.system(size: 11))
                    .foregroundStyle(p.fg2)
                    .opacity(shelf.files.isEmpty ? 0 : 1)
                Spacer()
                if !shelf.files.isEmpty {
                    Button(L("Bersihkan", "Clear")) { withAnimation(.spring(duration: 0.4)) { shelf.clear() } }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(p.fg2)
                        .buttonStyle(PressStyle())
                }
            }
            .frame(height: 18)

            if shelf.files.isEmpty {
                dropZone(wide: true)
            } else {
                PoniScroll(axis: .horizontal) {
                    HStack(spacing: 10) {
                        dropZone(wide: false)
                        ForEach(shelf.files, id: \.self) { url in
                            FileTile(url: url, p: p) {
                                withAnimation(.spring(duration: 0.4, bounce: 0.2)) { shelf.remove(url) }
                            }
                            .transition(.blurFade(scale: 0.8, y: 0, radius: 6))
                        }
                    }
                    .animation(.spring(duration: 0.45, bounce: 0.25), value: shelf.files)
                }
            }
        }
    }

    private func dropZone(wide: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: targeted ? "tray.and.arrow.down.fill" : "tray.and.arrow.down")
                .font(.system(size: wide ? 22 : 18, weight: .medium))
                .symbolEffect(.bounce, value: targeted)
            Text(targeted ? L("Lepaskan sekarang", "Drop it") : (wide ? L("Taruh file di sini", "Drop files here") : L("Taruh", "Drop")))
                .font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(targeted ? p.accentText : p.fg2)
        .frame(maxWidth: wide ? .infinity : 78)
        .frame(width: wide ? nil : 78, height: 96)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(targeted ? p.accentText : p.track, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(targeted ? p.hover : .clear))
        )
        .scaleEffect(targeted ? 1.03 : 1)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: targeted)
    }
}

private struct FileTile: View {
    let url: URL
    var p: Palette
    var remove: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(spacing: 5) {
            Image(nsImage: FileManager.default.fileExists(atPath: url.path)
                  ? NSWorkspace.shared.icon(forFile: url.path)
                  : NSWorkspace.shared.icon(for: UTType(filenameExtension: url.pathExtension) ?? .data))
                .resizable()
                .interpolation(.high)
                .frame(width: 54, height: 54)
                .overlay(alignment: .topTrailing) {
                    Button(action: remove) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(p.card).shadow(color: .black.opacity(0.2), radius: 2))
                            .foregroundStyle(p.fg)
                    }
                    .buttonStyle(PressStyle())
                    .offset(x: 6, y: -4)
                    .opacity(hover ? 1 : 0)
                    .help(L("Hapus dari shelf", "Remove from shelf"))
                }
            Text(url.lastPathComponent)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 78, height: 28, alignment: .top)
        }
        .frame(width: 78, height: 96)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(hover ? p.hover : .clear))
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .help(url.path)
    }
}
