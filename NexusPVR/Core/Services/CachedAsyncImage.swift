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
    let fallback: (() -> AnyView)?

    @State private var loadedImage: PlatformImage?
    @State private var isLoading = false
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
        self.fallback = nil
    }

    init<Fallback: View>(
        url: URL?,
        maxPixels: CGFloat? = nil,
        imageCache: any ImageCaching = Dependencies.imageCache,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder,
        @ViewBuilder fallback: @escaping () -> Fallback
    ) {
        self.url = url
        self.maxPixels = maxPixels
        self.imageCache = imageCache
        self.content = content
        self.placeholder = placeholder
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
                placeholder()
                    .onAppear {
                        loadImage()
                    }
            } else if let fallback {
                fallback()
            } else {
                // No URL provided — show static fallback instead of an infinite spinner
                Image(systemName: "tv")
                    .font(.title2)
                    .foregroundColor(.secondary)
            }
        }
        .onChange(of: url) { newURL in
            // Row views are reused (especially on tvOS). Reset state when URL changes
            // so logos don't stick from the previous channel.
            loadedImage = nil
            loadFailed = false
            isLoading = false

            guard let newURL else { return }
            if let cached = imageCache.image(for: newURL, maxPixels: maxPixels) {
                loadedImage = cached
            } else {
                loadImage()
            }
        }
    }

    private func loadImage() {
        guard let url = url, !isLoading else { return }
        let requestedURL = url
        let maxPixels = maxPixels

        // Check cache first
        if let cached = imageCache.image(for: requestedURL, maxPixels: maxPixels) {
            loadedImage = cached
            return
        }

        isLoading = true

        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: requestedURL)
                let decoded = await Task.detached(priority: .userInitiated) {
                    ImageDecoder.decode(data, maxPixels: maxPixels)
                }.value
                if let image = decoded {
                    imageCache.setImage(image, for: requestedURL, maxPixels: maxPixels)
                    await MainActor.run {
                        guard self.url == requestedURL else { return }
                        loadedImage = image
                        isLoading = false
                    }
                } else {
                    await MainActor.run {
                        guard self.url == requestedURL else { return }
                        isLoading = false
                        loadFailed = true
                    }
                }
            } catch {
                await MainActor.run {
                    guard self.url == requestedURL else { return }
                    isLoading = false
                    loadFailed = true
                }
            }
        }
    }
}

// Convenience initializer for common use case
extension CachedAsyncImage where Placeholder == ProgressView<EmptyView, EmptyView> {
    init(url: URL?, @ViewBuilder content: @escaping (Image) -> Content) {
        self.init(url: url, content: content, placeholder: { ProgressView() })
    }
}
