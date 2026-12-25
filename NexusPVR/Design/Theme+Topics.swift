//
//  Theme+Topics.swift
//  PVR Client
//
//  A color of its own for each topic
//

import SwiftUI

extension Theme {
    private static let topicColors: [Color] = [
        Color(red: 0.40, green: 0.73, blue: 0.88),  // sky blue
        Color(red: 0.56, green: 0.83, blue: 0.56),  // light green
        Color(red: 0.91, green: 0.58, blue: 0.48),  // salmon
        Color(red: 0.73, green: 0.58, blue: 0.88),  // lavender
        Color(red: 0.95, green: 0.75, blue: 0.40),  // golden
        Color(red: 0.48, green: 0.82, blue: 0.75),  // teal
        Color(red: 0.88, green: 0.52, blue: 0.72),  // pink
        Color(red: 0.65, green: 0.78, blue: 0.45),  // lime
        Color(red: 0.55, green: 0.68, blue: 0.90),  // periwinkle
        Color(red: 0.90, green: 0.68, blue: 0.50),  // peach
    ]

    /// Always the same for a keyword.
    static func topicColor(_ keyword: String) -> Color {
        let hash = keyword.utf8.reduce(UInt64(5381)) { ($0 &<< 5) &+ $0 &+ UInt64($1) }
        return topicColors[Int(hash % UInt64(topicColors.count))]
    }
}
