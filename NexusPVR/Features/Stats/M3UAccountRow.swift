//
//  M3UAccountRow.swift
//  PVR Client
//
//  An M3U account on the Status page
//

import SwiftUI

#if DISPATCHERPVR && !os(tvOS)
struct M3UAccountRow: View {
    let account: M3UAccount

    var body: some View {
        HStack(alignment: .top, spacing: Theme.spacingMD) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(account.name)
                        .font(.archivo(15.5, .extraBold))
                        .foregroundStyle(MidnightPalette.ink)
                        .lineLimit(1)
                    StateChip(state: account.accountType?.lowercased() == "xtream_codes" ? "XC" : "STD")
                }
                Text(account.serverUrl)
                    .midnightMeta(11)
                    .foregroundStyle(MidnightPalette.inkSoft)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer(minLength: Theme.spacingSM)
            VStack(alignment: .trailing, spacing: 6) {
                StateChip(state: account.status)
                if let updated = account.updatedAt.flatMap(EPGDate.iso8601) {
                    Text(updated, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                        .midnightMeta(10.5)
                        .foregroundStyle(MidnightPalette.inkFaint)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .midnightRule()
    }
}
#endif
