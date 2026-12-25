//
//  CustomHostSettingsRows.swift
//  PVR Client
//
//  The custom host in Settings > Server. Changes are applied when a field loses
//  focus or Return is pressed, and at once for the mode.
//

import SwiftUI

#if !os(tvOS)
struct CustomHostSettingsRows: View {
    @EnvironmentObject private var client: PVRClient
    @StateObject private var model = CustomHostViewModel()
    @FocusState private var isHostFocused: Bool
    @FocusState private var isWiFiFocused: Bool

    var body: some View {
        SettingsRow(title: "Custom Host", subtitle: model.error) {
            TextField("https://pvr.example.com", text: $model.host)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(MidnightPalette.ink)
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .submitLabel(.done)
                .frame(maxWidth: 220)
                #else
                .frame(maxWidth: 340)
                #endif
                .autocorrectionDisabled()
                .focused($isHostFocused)
                .onSubmit(apply)
                .midnightField(isFocused: isHostFocused)
                .accessibilityIdentifier("custom-host-field")
        }
        .onAppear { model.load(from: client.config) }
        .onChange(of: isHostFocused) { if !isHostFocused { apply() } }

        SettingsPicker("Use Custom Host", subtitle: summary, selection: $model.mode, label: \.label,
                       identifier: "custom-host-mode-picker")
            .disabled(!model.hasHost)
            .onChange(of: model.mode, apply)

        if model.mode == .outsideWiFiNetwork {
            SettingsRow(title: "Wi-Fi Network", subtitle: "Saved on this device. Match the name exactly, including case and spaces.") {
                TextField("My Home Wi-Fi", text: $model.wiFiSSID)
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
                    #endif
                    .autocorrectionDisabled()
                    .focused($isWiFiFocused)
                    .onSubmit(apply)
                    .frame(maxWidth: 220)
                    .midnightField(isFocused: isWiFiFocused)
                    .accessibilityIdentifier("custom-host-wifi-field")
            }
            .onChange(of: isWiFiFocused) { if !isWiFiFocused { apply() } }
            SettingsRow(title: "Wi-Fi Name Access", subtitle: "Allow Location access in system Settings (Precise Location on iPhone/iPad). Wi-Fi names may be unavailable due to permissions, VPNs, or platform restrictions; the custom host is used then.") {
                Button("Allow Wi-Fi Name Access") { WiFiNamePermission.shared.request() }
                    .accessibilityIdentifier("custom-host-wifi-permission")
            }
        }
    }

    private func apply() {
        model.apply(to: client)
    }

    private var summary: String {
        guard model.hasHost else {
            return "Optional second address for this server, such as its public URL. "
                + "Edit it at any time without unlinking."
        }
        switch model.mode {
        case .cellularOnly:
            #if os(macOS)
            return "Used while this Mac is on an iPhone hotspot; the address above is used on "
                + "other networks, and on Apple TV. Applies to the next request or stream."
            #else
            return "Used on cellular or a personal hotspot; the address above is used on Wi-Fi "
                + "and wired networks, and on Apple TV. Applies to the next request or stream."
            #endif
        case .always:
            return "Every request and stream goes through the custom host, on Apple TV too."
        case .outsideWiFiNetwork:
            return "Use the primary address on this Wi-Fi; otherwise use the custom host. "
                + "An empty or unreadable Wi-Fi name uses the custom host. Apple TV uses the "
                + "address above. Applies to the next request or stream."
        }
    }
}
#endif
