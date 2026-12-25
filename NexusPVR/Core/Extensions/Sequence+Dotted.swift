//
//  Sequence+Dotted.swift
//  PVR Client
//
//  Joins the known facts of a row or header
//

import Foundation

nonisolated extension Sequence where Element == String? {
    /// "ABC · 45 min", without the missing and empty parts; nil when there
    /// are none.
    var dotted: String? {
        compactMap { $0?.nonEmpty }.joined(separator: " · ").nonEmpty
    }
}
