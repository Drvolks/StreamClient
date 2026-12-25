//
//  SessionStarter.swift
//  PVR Client
//
//  Signs in to the server at launch and when the app comes back
//

import Combine
import Foundation

@MainActor
final class SessionStarter: ObservableObject {
    /// Set when the server rejects the saved credentials.
    @Published var signInError: String?

    private let retryDelays: [Double]
    /// The sign-in under way.
    private(set) var task: Task<Void, Never>?
    private var resumeTask: Task<Void, Never>?
    /// The server `task` is for, or was.
    private var server: ServerConfig?

    init(retryDelays: [Double] = [0.75, 1.5, 3, 5]) {
        self.retryDelays = retryDelays
    }

    /// Signs in, then calls `load`, unless this is under way or done for the
    /// configured server.
    func start(client: any PVRClientProtocol, isLoaded: Bool, load: @escaping () async -> Void) {
        let server = client.config.serverIdentity
        if server == self.server, task != nil || (client.isAuthenticated && isLoaded) { return }
        self.server = server
        task?.cancel()
        task = Task {
            if !client.isAuthenticated {
                do {
                    try await retrying(on: client, delays: retryDelays, waitsOutLimit: true, client.authenticate)
                } catch let error as PVRClientError where error.rejectsCredentials && !Task.isCancelled {
                    let credentials = Brand.authType == .pin ? "PIN" : "username, password, or API key"
                    signInError = "Your saved \(credentials) was rejected by the server. Update your server settings to sign in again."
                } catch {
                    // Tried again when the app comes back (#179).
                }
            }
            if client.isAuthenticated, !Task.isCancelled { await load() }
            if !Task.isCancelled { task = nil }
        }
    }

    /// Forgets the server: another one was configured, or none is left.
    func cancel() {
        task?.cancel()
        task = nil
        server = nil
    }

    /// Makes sure the session still works when the app comes back. Skipped
    /// while a live stream is open: signing in again rotates the NextPVR SID,
    /// and the SID that opened `/live` is the one that owns the server-side
    /// handle. Renewals sent under a fresh SID don't reach it, so NextPVR
    /// expires the stream 15 seconds later. Picture in picture makes this
    /// routine (#133).
    func resume(client: any PVRClientProtocol) {
        guard client.isConfigured, !client.hasActiveLiveStream else { return }
        resumeTask?.cancel()
        resumeTask = Task {
            try? await retrying(on: client, delays: retryDelays.prefix(2), waitsOutLimit: false) {
                if !client.hasActiveLiveStream { try await client.resumeSession() }
            }
        }
    }

    /// Calls `signIn` again after each delay while it fails for a reason that
    /// may pass, such as the Apple TV's network not being up yet at launch.
    private func retrying(
        on client: any PVRClientProtocol, delays: some Collection<Double>, waitsOutLimit: Bool,
        _ signIn: () async throws -> Void
    ) async throws {
        let server = client.config
        var delays = delays.map(\.self)[...]
        while !Task.isCancelled, client.isConfigured, client.config.hasSameServer(as: server) {
            do {
                return try await signIn()
            } catch {
                var delay = delays.popFirst()
                if let refusal = error as? PVRClientError {
                    if refusal.rejectsCredentials { delay = nil }
                    // Wait as long as the server asked, once, rather than
                    // retrying into the limit.
                    if case .rateLimited(let retryAfter) = refusal, delay != nil {
                        delay = waitsOutLimit ? retryAfter + 1 : nil
                    }
                }
                guard let delay else { throw error }
                try? await Task.sleep(for: .seconds(delay))
            }
        }
    }
}
