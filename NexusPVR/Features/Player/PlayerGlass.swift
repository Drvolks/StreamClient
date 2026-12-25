//
//  PlayerGlass.swift
//  nextpvr-apple-client
//
//  Grounds that keep white controls and notices readable over any video
//

import SwiftUI

extension View {
    /// Dark glass whatever the app theme: what sits on it is white.
    @ViewBuilder
    func playerControlGround() -> some View {
        if #available(iOS 26, macOS 26, tvOS 26, *) {
            glassEffect(.regular.interactive(), in: Circle())
                .environment(\.colorScheme, .dark)
        } else {
            background(.black.opacity(0.35), in: Circle())
                .overlay { Circle().stroke(.white.opacity(0.15), lineWidth: 1) }
                .shadow(color: .black.opacity(0.85), radius: 4, x: 0, y: 1)
                .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 2)
        }
    }

    @ViewBuilder
    func playerHUDGround() -> some View {
        if #available(iOS 26, macOS 26, tvOS 26, *) {
            glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .environment(\.colorScheme, .dark)
        } else {
            background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}
