//
//  TileColors.swift
//  PVR Client
//
//  Brand colors as UIColor for the Top Shelf tiles
//

import UIKit

enum TileColors {
    #if DISPATCHERPVR
    static let accent = UIColor(hex: 0x438f7f)
    static let background = UIColor(hex: 0x121214)
    static let surfaceElevated = UIColor(hex: 0x242428)
    static let textPrimary = UIColor(hex: 0xf0f0f2)
    static let textSecondary = UIColor(hex: 0xb0b0b8)
    static let liveRed = UIColor(hex: 0xd94848)
    #else
    static let accent = UIColor(hex: 0x00a8e8)
    static let background = UIColor(hex: 0x0f0f0f)
    static let surfaceElevated = UIColor(hex: 0x1a1a1a)
    static let textPrimary = UIColor.white
    static let textSecondary = UIColor(hex: 0xb3b3b3)
    static let liveRed = UIColor(hex: 0xe91e63)
    #endif
}

private extension UIColor {
    convenience init(hex: Int) {
        func channel(_ shift: Int) -> CGFloat { CGFloat((hex >> shift) & 0xFF) / 255 }
        self.init(red: channel(16), green: channel(8), blue: channel(0), alpha: 1)
    }
}
