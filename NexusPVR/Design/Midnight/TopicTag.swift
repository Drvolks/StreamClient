//
//  TopicTag.swift
//  PVR Client
//
//  Names the user's topic something matches
//

import SwiftUI

struct TopicTag: View {
    let topic: String

    var body: some View {
        Text(topic)
            .lineLimit(1)
            .badgeLabel()
            .foregroundStyle(MidnightPalette.topicInk)
            .background(MidnightPalette.topic, in: Theme.badgeShape)
    }
}
