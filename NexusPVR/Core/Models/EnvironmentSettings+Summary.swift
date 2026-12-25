//
//  EnvironmentSettings+Summary.swift
//  PVR Client
//
//  The server's public address in one line (#112)
//

import Foundation

nonisolated extension EnvironmentSettings {
    var summary: String {
        if !ipLookupEnabled { return "IP lookup disabled on server" }
        if ipLookupPending { return "Looking up…" }
        if publicIP == nil && (countryName ?? countryCode) == nil { return "No IP info reported by server" }
        let address = publicIP ?? "—"
        return location.map { "\(address) (\($0))" } ?? address
    }

    /// "City, Country", or the country alone when it names the city.
    private var location: String? {
        let country = countryName ?? countryCode
        guard let city, country?.contains(city) != true else { return country }
        return [city, country].compactMap { $0 }.joined(separator: ", ")
    }
}
