//
//  Array+Extensions.swift
//  PVR Client
//
//  Array helpers
//

import Foundation

nonisolated extension Array where Element: Equatable {
    mutating func appendIfMissing(_ element: Element) {
        if !contains(element) { append(element) }
    }
}
