//
//  Theme.swift
//  nextpvr-apple-client
//
//  Colors and sizes shared by every page
//

import SwiftUI

enum Theme {
    #if os(tvOS)
    // MARK: - UI Font Size (#107)

    /// The active tvOS UI font size. Every scaled font and metric below
    /// reads this, so the whole app follows the Settings picker without
    /// each call site having to thread the value through.
    ///
    /// Written once at launch and again whenever preferences change (see
    /// `AppEntry` / `applyUIFontSize`). It is a plain global rather than
    /// an environment value because `Font` extensions are static — the
    /// same reason `UserPreferences.demoStore` is one. Reads and writes
    /// both happen on the main actor in practice; SwiftUI never renders
    /// off it.
    nonisolated(unsafe) static var uiFontSize: UIFontSize = .medium

    /// Scales a baseline font size by the active preference.
    static func scaledFont(_ size: CGFloat) -> CGFloat {
        size * CGFloat(uiFontSize.scale)
    }

    /// Scales a baseline font size by the sidebar's own, steeper curve —
    /// see `UIFontSize.sidebarScale`.
    static func scaledSidebarFont(_ size: CGFloat) -> CGFloat {
        size * CGFloat(uiFontSize.sidebarScale)
    }

    /// Scales a baseline layout metric (row height, icon size) so it can
    /// still hold the scaled text it wraps.
    static func scaledMetric(_ value: CGFloat) -> CGFloat {
        value * CGFloat(uiFontSize.layoutScale)
    }

    /// Sidebar variant of `scaledMetric`, for the menu's own columns and
    /// indents so they track the sidebar's steeper font curve.
    static func scaledSidebarMetric(_ value: CGFloat) -> CGFloat {
        value * CGFloat(uiFontSize.sidebarScale)
    }
    #endif

    // MARK: - Primary Colors

    // Every platform uses the Midnight palette.
    static let accent = MidnightPalette.accent

    // MARK: - Background Colors

    static let background = MidnightPalette.shell
    static let surface = MidnightPalette.railHead
    static let surfaceElevated = MidnightPalette.rail
    static let surfaceHighlight = MidnightPalette.cellRest

    // MARK: - Text Colors

    static let textPrimary = MidnightPalette.ink
    static let textSecondary = MidnightPalette.inkSoft
    static let textTertiary = MidnightPalette.inkFaint

    /// Text and icons drawn on an `accent` fill. White can't be read on the
    /// bright Midnight cyan, so this is the field ink (dark on Night, white
    /// on Day).
    static let textOnAccent = MidnightPalette.fieldInk

    // MARK: - Status Colors

    static let success = Brand.success
    static let warning = Brand.warning
    static let error = Brand.error
    static let recording = Brand.recording

    // MARK: - Guide Colors

    #if os(macOS)
    static let guideNowPlaying = MidnightPalette.accent
    #else
    static let guideNowPlaying = Brand.guideNowPlaying
    #endif

    // MARK: - Catch-up Color (#119)

    /// Fixed purple, not brand-tinted — catch-up is a Dispatcharr-only
    /// server capability, not a per-app-variant color choice, so it stays
    /// constant across both `Brand` configs the way `matchesKeyword`'s gold
    /// outline in `ProgramCell` does.
    static let catchup = Color.purple

    // MARK: - Spacing

    static let spacingXS: CGFloat = 4
    static let spacingSM: CGFloat = 8
    static let spacingMD: CGFloat = 16
    static let spacingLG: CGFloat = 24
    static let spacingXL: CGFloat = 32

    // MARK: - Corner Radius

    // Midnight follows the Modernist rule of square corners, so every radius
    // is zero.
    static let cornerRadiusSM: CGFloat = radius(8)
    static let cornerRadiusMD: CGFloat = radius(12)
    static let cornerRadiusLG: CGFloat = radius(20)

    /// Channel cards and the panels of a programme's details. Larger on
    /// tvOS, where both are.
    #if os(tvOS)
    static let panelRadius: CGFloat = 20
    #else
    static let panelRadius: CGFloat = 14
    #endif

    /// Outline of the status tags and chips (NEW, LIVE, REC, topic tags,
    /// RESUME...): lightly rounded.
    static var badgeShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
    }

    /// Guide programme cells: rounded, with a gap around each, so they read
    /// as separate plates and not as a ruled table.
    static var guideCellShape: RoundedRectangle {
        #if os(tvOS)
        RoundedRectangle(cornerRadius: 12, style: .continuous)
        #else
        RoundedRectangle(cornerRadius: 8, style: .continuous)
        #endif
    }
    /// How much narrower and shorter than its slot a guide cell is drawn.
    static let guideCellGap: CGFloat = 4

    /// Corners of a row's action strip.
    #if os(macOS)
    static let stripRadius: CGFloat = 8
    #else
    static let stripRadius: CGFloat = 10
    #endif

    /// A one-off corner radius. Always zero under Midnight; call sites keep
    /// the value they would use if corners ever came back.
    static func radius(_ value: CGFloat) -> CGFloat {
        0
    }

    // MARK: - Animation

    static let animationDuration: Double = 0.25
    static let springAnimation = Animation.spring(response: 0.3, dampingFraction: 0.8)

    // MARK: - Platform-specific sizing

    #if os(tvOS)
    // Scale with the user's font size so bigger text doesn't clip inside
    // rows and cells (#107).
    static var cellHeight: CGFloat { scaledMetric(100) }
    static var channelColumnWidth: CGFloat { scaledMetric(200) }
    #elseif os(macOS)
    // 5pt per minute, so a half-hour cell clears the width at which times
    // keep AM/PM and badges show; a logo-first channel column.
    static let cellHeight: CGFloat = 58
    static let channelColumnWidth: CGFloat = 194
    static let hourColumnWidth: CGFloat = 300
    #else
    static let cellHeight: CGFloat = 60
    static let channelColumnWidth: CGFloat = 72
    static let hourColumnWidth: CGFloat = 300
    #endif
}
