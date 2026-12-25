//
//  MD5Hasher.swift
//  nextpvr-apple-client
//
//  MD5 hashing utility for NextPVR authentication
//

import Foundation
import CryptoKit

nonisolated enum MD5Hasher {
    static func hash(_ string: String) -> String {
        Insecure.MD5.hash(data: Data(string.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// What NextPVR's `session.login` expects.
    static func login(pin: String, salt: String) -> String {
        hash(":\(hash(pin)):\(salt)")
    }
}
