//
//  SidebarRow.swift
//  nextpvr-apple-client
//
//  A row under a tab in the sidebar
//

import Foundation

struct SidebarRow: Identifiable, Hashable {
    let item: SidebarItem
    let label: String

    var id: SidebarItem { item }
}
