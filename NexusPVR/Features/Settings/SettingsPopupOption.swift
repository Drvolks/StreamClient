//
//  SettingsPopupOption.swift
//  PVR Client
//
//  One line of a Settings popup
//

import Foundation

struct SettingsPopupOption {
    let title: String
    /// Marked, and focused when the popup opens.
    var isCurrent = false
    var isDestructive = false
    let select: () -> Void
}
