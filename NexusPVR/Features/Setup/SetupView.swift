//
//  SetupView.swift
//  PVR Client
//
//  What opens until a server is configured
//

import SwiftUI

struct SetupView: View {
    /// Opens the server form with these values.
    let configure: (ServerConfig) -> Void

    @EnvironmentObject private var client: PVRClient
    @StateObject private var model = SetupViewModel()
    @State private var scan: Task<Void, Never>?
    /// The host of a server, or `findButton`.
    @FocusState private var focused: String?
    private static let findButton = "find"

    var body: some View {
        VStack(spacing: Theme.spacingXL) {
            Spacer()
            VStack(spacing: Theme.spacingMD) {
                Image(systemName: "tv.and.mediabox")
                    .font(.system(size: 80))
                    .foregroundStyle(Theme.accent)
                Text(Brand.appName)
                    .font(.displayLarge)
                    .foregroundStyle(Theme.textPrimary)
            }
            if model.hasScanned {
                foundServers
                Spacer()
                Button { configure(model.config) } label: { Label("Configure Server Manually", systemImage: "gear") }
                    .buttonStyle(AccentButtonStyle())
                    .padding()
            } else {
                form
                Spacer()
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .onDisappear { scan?.cancel() }
    }

    private var form: some View {
        VStack(spacing: Theme.spacingMD) {
            Text("Enter your \(Brand.authType == .pin ? "\(Brand.serverName) PIN" : "credentials") to find servers on your network.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)

            VStack(spacing: Theme.spacingSM) {
                CredentialFields(config: $model.credentials, usesApiKey: model.usesApiKey, isBoxed: true)
            }
            .frame(maxWidth: 400)
            .onSubmit {
                guard model.canScan else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    focused = Self.findButton
                }
            }

            Button { scan = Task { await model.scan() } } label: {
                Label("Find or Configure Server", systemImage: "magnifyingglass")
            }
            .focused($focused, equals: Self.findButton)
            .buttonStyle(AccentButtonStyle())
            .disabled(!model.canScan)

            CredentialModeButton(usesApiKey: $model.usesApiKey)
                .buttonStyle(AccentButtonStyle())
        }
        .padding(.horizontal, Theme.spacingLG)
    }

    @ViewBuilder
    private var foundServers: some View {
        if !model.servers.isEmpty {
            VStack(spacing: Theme.spacingSM) {
                HStack {
                    Text("Servers Found")
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    if model.isScanning {
                        ProgressView()
                            .tint(Theme.accent)
                            .scaleEffect(0.6)
                    }
                }
                ForEach(model.servers) { server in
                    Button { select(server) } label: { DiscoveredServerRow(server: server) }
                        #if os(tvOS)
                        .buttonStyle(.card)
                        #else
                        .buttonStyle(.plain)
                        #endif
                        .focused($focused, equals: server.host)
                }
            }
            .frame(maxWidth: 400)
            #if os(tvOS)
            .onAppear { focused = model.servers.first?.host }
            #endif
        } else if model.isScanning {
            HStack(spacing: Theme.spacingSM) {
                ProgressView()
                    .tint(Theme.accent)
                    #if os(tvOS)
                    .scaleEffect(0.8)
                    #endif
                Text("Scanning local network...")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.top, Theme.spacingMD)
        }
    }

    private func select(_ server: DiscoveredServer) {
        let config = model.config(for: server)
        guard !server.needsCredentials else { return configure(config) }
        config.save()
        client.updateConfig(config)
    }
}
