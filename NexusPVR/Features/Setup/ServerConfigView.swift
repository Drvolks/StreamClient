//
//  ServerConfigView.swift
//  PVR Client
//
//  Form for the address of the server and the credentials
//

import SwiftUI

struct ServerConfigView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var client: PVRClient
    @StateObject private var model: ServerConfigViewModel

    init(config: ServerConfig) {
        _model = StateObject(wrappedValue: ServerConfigViewModel(config: config))
    }

    var body: some View {
        page
            .errorAlert($model.error, title: "Connection Error")
            // Hold off iCloud config syncs while this sheet is up so an incoming
            // config can't replace the address being typed mid-connect.
            .onAppear { ServerConfigSyncGate.acquire() }
            .onDisappear { ServerConfigSyncGate.release() }
    }

    private func save() {
        Task { if await model.save(client: client) { dismiss() } }
    }

    private var addressHint: String {
        let format = "Format: http://host:port/path  ·  default port: \(Brand.defaultPort)"
        #if os(iOS)
        return "\(format)\n\(Brand.serverFooter)"
        #else
        return format
        #endif
    }

    @ViewBuilder
    private var sections: some View {
        SetupSection(title: "Server Address", systemImage: "network", footer: addressHint) {
            SetupField(label: "URL", prompt: "http://192.168.1.100:\(Brand.defaultPort)", text: $model.url)
                #if os(iOS)
                .keyboardType(.URL)
                .multilineTextAlignment(.trailing)
                #endif
        }
        SetupSection(title: "Authentication", systemImage: "lock", footer: Brand.authFooter) {
            CredentialFields(config: $model.config, usesApiKey: model.usesApiKey)
            CredentialModeButton(usesApiKey: $model.usesApiKey)
                #if os(tvOS)
                .buttonStyle(AccentButtonStyle(isProminent: false))
                #else
                .foregroundStyle(Theme.accent)
                #if os(macOS)
                .buttonStyle(.plain)
                .padding(.leading, 78)
                #endif
                #endif
        }
    }

    #if !os(iOS)
    private var connecting: some View {
        HStack {
            ProgressView()
                .tint(Theme.accent)
                #if os(macOS)
                .controlSize(.small)
                #endif
            Text("Connecting...")
                .foregroundStyle(Theme.textSecondary)
        }
    }
    #endif

    #if os(iOS)
    private var page: some View {
        NavigationStack {
            Form { sections }
                .navigationTitle("Server Setup")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if model.isConnecting {
                            ProgressView()
                                .tint(Theme.accent)
                        } else {
                            Button("Save", action: save)
                                .disabled(!model.canSave)
                        }
                    }
                }
        }
    }
    #elseif os(tvOS)
    private var page: some View {
        NavigationStack {
            VStack(spacing: Theme.spacingLG) {
                ScrollView {
                    VStack(spacing: Theme.spacingLG) { sections }
                        .padding()
                }
                // Outside the ScrollView so always reachable
                if model.isConnecting { connecting }
                HStack(spacing: Theme.spacingMD) {
                    Button { dismiss() } label: { Text("Cancel").frame(maxWidth: .infinity) }
                        .buttonStyle(AccentButtonStyle(isProminent: false))
                    Button(action: save) { Text("Save").frame(maxWidth: .infinity) }
                        .buttonStyle(AccentButtonStyle())
                        .disabled(!model.canSave)
                }
                .padding([.horizontal, .bottom])
                .focusSection()
            }
            .navigationTitle("Server Setup")
        }
        .background(Theme.background.ignoresSafeArea())
    }
    #else
    private var page: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Theme.spacingLG) {
                    VStack(spacing: Theme.spacingSM) {
                        Image(systemName: "server.rack")
                            .font(.system(size: 40))
                            .foregroundStyle(Theme.accent)
                        Text("Connect to \(Brand.serverName)")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(Brand.serverFooter)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.top, Theme.spacingLG)
                    .padding(.bottom, Theme.spacingSM)
                    sections
                }
                .padding(.horizontal, Theme.spacingLG)
                .padding(.bottom, Theme.spacingMD)
            }
            Divider()
            HStack {
                if model.isConnecting { connecting }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.canSave)
            }
            .padding(Theme.spacingMD)
        }
        .frame(minWidth: 500, minHeight: 450)
        .background(Theme.background)
    }
    #endif
}

#Preview {
    ServerConfigView(config: .default)
        .environmentObject(PVRClient())
        .preferredColorScheme(.dark)
}
