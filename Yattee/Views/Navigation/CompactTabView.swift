//
//  CompactTabView.swift
//  Yattee
//
//  Custom tab bar for compact size class (iPhone, iPad Stage Manager small window).
//  Uses settings-based tab customization since Apple's TabViewCustomization only works in sidebar mode.
//

import SwiftUI

#if os(iOS)
struct CompactTabView: View {
    @Environment(\.appEnvironment) private var appEnvironment

    let router: NavigationRouter

    // Zoom transition namespace (local to this tab view)
    @Namespace private var zoomTransition

    private var settingsManager: SettingsManager? {
        appEnvironment?.settingsManager
    }

    /// Returns the visible custom tabs from settings
    private var visibleTabItems: [TabBarItem] {
        settingsManager?.visibleTabBarItems() ?? []
    }

    /// Whether to show the mini player accessory (iOS 26.1+)
    private var shouldShowAccessory: Bool {
        guard let state = appEnvironment?.playerService.state else { return false }
        return state.currentVideo != nil && !state.isClosingVideo
    }

    private var zoomTransitionsEnabled: Bool {
        appEnvironment?.settingsManager.zoomTransitionsEnabled ?? true
    }

    var body: some View {
        @Bindable var router = router

        // Yattee Y: the setter also runs when the current tab is tapped again; that
        // goes back to the tab's root page (and to the top).
        let tabSelection = Binding<SidebarItem>(
            get: { router.selection },
            set: { router.tap($0) }
        )

        TabView(selection: tabSelection) {
            // Fixed: Home (first)
            // Yattee Y: 推荐 / 订阅 / 我的 / 搜索 — fixed, the same on every device.
            Tab(value: SidebarItem.home) {
                NavigationStack(path: router.path(for: .home)) {
                    HomeView()
                        .withNavigationDestinations()
                }
            } label: {
                Label(SidebarItem.home.title, systemImage: SidebarItem.home.systemImage)
            }
            .accessibilityIdentifier("tab.home")

            Tab(value: SidebarItem.subscriptionsFeed) {
                NavigationStack(path: router.path(for: .subscriptionsFeed)) {
                    SubscriptionsView()
                        .withNavigationDestinations()
                }
            } label: {
                Label("订阅", systemImage: SidebarItem.subscriptionsFeed.systemImage)
            }

            Tab(value: SidebarItem.mine) {
                NavigationStack(path: router.path(for: .mine)) {
                    MineView()
                        .withNavigationDestinations()
                }
            } label: {
                Label(SidebarItem.mine.title, systemImage: SidebarItem.mine.systemImage)
            }

            Tab(value: SidebarItem.search, role: .search) {
                NavigationStack(path: router.path(for: .search)) {
                    SearchView(searchText: $router.searchText)
                        .withNavigationDestinations()
                }
            } label: {
                Label(String(localized: "tabs.search"), systemImage: "magnifyingglass")
            }
            .accessibilityIdentifier("tab.search")
        }
        .zoomTransitionNamespace(zoomTransition)
        .zoomTransitionsEnabled(zoomTransitionsEnabled)
        .iOS26TabFeatures(shouldShowAccessory: shouldShowAccessory, settingsManager: settingsManager)
        .onAppear {
            router.applyStartupTabIfNeeded(settingsManager?.effectiveStartupTabForTabBar() ?? .home)
            ensureSelectionIsAvailable()
        }
        .onChange(of: router.selection) { _, _ in
            ensureSelectionIsAvailable()
        }
    }

    // MARK: - Layout Mapping

    private static func sidebarItem(for item: TabBarItem) -> SidebarItem {
        SidebarMainItem(tabBarItem: item)?.sidebarItem ?? .home
    }

    /// Sidebar-only selections (channels, playlists, sources) and tabs hidden
    /// by customization are remapped onto a tab that can host them.
    private func ensureSelectionIsAvailable() {
        let available: Set<SidebarItem> = [.home, .subscriptionsFeed, .mine, .search]
        router.ensureSelectionIsAvailable(
            isAvailable: { available.contains($0) },
            instance: { id in appEnvironment?.instancesManager.enabledInstances.first { $0.id == id } }
        )
    }

    // MARK: - Tab Content

    @ViewBuilder
    private func tabContent(for item: TabBarItem) -> some View {
        switch item {
        case .subscriptions:
            SubscriptionsView()
        case .channels:
            ManageChannelsView()
        case .bookmarks:
            BookmarksListView()
        case .playlists:
            PlaylistsListView()
        case .history:
            HistoryListView()
        case .downloads:
            DownloadsView()
        case .sources:
            MediaSourcesView()
        case .settings:
            SettingsView(showCloseButton: false)
        case .continueWatching:
            ContinueWatchingView()
        }
    }
}

// MARK: - Preview

#Preview {
    CompactTabView(router: NavigationRouter())
        .appEnvironment(.preview)
}
#endif
