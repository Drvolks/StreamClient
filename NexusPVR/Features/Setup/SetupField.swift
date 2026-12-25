//
//  SetupField.swift
//  PVR Client
//
//  A labelled text field of the server form and the start screen
//

import SwiftUI

struct SetupField: View {
    let label: String
    var prompt: String?
    @Binding var text: String
    var isSecure = false
    /// In a box of its own without a label, for the start screen.
    var isBoxed = false

    var body: some View {
        #if os(tvOS)
        field
        #else
        if isBoxed {
            field
                .padding(Theme.spacingMD)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusSM))
        } else {
            #if os(macOS)
            HStack {
                Text(label)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 70, alignment: .trailing)
                field
                    .textFieldStyle(.roundedBorder)
            }
            #else
            LabeledContent(label) { field }
            #endif
        }
        #endif
    }

    private var field: some View {
        Group {
            if isSecure {
                SecureField(prompt ?? label, text: $text)
            } else {
                TextField(prompt ?? label, text: $text)
            }
        }
        .autocorrectionDisabled()
        #if os(iOS)
        .textInputAutocapitalization(.never)
        #endif
    }
}
