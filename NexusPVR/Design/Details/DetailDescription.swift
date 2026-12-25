//
//  DetailDescription.swift
//  PVR Client
//
//  What a program or recording is about, in its details
//

import SwiftUI

struct DetailDescription: View {
    let description: String?
    let genres: [String]?
    let series: SeriesInfo?

    private var text: String {
        var paragraphs = [description?.nonBlank]
        #if os(tvOS)
        if let genres, !genres.isEmpty {
            paragraphs.append("Categories: " + genres.joined(separator: ", "))
        }
        #endif
        return paragraphs.compactMap(\.self).joined(separator: "\n\n")
    }

    var body: some View {
        if !text.isEmpty || series != nil {
            VStack(alignment: .leading, spacing: Theme.spacingSM) {
                Text("Description")
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                if !text.isEmpty {
                    Text(text)
                        .font(.body)
                        .foregroundStyle(Theme.textSecondary)
                }
                if let series {
                    Text(series.displayString)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(Theme.accent)
                }
            }
            .detailPanel()
        }
    }
}

extension View {
    /// The plate behind a group of facts in the details.
    func detailPanel() -> some View {
        padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface.opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
    }
}
