//
//  MidnightRowFacts.swift
//  PVR Client
//
//  The right-hand column of a list row: its state, then short facts
//

import SwiftUI

#if !os(iOS)
struct MidnightRowFacts<Chip: View>: View {
    var facts: [String?] = []
    @ViewBuilder let chip: Chip

    var body: some View {
        VStack(alignment: .trailing, spacing: Theme.Row.spacing + 1) {
            chip
            ForEach(facts.compactMap(\.self), id: \.self) { fact in
                Text(fact).rowText(.meta)
            }
        }
        #if os(tvOS)
        .frame(minWidth: 150, alignment: .trailing)
        #else
        .frame(width: 104, alignment: .trailing)
        #endif
    }
}
#endif
