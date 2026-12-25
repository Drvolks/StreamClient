//
//  DispatcharrTokenPair.swift
//  DispatcherPVR
//
//  The JWT pair from a sign-in or a renewal
//

import Foundation

nonisolated struct DispatcharrTokenPair: Decodable {
    let access: String
    /// Renewals only send one on servers that rotate refresh tokens.
    let refresh: String?
}
