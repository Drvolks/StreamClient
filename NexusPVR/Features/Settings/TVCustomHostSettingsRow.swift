//
//  TVCustomHostSettingsRow.swift
//  nextpvr-apple-client
//
//  Settings › Server on Apple TV: the optional custom host (#165).
//

#if os(tvOS)
import SwiftUI

/// Edits the custom host on Apple TV, without unlinking the server.
///
/// There is no mode picker: Apple TV has no cellular, so a custom host entered
/// here is used for every request ("Always"). The host and its mode sync with
/// the other devices through iCloud; when one of them chose another mode, the
/// TV keeps the server address and the row is disabled.
struct TVCustomHostSettingsRow: View {
    @EnvironmentObject private var client: PVRClient

    @StateObject private var model = CustomHostViewModel()
    @State private var requestKeyboard = false

    var body: some View {
        Button {
            model.load(from: client.config)
            requestKeyboard = true
        } label: {
            TVSettingsRowLabel(title: "Custom Host", subtitle: subtitle, value: customHost.nonEmpty ?? "None")
        }
        .buttonStyle(TVMidnightButtonStyle())
        .disabled(usesOtherMode)
        .opacity(usesOtherMode ? 0.45 : 1)
        .accessibilityIdentifier("custom-host-field")
        .tvKeyboard(
            "https://pvr.example.com", text: $model.host, isRequested: $requestKeyboard, returnKey: .done, isURL: true
        ) { isEditing in
            // Done (or leaving the keyboard) applies what was typed.
            guard !isEditing else { return }
            // A host entered here is always used; clearing it leaves the mode alone.
            if model.hasHost { model.mode = .always }
            model.apply(to: client)
        }
    }

    /// The config isn't published; applying one redraws the row through the
    /// model.
    private var customHost: String { client.config.customHost.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// A host set on another device for a mode Apple TV doesn't use.
    private var usesOtherMode: Bool {
        !customHost.isEmpty && client.config.customHostMode != .always
    }

    private var subtitle: String {
        if let error = model.error { return error }
        if usesOtherMode {
            return "Set to “\(client.config.customHostMode.label)” on another device, so Apple TV uses the "
                + "server address. Choose Always there to use it here."
        }
        return customHost.isEmpty
            ? "Optional second address for this server, such as its public URL."
            : "Every request and stream goes through this address."
    }
}
#endif
