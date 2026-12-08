import AppKit
import UniformTypeIdentifiers

/// 通过轮询 NSPasteboard.changeCount 监听剪贴板变化。
/// 写回剪贴板的操作会记录 changeCount 并跳过，避免把面板里复制的内容又存一遍。
final class ClipboardMonitor {
    private static let concealedTypes: Set<String> = [
        "org.nspasteboard.ConcealedType", // 密码管理器等标记为隐藏的内容
        "org.nspasteboard.TransientType", // 临时内容（如通用剪贴板中转）
    ]

    private let store: ClipboardStore
    private var timer: Timer?
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var suppressChangeCount = -1

    init(store: ClipboardStore) {
        self.store = store
    }

    func start() {
        let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.poll()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// 把启动时剪贴板里已有的内容收录为第一条
    func captureCurrent() {
        poll(force: true)
    }

    private func poll(force: Bool = false) {
        let pasteboard = NSPasteboard.general
        let count = pasteboard.changeCount
        if !force && count == lastChangeCount { return }
        lastChangeCount = count
        guard count != suppressChangeCount else { return }
        capture(from: pasteboard)
    }

    private func capture(from pasteboard: NSPasteboard) {
        if let types = pasteboard.types,
           types.contains(where: { Self.concealedTypes.contains($0.rawValue) }) {
            return
        }
        let fileURLs = (pasteboard.pasteboardItems ?? []).compactMap { item -> URL? in
            guard let value = item.string(forType: .fileURL),
                  let url = URL(string: value), url.isFileURL else { return nil }
            return url
        }
        if !fileURLs.isEmpty {
            store.add(fileURLs: fileURLs)
            return
        }
        // Image representations take priority over accompanying text/alt text so
        // copying a picture records a renderable bitmap rather than a text row.
        if let data = imagePNG(from: pasteboard) {
            store.add(imageData: data)
            return
        }
        if let text = pasteboard.string(forType: .string),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: value), Self.isDirectImageURL(url) {
                store.add(imageURL: url)
            } else {
                store.add(text: text)
            }
        }
    }

    private static func isDirectImageURL(_ url: URL) -> Bool {
        guard ["https", "http", "file"].contains(url.scheme?.lowercased() ?? "") else { return false }
        return ["png", "jpg", "jpeg", "gif", "webp", "bmp", "tif", "tiff", "heic", "avif"]
            .contains(url.pathExtension.lowercased())
    }

    private func imagePNG(from pasteboard: NSPasteboard) -> Data? {
        var candidates: [NSPasteboard.PasteboardType] = [.png, .tiff]
        for type in pasteboard.types ?? [] {
            guard let contentType = UTType(type.rawValue),
                  contentType.conforms(to: .image),
                  !candidates.contains(type) else { continue }
            candidates.append(type)
        }

        for type in candidates {
            guard let data = pasteboard.data(forType: type) else { continue }
            if type == .png, NSImage(data: data) != nil { return data }
            if let bitmap = NSBitmapImageRep(data: data),
               let png = bitmap.representation(using: .png, properties: [:]) {
                return png
            }
            if let image = NSImage(data: data),
               let tiff = image.tiffRepresentation,
               let bitmap = NSBitmapImageRep(data: tiff),
               let png = bitmap.representation(using: .png, properties: [:]) {
                return png
            }
        }
        return nil
    }

    /// 把条目写回剪贴板（用户在面板里点击条目时调用）
    func write(_ item: ClipboardItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if item.isImage, let data = item.imageData {
            // Explicitly declare the image representations before writing them.
            // AppKit editors commonly request TIFF; browser/chat inputs often request PNG.
            pasteboard.declareTypes([.png, .tiff], owner: nil)
            pasteboard.setData(data, forType: .png)
            if let bitmap = NSBitmapImageRep(data: data),
               let tiff = bitmap.representation(using: .tiff, properties: [:]) {
                pasteboard.setData(tiff, forType: .tiff)
            } else if let image = NSImage(data: data),
                      let tiff = image.tiffRepresentation {
                pasteboard.setData(tiff, forType: .tiff)
            }
        } else if item.isImage, let imageURL = item.imageURL {
            pasteboard.setString(imageURL.absoluteString, forType: .string)
            pasteboard.setString(imageURL.absoluteString, forType: .URL)
        } else if item.isFile, let fileURLs = item.fileURLs {
            pasteboard.writeObjects(fileURLs.map { $0 as NSURL })
        } else if let text = item.text {
            pasteboard.setString(text, forType: .string)
        }
        suppressChangeCount = pasteboard.changeCount
    }
}
