//
//  TLSState.swift
//  PVR Client
//
//  How a Dispatcharr server reaches Redis or PostgreSQL (#112)
//

import Foundation

nonisolated struct TLSState: Codable, Equatable, Sendable {
    let enabled: Bool
    let verify: Bool?
    let mtls: Bool?
}
