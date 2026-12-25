//
//  SettingsToggle.swift
//  PVR Client
//
//  A setting that is on or off
//

import SwiftUI

struct SettingsToggle: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool
    var identifier = ""

    var body: some View {
        #if os(tvOS)
        Button { isOn.toggle() } label: {
            TVSettingsRowLabel(title: title, subtitle: subtitle) { TVSettingsSwitch(isOn: isOn) }
        }
        .buttonStyle(TVMidnightButtonStyle())
        .accessibilityIdentifier(identifier)
        #else
        SettingsRow(title: title, subtitle: subtitle) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(MidnightToggleStyle())
                .accessibilityIdentifier(identifier)
        }
        #endif
    }
}
