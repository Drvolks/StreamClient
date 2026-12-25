//
//  SettingsTopicRows.swift
//  PVR Client
//
//  Settings > Topics: add, reorder and remove topics
//

import SwiftUI

struct SettingsTopicRows: View {
    @EnvironmentObject private var model: SettingsViewModel
    #if os(tvOS)
    @EnvironmentObject private var appState: AppState
    @State private var requestKeyboard = false
    @FocusState private var isAddFocused: Bool
    #endif

    private let addTitle = "Add a topic"
    private let addSubtitle = "Matched against program titles, subtitles and descriptions."

    var body: some View {
        addRow
        if model.keywords.isEmpty {
            SettingsNote(text: "No topics yet.")
        } else {
            ForEach(model.keywords, id: \.self, content: row)
        }
    }

    #if os(tvOS)
    private var addRow: some View {
        Button { requestKeyboard = true } label: {
            TVSettingsRowLabel(title: addTitle, subtitle: addSubtitle) {
                Image(systemName: "plus")
                    .font(.system(size: Theme.scaledFont(22), weight: .heavy))
                    .foregroundStyle(MidnightPalette.accent)
            }
        }
        .buttonStyle(TVMidnightButtonStyle())
        .focused($isAddFocused)
        .accessibilityIdentifier("keyword-text-field")
        .tvKeyboard("e.g. Cycling", text: $model.newTopic, isRequested: $requestKeyboard, returnKey: .done) { isEditing in
            // Done (or leaving the keyboard) adds what was typed.
            if !isEditing { model.addTopic() }
        }
        .onAppear {
            DispatchQueue.main.async { isAddFocused = true }
        }
    }

    /// Selecting a topic offers to move or remove it.
    private func row(_ topic: String) -> some View {
        Button {
            var options: [SettingsPopupOption] = []
            if topic != model.keywords.first {
                options.append(SettingsPopupOption(title: "Move Up") { model.moveTopic(topic, by: -1) })
            }
            if topic != model.keywords.last {
                options.append(SettingsPopupOption(title: "Move Down") { model.moveTopic(topic, by: 1) })
            }
            options.append(SettingsPopupOption(title: "Remove Topic", isCurrent: true, isDestructive: true) {
                model.removeTopic(topic)
            })
            appState.settings.popup = SettingsPopup(title: topic, options: options)
        } label: {
            TVSettingsRowLabel(title: topic, value: appState.topicKeywordMatchCounts[topic]?.counted("program") ?? "")
        }
        .buttonStyle(TVMidnightButtonStyle())
        .accessibilityIdentifier("settings-topic-\(topic)")
    }
    #else
    @ViewBuilder
    private var addRow: some View {
        #if os(iOS)
        // A phone is too narrow for the field beside the label.
        VStack(alignment: .leading, spacing: 8) {
            SettingsRow(title: addTitle, subtitle: addSubtitle)
            addControls
        }
        .padding(.bottom, 10)
        .midnightRule()
        #else
        SettingsRow(title: addTitle, subtitle: addSubtitle) { addControls }
        #endif
    }

    private var addControls: some View {
        HStack(spacing: 8) {
            TextField("e.g. Cycling", text: $model.newTopic)
                .font(.archivo(13))
                #if os(iOS)
                .frame(maxWidth: .infinity)
                .submitLabel(.done)
                #else
                .frame(width: 200)
                #endif
                .midnightField()
                .onSubmit(model.addTopic)
                .accessibilityIdentifier("keyword-text-field")
            Button("Add", action: model.addTopic)
                .buttonStyle(MidnightFieldButtonStyle())
                .fixedSize()
                .disabled(model.newTopic.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("add-keyword-confirm")
        }
    }

    private func row(_ topic: String) -> some View {
        SettingsRow(title: topic) {
            HStack(spacing: 6) {
                moveButton(topic, "up", by: -1, isDisabled: topic == model.keywords.first)
                moveButton(topic, "down", by: 1, isDisabled: topic == model.keywords.last)
                Button("Remove") { model.removeTopic(topic) }
                    .buttonStyle(MidnightOutlineButtonStyle(isDestructive: true))
                    .fixedSize()
            }
        }
    }

    private func moveButton(_ topic: String, _ direction: String, by offset: Int, isDisabled: Bool) -> some View {
        Button { model.moveTopic(topic, by: offset) } label: {
            Image(systemName: "arrow.\(direction)").frame(width: 14, height: 14)
        }
        .buttonStyle(MidnightOutlineButtonStyle())
        .disabled(isDisabled)
        .accessibilityLabel("Move \(topic) \(direction)")
    }
    #endif
}
