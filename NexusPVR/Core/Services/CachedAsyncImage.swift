//
//  CachedAsyncImage.swift
//  nextpvr-apple-client
//
//  Cached async image view using ImageCache
//

import SwiftUI

struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    let url: URL?
    /// Longest side to decode, see `ImageDecoder`. Nil keeps the whole image.
    let maxPixels: CGFloat?
    let content: (Image) -> Content
    let placeholder: () -> Placeholder
    /// Shown when there is no URL or the image can't be loaded. Nil keeps the
    /// generic TV glyph.
    private var fallback: (() -> AnyView)?

    @State private var loadedImage: PlatformImage?
    @State private var loadingURL: URL?
    @State private var loadFailed = false

    private let imageCache: any ImageCaching

    init(
        url: URL?,
        maxPixels: CGFloat? = nil,
        imageCache: any ImageCaching = Dependencies.imageCache,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.maxPixels = maxPixels
        self.imageCache = imageCache
        self.content = content
        self.placeholder = placeholder
    }

    init<Fallback: View>(
        url: URL?,
        maxPixels: CGFloat? = nil,
        imageCache: any ImageCaching = Dependencies.imageCache,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder,
        @ViewBuilder fallback: @escaping () -> Fallback
    ) {
        self.init(url: url, maxPixels: maxPixels, imageCache: imageCache, content: content, placeholder: placeholder)
        self.fallback = { AnyView(fallback()) }
    }

    var body: some View {
        Group {
            if let image = loadedImage {
                #if os(macOS)
                content(Image(nsImage: image))
                #else
                content(Image(uiImage: image))
                #endif
            } else if url != nil && !loadFailed {
                placeholder().onAppear(perform: loadImage)
            } else if let fallback {
                fallback()
            } else {
                // No URL provided — show static fallback instead of an infinite spinner
                Image(systemName: "tv")
                    .font(.title2)
                    .foregroundColor(.secondary)
            }
        }
        .onChange(of: url) {
            // Row views are reused (especially on tvOS). Reset state when URL changes
            // so logos don't stick from the previous channel.
            loadedImage = nil
            loadFailed = false
            loadingURL = nil
            loadImage()
        }
    }

    private func loadImage() {
        guard let url, loadingURL != url else { return }
        if let cached = imageCache.image(for: url, maxPixels: maxPixels) {
            loadedImage = cached
            return
        }
        loadingURL = url
        Task {
            let data = try? await URLSession.shared.data(from: url).0
            let image = await Task.detached(priority: .userInitiated) { [maxPixels] in
                data.flatMap { ImageDecoder.decode($0, maxPixels: maxPixels) }
            }.value
            if let image { imageCache.setImage(image, for: url, maxPixels: maxPixels) }
            // The row may show something else by now.
            guard loadingURL == url else { return }
            loadedImage = image
            loadFailed = image == nil
            loadingURL = nil
        }
    }
}

// Convenience initializer for common use case
extension CachedAsyncImage where Placeholder == ProgressView<EmptyView, EmptyView> {
    init(url: URL?, @ViewBuilder content: @escaping (Image) -> Content) {
        self.init(url: url, content: content, placeholder: { ProgressView() })
    }
}
