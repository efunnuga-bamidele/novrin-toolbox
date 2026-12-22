import ClipCore
import ImageIO
import SwiftUI

extension ClipKind {
    var title: String { switch self { case .text: "Text"; case .link: "Links"; case .image: "Images"; case .files: "Files" } }
    var symbol: String { switch self { case .text: "text.alignleft"; case .link: "link"; case .image: "photo"; case .files: "doc" } }
}

extension ClipItem {
    /// The first few hundred characters, without the blank space a copy often begins with.
    var preview: String { String(text.drop(while: \.isWhitespace).prefix(300)) }
}

struct ClipMeta: View {
    let item: ClipItem
    var body: some View {
        HStack(spacing: 4) {
            if let app = item.source?.name { Text(app).lineLimit(1); Text("·") }
            TimelineView(.periodic(from: .now, by: 10)) { _ in Text(item.copiedAt, format: .relative(presentation: .named)).lineLimit(1) }
        }
        .font(.system(size: 11))
    }
}

/// A small picture of the item: the image itself, or a symbol for its kind.
struct ClipThumb: View {
    let item: ClipItem
    let image: URL?
    @State private var picture: CGImage?

    var body: some View {
        // An overlay keeps the square's size; a wide picture in a stack would push out over the text beside it
        RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.1)).overlay {
            if let picture {
                Image(decorative: picture, scale: 2).resizable().scaledToFill()
            } else {
                Image(systemName: item.kind.symbol).font(.system(size: 15, weight: .medium)).opacity(0.75)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 9))
        .accessibilityLabel(item.kind.title)
        .task(id: image) { if let image { picture = await Self.load(image) } }
    }

    private nonisolated static func load(_ url: URL) async -> CGImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 160,
                       kCGImageSourceCreateThumbnailWithTransform: true] as [CFString: Any]
        return CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options as CFDictionary) }
    }
}
