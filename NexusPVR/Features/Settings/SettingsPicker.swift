//
//  SettingsPicker.swift
//  PVR Client
//
//  A setting chosen from a list: a menu, or a popup on Apple TV
//

import SwiftUI

struct SettingsPicker<Value: Hashable>: View {
    private let title: String
    private let subtitle: String?
    @Binding private var selection: Value
    private let options: [(label: String, value: Value)]
    private let identifier: String

    #if os(tvOS)
    @EnvironmentObject private var appState: AppState
    #endif

    init(
        _ title: String, subtitle: String? = nil, selection: Binding<Value>,
        options: [(label: String, value: Value)], identifier: String = ""
    ) {
        self.title = title
        self.subtitle = subtitle
        _selection = selection
        self.options = options
        self.identifier = identifier
    }

    /// Offers every case of an enum.
    init(
        _ title: String, subtitle: String? = nil, selection: Binding<Value>,
        label: KeyPath<Value, String>, identifier: String = ""
    ) where Value: CaseIterable {
        self.init(title, subtitle: subtitle, selection: selection,
                  options: Value.allCases.map { ($0[keyPath: label], $0) }, identifier: identifier)
    }

    var body: some View {
        #if os(tvOS)
        Button {
            appState.settings.popup = SettingsPopup(title: title, options: options.map { option in
                SettingsPopupOption(title: option.label, isCurrent: option.value == selection) { selection = option.value }
            })
        } label: {
            TVSettingsRowLabel(title: title, subtitle: subtitle, value: options.first { $0.value == selection }?.label ?? "")
        }
        .buttonStyle(TVMidnightButtonStyle())
        .accessibilityIdentifier(identifier)
        #else
        SettingsRow(title: title, subtitle: subtitle) {
            MidnightPicker(title: title, selection: $selection, options: options)
                .accessibilityIdentifier(identifier)
        }
        #endif
    }
}
