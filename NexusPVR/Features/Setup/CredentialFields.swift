//
//  CredentialFields.swift
//  PVR Client
//
//  PIN, or user name and password, or API key
//

import SwiftUI

struct CredentialFields: View {
    @Binding var config: ServerConfig
    let usesApiKey: Bool
    /// See `SetupField.isBoxed`.
    var isBoxed = false

    var body: some View {
        if Brand.authType == .pin {
            SetupField(label: "PIN", prompt: isBoxed ? "PIN" : "Enter PIN", text: $config.pin, isBoxed: isBoxed)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
        } else if usesApiKey {
            SetupField(label: "API Key", text: $config.apiKey, isSecure: true, isBoxed: isBoxed)
                .textContentType(.password)
        } else {
            SetupField(label: "Username", text: $config.username, isBoxed: isBoxed)
                .textContentType(.username)
            SetupField(label: "Password", text: $config.password, isSecure: true, isBoxed: isBoxed)
                .textContentType(.password)
        }
    }
}
