//
//  Int+Counted.swift
//  PVR Client
//
//  "1 episode", "3 episodes"
//

import Foundation

nonisolated extension Int {
    func counted(_ noun: String) -> String {
        "\(self) \(noun)\(self == 1 ? "" : "s")"
    }
}
