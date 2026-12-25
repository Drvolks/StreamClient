//
//  ServerProbe.swift
//  PVR Client
//
//  Looks for a server at an address, on the default port, and tries the
//  credentials on it
//

import Foundation

nonisolated struct ServerProbe {
    let config: ServerConfig

    #if DISPATCHERPVR
    /// Only a server that accepts the credentials.
    func server(at host: String) async -> DiscoveredServer? {
        if !config.apiKey.isEmpty {
            // Open to every signed-in user, whatever their role.
            let answer = await fetch(host, "/api/accounts/users/me/", headers: [
                "X-API-Key": config.apiKey, "Accept": "application/json"
            ])
            return answer?.status.isHTTPSuccess == true ? DiscoveredServer(host: host) : nil
        }
        let credentials = ["username": config.username, "password": config.password]
        guard let token = await fetch(host, "/api/accounts/token/", post: credentials) else { return nil }
        if token.status == 200 { return DiscoveredServer(host: host) }
        // The password may be the user's XC password rather than the account's.
        let query = "username=\(config.username.urlEncoded())&password=\(config.password.urlEncoded())"
        let answer = await fetch(host, "/player_api.php?\(query)")
        return answer?.status.isHTTPSuccess == true ? DiscoveredServer(host: host) : nil
    }
    #else
    func server(at host: String) async -> DiscoveredServer? {
        let service = "/services/service?format=json&method="
        guard let answer = await fetch(host, service + "session.initiate&ver=1.0&device=probe"),
              (200...399).contains(answer.status) else { return nil }

        var server = DiscoveredServer(host: host, needsCredentials: true)
        guard let session = try? JSONDecoder().decode(SessionInitiateResponse.self, from: answer.data) else { return server }
        server.name = session.serverName?.nonEmpty ?? server.name
        if let sid = session.sid, let salt = session.salt,
           let login = await fetch(
            host, service + "session.login&sid=\(sid)&md5=\(MD5Hasher.login(pin: config.pin, salt: salt))"
           ) {
            let response = try? JSONDecoder().decode(SessionLoginResponse.self, from: login.data)
            server.needsCredentials = response?.isSuccess != true
        }
        return server
    }
    #endif

    private func fetch(
        _ host: String, _ path: String, headers: [String: String] = [:], post body: [String: String]? = nil
    ) async -> (data: Data, status: Int)? {
        guard let url = URL(string: "http://\(host):\(Brand.defaultPort)\(path)") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 3
        request.allHTTPHeaderFields = headers
        if let body {
            request.httpMethod = "POST"
            request.httpBody = try? JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let status = response.httpStatus else { return nil }
        return (data, status)
    }
}
