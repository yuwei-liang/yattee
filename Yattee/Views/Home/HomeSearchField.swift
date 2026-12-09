//
//  HomeSearchField.swift
//  Yattee
//
//  Yattee Y: a full-width search field at the top of Home on the Mac, so search is
//  the first thing on the page instead of a small field in the toolbar corner.
//  Return runs the search on the Search page.
//

#if os(macOS)
import SwiftUI

struct HomeSearchField: View {
    @Environment(\.appEnvironment) private var appEnvironment
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(.secondary)
            TextField("搜视频、频道、播放列表…", text: $text)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($focused)
                .onSubmit(submit)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Text("⌘F")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(focused ? Color.accentColor : .clear, lineWidth: 2)
        )
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }

    private func submit() {
        guard let router = appEnvironment?.navigationCoordinator.router else { return }
        UsageLog.shared.log("home_search_submit")
        router.runSearch(text)
        text = ""
    }
}
#endif
