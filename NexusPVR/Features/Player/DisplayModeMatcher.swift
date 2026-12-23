//
//  DisplayModeMatcher.swift
//  nextpvr-apple-client
//
//  Asks tvOS for the display mode that suits the playing video.
//

#if os(tvOS)
import AVFoundation
import AVKit
import UIKit

/// Outlives the player views on purpose: a mode change blanks the TV for a
/// moment, so going from one channel to another at the same rate must not go
/// through the usual mode in between.
@MainActor
final class DisplayModeMatcher {
    static let shared = DisplayModeMatcher()

    private var current: DisplayModeRequest?
    private weak var window: UIWindow?

    private init() {}

    /// tvOS only follows requests when Match Content is on in its settings.
    var isAllowedBySettings: Bool {
        window?.avDisplayManager.isDisplayCriteriaMatchingEnabled ?? false
    }

    /// Asks for a mode, or for the usual one with nil. Returns true when that
    /// changed the request.
    @discardableResult
    func request(_ request: DisplayModeRequest?) -> Bool {
        guard let request else {
            guard current != nil else { return false }
            window?.avDisplayManager.preferredDisplayCriteria = nil
            current = nil
            return true
        }
        guard !request.isSameMode(as: current),
              let window = window ?? Self.keyWindow,
              let format = Self.formatDescription(for: request) else { return false }
        window.avDisplayManager.preferredDisplayCriteria = AVDisplayCriteria(
            refreshRate: Float(request.refreshRate),
            formatDescription: format
        )
        self.window = window
        current = request
        return true
    }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }

    /// The system needs the codec, size, transfer function, primaries, matrix
    /// and bit depth to pick the right dynamic range.
    private static func formatDescription(for request: DisplayModeRequest) -> CMFormatDescription? {
        let isHDR = request.dynamicRange != .sdr
        let transferFunction = switch request.dynamicRange {
        case .sdr: kCMFormatDescriptionTransferFunction_ITU_R_709_2
        case .pq: kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ
        case .hlg: kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG
        }
        let extensions: [String: Any] = [
            kCMFormatDescriptionExtension_TransferFunction as String: transferFunction,
            kCMFormatDescriptionExtension_ColorPrimaries as String: isHDR
                ? kCMFormatDescriptionColorPrimaries_ITU_R_2020
                : kCMFormatDescriptionColorPrimaries_ITU_R_709_2,
            kCMFormatDescriptionExtension_YCbCrMatrix as String: isHDR
                ? kCMFormatDescriptionYCbCrMatrix_ITU_R_2020
                : kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2,
            kCMFormatDescriptionExtension_BitsPerComponent as String: isHDR ? 10 : 8,
            kCMFormatDescriptionExtension_FullRangeVideo as String: false,
            "CVPixelFormatType": isHDR
                ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
                : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ]
        var description: CMFormatDescription?
        CMVideoFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            codecType: isHDR ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264,
            width: Int32(request.width),
            height: Int32(request.height),
            extensions: extensions as CFDictionary,
            formatDescriptionOut: &description
        )
        return description
    }
}
#endif
