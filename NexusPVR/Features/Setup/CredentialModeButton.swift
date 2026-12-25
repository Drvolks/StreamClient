//
//  CredentialModeButton.swift
//  PVR Client
//
//  Switches between a user name and an API key (Dispatcharr)
//

import SwiftUI

struct CredentialModeButton: View {
    @Binding var usesApiKey: Bool

    var body: some View {
        if Brand.authType == .usernamePassword {
            Button(usesApiKey ? "Use Username & Password" : "Use API Key") { usesApiKey.toggle() }
        }
    }
}
