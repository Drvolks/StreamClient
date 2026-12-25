//
//  VODView.swift
//  DispatcherPVR
//
//  On Demand (#17): Dispatcharr's movies and series as a poster index, with
//  a page per title. Laid out like the recorded-series pages.
//

#if DISPATCHERPVR
import SwiftUI

struct VODView: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VODBrowser(client: client, appState: appState)
    }
}
#endif
