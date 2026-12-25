//
//  Font+Theme.swift
//  PVR Client
//
//  The fonts of the app; those of tvOS follow its text size setting (#107)
//

import SwiftUI

extension Font {
    static let displayLarge = Font.system(size: 34, weight: .bold)
    static let headline = Font.system(size: 20, weight: .semibold)
    static let subheadline = Font.system(size: 16, weight: .medium)
    static let body = Font.system(size: 16, weight: .regular)
    static let caption = Font.system(size: 14, weight: .regular)
    static let footnote = Font.system(size: 12, weight: .regular)

    #if os(tvOS)
    // Sidebar fonts use their own steeper scale — see `UIFontSize.sidebarScale`.
    //
    // The baselines are deliberately much smaller than the pre-#107
    // build's 30/32pt: with a Text Size setting in place the menu no
    // longer has to be sized for the worst-case viewing distance, and the
    // roomier default crowded out long labels. Users who want a bigger
    // menu pick Large or X-Large, which the sidebar caps at 1.15x.
    static var tvSidebar: Font { .system(size: Theme.scaledSidebarFont(23), weight: .regular) }
    static var tvSidebarCompact: Font { .system(size: Theme.scaledSidebarFont(24), weight: .regular) }
    static var tvSidebarRecordingIcon: Font { .system(size: Theme.scaledSidebarFont(24), weight: .bold) }
    static var tvSidebarSection: Font { .system(size: Theme.scaledSidebarFont(24), weight: .regular) }

    /// SF Symbol size for sidebar rows and section headers. Sized just
    /// under the label baseline because symbols read optically larger than
    /// text at the same point size. Previously `.title3`, which is a
    /// semantic style and so ignored the sidebar sizing entirely — the
    /// icons stayed put while the labels shrank.
    static var tvSidebarIcon: Font { .system(size: Theme.scaledSidebarFont(22), weight: .regular) }

    /// Scaled replacement for `Font.system(size:weight:)` at tvOS-only call
    /// sites that don't map onto one of the named tv* fonts above. Keeping
    /// the baseline number at the call site means the diff stays readable
    /// and the design intent (this label is 17pt, that one is 24pt) is
    /// preserved. (#107)
    static func tvScaled(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: Theme.scaledFont(size), weight: weight)
    }

    /// Sidebar-scaled variant of `tvScaled(size:weight:)` for badges and
    /// counters that live inside the menu column.
    static func tvSidebarScaled(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: Theme.scaledSidebarFont(size), weight: weight)
    }
    #else
    // Only tvOS has a text size setting (#107).
    static func tvScaled(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
    #endif
}

#if os(tvOS)
extension UIFontSize {
    /// Dynamic Type step applied at the root of the tvOS scene (#107).
    ///
    /// The scaled fonts above only cover text with an explicit point size.
    /// A lot of the app — the player overlay, program detail, most list
    /// rows — uses the semantic styles (`.title2`, `.headline`, `.caption`),
    /// which ignore a point-size multiplier but *do* follow Dynamic Type.
    /// Setting this at the root is what makes those scale too.
    ///
    /// The mapping is centered on `.large`, the platform default, so
    /// `.medium` reproduces today's rendering exactly.
    var dynamicTypeSize: DynamicTypeSize {
        switch self {
        case .small: return .medium
        case .medium: return .large
        case .large: return .xLarge
        case .xLarge: return .xxLarge
        }
    }
}
#endif
