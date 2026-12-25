//
//  VODMetrics.swift
//  PVR Client
//
//  The type of a title's page
//

import SwiftUI

enum VODMetrics {
    #if os(tvOS)
    static let body = Font.archivo(Theme.scaledFont(20))
    static let label = Theme.scaledFont(13)
    static let margin = Theme.spacingLG
    static let rowSpacing: CGFloat = 10
    #elseif os(macOS)
    static let body = Font.archivo(13.5)
    static let label: CGFloat = 9.5
    static let margin: CGFloat = 20
    static let rowSpacing: CGFloat = 0
    #else
    static let body = Font.archivo(14)
    static let label: CGFloat = 9.5
    static let margin: CGFloat = 16
    static let rowSpacing: CGFloat = 0
    #endif
}
