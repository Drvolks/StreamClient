//
//  LocalNetworkAddress.swift
//  PVR Client
//
//  IPv4 addresses on the local network
//

import Foundation

nonisolated enum LocalNetworkAddress {
    /// This device's address, for the Apple TV's temporary log page.
    static func ipv4() -> String? {
        preferred(interfaces().map { ($0.name, text($0.address)) })
    }

    /// en0, then any other en* (Ethernet, Wi-Fi), then whatever is left.
    static func preferred(_ candidates: [(name: String, address: String)]) -> String? {
        let candidate = candidates.first { $0.name == "en0" } ?? candidates.first { $0.name.hasPrefix("en") } ?? candidates.first
        return candidate?.address
    }

    /// The other addresses on this device's network.
    static func neighbors() -> [String] {
        interfaces().first { $0.name.hasPrefix("en") || $0.name.hasPrefix("bridge") }
            .map { neighbors(of: $0.address, mask: $0.mask) } ?? []
    }

    /// At most 1,023 of them, on a large network.
    static func neighbors(of address: UInt32, mask: UInt32) -> [String] {
        (0...min(~mask, 1023)).dropFirst().map { address & mask | $0 }.filter { $0 != address }.map(text)
    }

    private static func text(_ address: UInt32) -> String {
        [24, 16, 8, 0].map { String(address >> $0 & 0xFF) }.joined(separator: ".")
    }

    private static func interfaces() -> [(name: String, address: UInt32, mask: UInt32)] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        func number(_ address: UnsafeMutablePointer<sockaddr>) -> UInt32 {
            address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
        }
        return sequence(first: first, next: { $0.pointee.ifa_next }).compactMap { pointer in
            let entry = pointer.pointee
            let flags = Int32(entry.ifa_flags)
            guard let address = entry.ifa_addr, let mask = entry.ifa_netmask,
                  address.pointee.sa_family == UInt8(AF_INET),
                  flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0,
                  // 169.254.x.x: no address was given out
                  number(address) >> 16 != 0xA9FE else { return nil }
            return (String(cString: entry.ifa_name), number(address), number(mask))
        }
    }
}
