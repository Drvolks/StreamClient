//
//  TVSettingsPopupView.swift
//  PVR Client
//
//  The choices of one setting, over the Settings page
//

import SwiftUI

#if os(tvOS)
struct TVSettingsPopupView: View {
    let popup: SettingsPopup
    let close: () -> Void

    /// Index of the option; past the last one is Cancel.
    @FocusState private var focusedOption: Int?

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture(perform: close)

            VStack(alignment: .leading, spacing: Theme.spacingMD) {
                Text(popup.title)
                    .midnightDisplay(Theme.scaledFont(28))
                    .foregroundStyle(MidnightPalette.ink)
                VStack(spacing: 6) {
                    ForEach(options.indices, id: \.self) { index in
                        Button {
                            options[index].select()
                            close()
                        } label: {
                            TVSettingsPopupLabel(option: options[index], isCancel: index == popup.options.count)
                        }
                        .buttonStyle(TVMidnightButtonStyle())
                        .focused($focusedOption, equals: index)
                    }
                }
            }
            .padding(Theme.spacingLG)
            .frame(maxWidth: 920)
            .background(MidnightPalette.railHead)
            .overlay { Rectangle().strokeBorder(MidnightPalette.line, lineWidth: 1) }
            .midnightRule(MidnightPalette.accent, edge: .top, height: 4)
            .onAppear {
                DispatchQueue.main.async {
                    focusedOption = options.firstIndex(where: \.isCurrent) ?? popup.options.count
                }
            }
            .onExitCommand(perform: close)
        }
    }

    private var options: [SettingsPopupOption] { popup.options + [SettingsPopupOption(title: "Cancel") {}] }
}
#endif
