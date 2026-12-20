//
//  ImageDecoderTests.swift
//  NexusPVRTests
//
//  The size images are decoded at, and the cache entry each size gets.
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import NextPVR

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct ImageDecoderTests {

    private func jpeg(_ width: Int, _ height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @Test("A large poster is decoded no larger than the screen needs")
    func reducesLargePoster() throws {
        let image = try #require(ImageDecoder.decode(jpeg(2000, 3000), maxPixels: 1000))
        #expect(image.size.height == 1000)
        #expect(abs(image.size.width - 667) <= 1)
    }

    @Test("A small poster keeps its size")
    func neverEnlarges() throws {
        let image = try #require(ImageDecoder.decode(jpeg(300, 450), maxPixels: 1000))
        #expect(image.size == CGSize(width: 300, height: 450))
    }

    @Test("Without a limit the whole image is kept")
    func keepsWholeImage() throws {
        let image = try #require(ImageDecoder.decode(jpeg(2000, 3000), maxPixels: nil))
        #expect(image.size == CGSize(width: 2000, height: 3000))
    }

    @Test("Data that is no image gives nothing", arguments: [nil, 1000] as [CGFloat?])
    func refusesOtherData(maxPixels: CGFloat?) {
        #expect(ImageDecoder.decode(Data("<html></html>".utf8), maxPixels: maxPixels) == nil)
    }

    @Test("The cache keeps one entry per decoded size")
    func cacheEntryPerSize() throws {
        let url = try #require(URL(string: "https://example.com/poster.jpg"))
        let small = try #require(ImageDecoder.decode(jpeg(300, 450), maxPixels: 100))
        let cache = ImageCache()
        cache.setImage(small, for: url, maxPixels: 100)
        #expect(cache.image(for: url, maxPixels: 100) === small)
        #expect(cache.image(for: url) == nil)
    }
}
