//
//  ImageDecoder.swift
//  nextpvr-apple-client
//
//  Turns downloaded data into an image to show
//

import ImageIO
import SwiftUI

nonisolated enum ImageDecoder {
    /// Longest side of a poster on screen, in pixels: up to 450 points at 2x on
    /// Apple TV, 330 points at 3x on iPhone.
    static let posterPixels: CGFloat = 1000

    /// `maxPixels` is the longest side to keep: some providers send 2000x3000
    /// posters, 24 MB each once decoded, and an On Demand page shows dozens.
    /// ImageIO never enlarges. It decodes at once, so call this off the main
    /// thread. Nil leaves the whole image to be decoded when it is drawn.
    static func decode(_ data: Data, maxPixels: CGFloat?) -> PlatformImage? {
        guard let maxPixels,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(
                source, CGImageSourceGetPrimaryImageIndex(source), [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixels
                ] as CFDictionary
              ) else {
            return PlatformImage(data: data)
        }
        #if os(macOS)
        // `NSImage(cgImage:size:)` reports its pixels at the screen's scale,
        // which `ImageCache` would count as four times the memory.
        let bitmap = NSBitmapImageRep(cgImage: image)
        let poster = NSImage(size: bitmap.size)
        poster.addRepresentation(bitmap)
        return poster
        #else
        return UIImage(cgImage: image)
        #endif
    }
}
