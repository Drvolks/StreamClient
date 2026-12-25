//
//  Theme+Row.swift
//  PVR Client
//
//  Type sizes and spacing of the list rows (recordings, episodes, topics,
//  downloads)
//

import SwiftUI

extension Theme {
    enum Row {
        #if os(tvOS)
        static var title: CGFloat { scaledFont(23) }
        static var code: CGFloat { scaledFont(16) }
        static var meta: CGFloat { scaledFont(16) }
        static var description: CGFloat { scaledFont(18) }
        static var note: CGFloat { scaledFont(15) }
        static var chip: CGFloat { scaledFont(14) }
        static let inset: CGFloat = 24
        static let spacing: CGFloat = 7
        static let titleSpacing: CGFloat = 10
        static let descriptionWidth: CGFloat = 1000
        static let barWidth: CGFloat? = 420
        static let barHeight: CGFloat = 5
        #elseif os(macOS)
        static let title: CGFloat = 15.5
        static let code: CGFloat = 11
        static let meta: CGFloat = 11
        static let description: CGFloat = 12.5
        static let note: CGFloat = 10.5
        static let chip: CGFloat = 9
        static let inset: CGFloat = 10
        static let spacing: CGFloat = 5
        static let titleSpacing: CGFloat = 8
        static let descriptionWidth: CGFloat = 620
        static let barWidth: CGFloat? = 260
        static let barHeight: CGFloat = 3
        #else
        static let title: CGFloat = 16
        static let code: CGFloat = 10.5
        static let meta: CGFloat = 11
        static let description: CGFloat = 13
        static let note: CGFloat = 10.5
        static let chip: CGFloat = 9
        static let inset: CGFloat = 16
        static let spacing: CGFloat = 5
        static let titleSpacing: CGFloat = 8
        static let descriptionWidth: CGFloat = .infinity
        static let barWidth: CGFloat? = nil
        static let barHeight: CGFloat = 3
        #endif
    }
}
