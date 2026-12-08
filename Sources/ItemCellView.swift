import AppKit
import Foundation

/// 列表行视图：左侧预览块（文本图标或图片缩略图），中间两行文本预览，右侧置顶标记
final class ItemCellView: NSView {
    private let previewBox = NSView()
    private let iconGlyph = NSImageView()
    private let thumbView = NSImageView()
    private let textLabel = NSTextField(wrappingLabelWithString: "")
    private let pinButton = NSButton(frame: .zero)
    private let rowDivider = NSBox()
    private var representedFingerprint: String?
    private var representedItemID: UUID?

    var onTogglePin: ((UUID) -> Void)?

    private static let imagePreviewSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 12
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        previewBox.wantsLayer = true
        previewBox.layer?.cornerRadius = 8
        previewBox.layer?.masksToBounds = true
        previewBox.translatesAutoresizingMaskIntoConstraints = false
        addSubview(previewBox)

        iconGlyph.imageScaling = .scaleNone
        iconGlyph.translatesAutoresizingMaskIntoConstraints = false
        previewBox.addSubview(iconGlyph)

        thumbView.imageScaling = .scaleProportionallyUpOrDown
        thumbView.translatesAutoresizingMaskIntoConstraints = false
        previewBox.addSubview(thumbView)

        textLabel.maximumNumberOfLines = 1
        textLabel.lineBreakMode = .byTruncatingTail
        textLabel.cell?.wraps = false
        textLabel.cell?.truncatesLastVisibleLine = true
        textLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textLabel)

        pinButton.isBordered = false
        pinButton.focusRingType = .default
        pinButton.target = self
        pinButton.action = #selector(togglePin(_:))
        pinButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pinButton)

        rowDivider.boxType = .separator
        rowDivider.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rowDivider)

        NSLayoutConstraint.activate([
            previewBox.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            previewBox.centerYAnchor.constraint(equalTo: centerYAnchor),
            previewBox.widthAnchor.constraint(equalToConstant: 38),
            previewBox.heightAnchor.constraint(equalToConstant: 38),

            iconGlyph.centerXAnchor.constraint(equalTo: previewBox.centerXAnchor),
            iconGlyph.centerYAnchor.constraint(equalTo: previewBox.centerYAnchor),

            thumbView.leadingAnchor.constraint(equalTo: previewBox.leadingAnchor),
            thumbView.trailingAnchor.constraint(equalTo: previewBox.trailingAnchor),
            thumbView.topAnchor.constraint(equalTo: previewBox.topAnchor),
            thumbView.bottomAnchor.constraint(equalTo: previewBox.bottomAnchor),

            textLabel.leadingAnchor.constraint(equalTo: previewBox.trailingAnchor, constant: 10),
            textLabel.trailingAnchor.constraint(lessThanOrEqualTo: pinButton.leadingAnchor, constant: -8),
            textLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            pinButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            pinButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            pinButton.widthAnchor.constraint(equalToConstant: 28),
            pinButton.heightAnchor.constraint(equalToConstant: 28),

            rowDivider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 62),
            rowDivider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            rowDivider.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: ClipboardItem) {
        representedFingerprint = item.fingerprint
        representedItemID = item.id
        let pinSymbol = item.pinned ? "pin.fill" : "pin"
        pinButton.image = NSImage(systemSymbolName: pinSymbol,
                                  accessibilityDescription: item.pinned ? "取消置顶" : "置顶")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .medium))
        pinButton.contentTintColor = item.pinned ? .controlAccentColor : .secondaryLabelColor
        pinButton.toolTip = item.pinned ? "取消置顶" : "置顶"
        pinButton.setAccessibilityLabel(item.pinned ? "取消置顶" : "置顶")
        previewBox.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        if item.hasImagePreview {
            thumbView.image = item.thumb ?? item.imageData.flatMap(NSImage.init(data:))
            showImagePlaceholder(thumbView.image == nil)
            if thumbView.image == nil, let imageURL = item.imagePreviewURL {
                loadImagePreview(from: imageURL, for: item.fingerprint)
            }
            let summary: String
            if item.pixelWidth > 0 {
                summary = "图片 · \(item.pixelWidth) × \(item.pixelHeight)"
            } else if item.isFile, let imageURL = item.imagePreviewURL {
                summary = imageURL.lastPathComponent
            } else {
                summary = "图片"
            }
            textLabel.attributedStringValue = NSAttributedString(string: summary, attributes: [
                .font: NSFont.systemFont(ofSize: 12),
                .foregroundColor: NSColor.secondaryLabelColor,
            ])
        } else {
            thumbView.image = nil
            iconGlyph.isHidden = false
            thumbView.isHidden = true
            if item.isFile, let url = item.fileURLs?.first {
                // Let macOS choose the registered document icon (PDF, Office, text,
                // Markdown, and other types) instead of repeating one generic glyph.
                let fileIcon = NSWorkspace.shared.icon(forFile: url.path)
                fileIcon.size = NSSize(width: 32, height: 32)
                iconGlyph.image = fileIcon
                iconGlyph.imageScaling = .scaleProportionallyUpOrDown
                iconGlyph.contentTintColor = nil
            } else {
                let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
                let symbol = item.isLink ? "link" : "doc.plaintext"
                let accessibilityDescription = item.isLink ? "链接" : "文本"
                iconGlyph.image = NSImage(systemSymbolName: symbol, accessibilityDescription: accessibilityDescription)?
                    .withSymbolConfiguration(config)
                iconGlyph.imageScaling = .scaleNone
                iconGlyph.contentTintColor = .secondaryLabelColor
            }
            let preview = item.isFile
                ? (item.fileURLs ?? []).map(\.lastPathComponent).joined(separator: "、")
                : (item.text ?? "")
            textLabel.attributedStringValue = Self.previewText(preview)
        }
    }

    @objc private func togglePin(_ sender: NSButton) {
        guard let representedItemID else { return }
        onTogglePin?(representedItemID)
    }

    private func showImagePlaceholder(_ show: Bool) {
        thumbView.isHidden = show
        iconGlyph.isHidden = !show
        if show {
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            iconGlyph.image = NSImage(systemSymbolName: "photo", accessibilityDescription: "图片")?
                .withSymbolConfiguration(config)
            iconGlyph.contentTintColor = .secondaryLabelColor
        }
    }

    private func loadImagePreview(from url: URL, for fingerprint: String) {
        if url.isFileURL {
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let data = try? Data(contentsOf: url, options: .mappedIfSafe)
                DispatchQueue.main.async { self?.applyImagePreview(data, fingerprint: fingerprint) }
            }
            return
        }

        Self.imagePreviewSession.dataTask(with: url) { [weak self] data, response, error in
            guard error == nil,
                  let data,
                  data.count <= 8 * 1024 * 1024,
                  let response = response as? HTTPURLResponse,
                  (200..<300).contains(response.statusCode) else { return }
            DispatchQueue.main.async { self?.applyImagePreview(data, fingerprint: fingerprint) }
        }.resume()
    }

    private func applyImagePreview(_ data: Data?, fingerprint: String) {
        guard representedFingerprint == fingerprint,
              let data,
              let image = NSImage(data: data) else { return }
        thumbView.image = Self.thumbnail(from: image) ?? image
        showImagePlaceholder(false)
    }

    private static func thumbnail(from image: NSImage) -> NSImage? {
        let size = image.size
        guard size.width > 1, size.height > 1 else { return nil }
        let scale = min(160 / size.width, 160 / size.height, 1)
        let target = NSSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let thumbnail = NSImage(size: target)
        thumbnail.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: target), from: NSRect(origin: .zero, size: size), operation: .copy, fraction: 1)
        thumbnail.unlockFocus()
        return thumbnail
    }

    /// 文本预览固定字号；超出行宽时由 NSTextField 统一截断。
    private static func previewText(_ text: String) -> NSAttributedString {
        let singleLine = text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        return NSAttributedString(string: singleLine, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.labelColor,
        ])
    }
}
