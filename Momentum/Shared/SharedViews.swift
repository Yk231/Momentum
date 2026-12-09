import SwiftUI
import ImageIO
import UIKit

// MARK: - Card styling

extension View {
    func card() -> some View {
        padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct CardHeader: View {
    let title: String
    let systemImage: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        HStack {
            Label(title, systemImage: systemImage)
                .font(.headline)
            Spacer()
            Button(actionTitle, action: action)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
        }
    }
}

// MARK: - Form input

/// A labeled numeric field with a trailing unit, for forms.
struct NumberField: View {
    let title: String
    @Binding var value: Double
    let unit: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: $value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
            // fixedSize: never truncate ("years"); minWidth: short units still line up in a column.
            Text(unit)
                .foregroundStyle(.secondary)
                .fixedSize()
                .frame(minWidth: 44, alignment: .leading)
        }
    }
}

// MARK: - Images

enum ImageProcessing {
    /// Downsamples with ImageIO (never decodes the full-size image into memory)
    /// and re-encodes as JPEG. Keeps a 12 MP photo to a few hundred KB.
    static func downsampledJPEG(from data: Data, maxPixelSize: Int = 1600, quality: CGFloat = 0.8) -> Data? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }

        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // respect EXIF orientation
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary

        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: quality)
    }
}
