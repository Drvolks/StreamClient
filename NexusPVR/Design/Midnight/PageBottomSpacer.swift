//
//  PageBottomSpacer.swift
//  PVR Client
//
//  Room under the last item of a page
//

import SwiftUI

struct PageBottomSpacer: View {
    var body: some View {
        #if os(iOS)
        // Clears the floating bottom bar.
        Color.clear.frame(height: 120)
        #else
        Color.clear.frame(height: Theme.spacingLG)
        #endif
    }
}
