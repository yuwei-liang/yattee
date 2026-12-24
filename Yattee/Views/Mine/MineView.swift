//
//  MineView.swift
//  Yattee
//
//  Yattee Y: the 我的 tab. Everything that is "mine" rather than a feed —
//  what I watched and saved, downloads, the server's tools, settings — in one
//  list, so the tab bar is just 推荐 / 订阅 / 我的 / 搜索 on every device.
//

import SwiftUI

struct MineView: View {
    @Environment(\.appEnvironment) private var appEnvironment

    #if !os(tvOS)
    @State private var showingUnspin = false
    @State private var showingTranscripts = false
    @State private var unspinActive = 0
    @State private var transcriptsActive = 0
    #endif

    private var hasServer: Bool {
        appEnvironment?.instancesManager.enabledYatteeServerInstances.isEmpty == false
    }

    var body: some View {
        content
        .onAppear {
            reloadLocal()
            UsageLog.shared.log("page_mine")
        }
        .onReceive(NotificationCenter.default.publisher(for: .watchHistoryDidChange)) { _ in reloadLocal() }
        .onReceive(NotificationCenter.default.publisher(for: .bookmarksDidChange)) { _ in reloadLocal() }
    }

    #if os(tvOS)
    /// Not a List: tvOS focuses a List row as a whole, so a grid of buttons in one
    /// row became a single button, and one press opened every page in it.
    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 50) {
                if !recent.isEmpty {
                    tvSection("最近看过") { recentStrip }
                }
                tvSection("看过和存下的") { tileGrid }
                tvSection("更多") {
                    LazyVGrid(columns: Self.gridColumns, spacing: Self.tileSpacing) {
                        if let appEnvironment, hasServer {
                            tile("发日志给 Claude", "ladybug", count: nil) { DiagnosticsSender.ask(appEnvironment) }
                        }
                        tile(.settings, "设置", "gear", count: nil)
                        tile(.mediaSources, "视频源", "server.rack", count: nil)
                    }
                }
            }
            .padding(.vertical, 40)
        }
        .scrollClipDisabled()
    }

    private func tvSection(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }
    #else
    private var content: some View {
        List {
            // Yattee Y: the last things watched, one tap from the tab.
            if !recent.isEmpty {
                Section {
                    recentStrip
                        .buttonStyle(.borderless)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                } header: {
                    HStack {
                        Text("最近看过")
                        Spacer()
                        Button("全部历史 ›") {
                            appEnvironment?.navigationCoordinator.navigate(to: .history)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.tint)
                    }
                }
            }

            Section("看过和存下的") {
                tileGrid
                    .buttonStyle(.borderless)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
            }

            if hasServer {
                Section("工具") {
                    actionRow("文字稿", "text.quote", badge: transcriptsActive) { showingTranscripts = true }
                    actionRow("unspin", "scope", badge: unspinActive) { showingUnspin = true }
                }
            }

            Section {
                if let appEnvironment, hasServer {
                    actionRow("发日志给 Claude", "ladybug") { DiagnosticsSender.ask(appEnvironment) }
                }
                row(.settings, "设置", "gear")
                row(.mediaSources, "视频源", "server.rack")
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .environment(\.defaultMinListRowHeight, 56)
        #endif
        .navigationTitle("我的")
        .sheet(isPresented: $showingUnspin, onDismiss: { Task { await refreshCounts() } }) {
            UnspinReportsView()
        }
        .sheet(isPresented: $showingTranscripts, onDismiss: { Task { await refreshCounts() } }) {
            TranscriptJobsView()
        }
        .task { await refreshCounts() }
    }
    #endif

    // MARK: - Recent strip

    private var recentStrip: some View {
        let videos = recent.map { $0.toVideo() }
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: Self.cardSpacing) {
                ForEach(Array(recent.enumerated()), id: \.element.videoID) { index, entry in
                    VideoCardView(
                        video: videos[index],
                        watchProgress: entry.isFinished ? nil : entry.progress,
                        isCompact: true,
                        customMetadata: [entry.lastDevice, Self.timeText(entry.updatedAt)]
                            .compactMap { $0 }.joined(separator: " · ")
                    )
                    .frame(width: Self.cardWidth)
                    .tappableVideo(
                        videos[index],
                        startTime: entry.isFinished ? nil : entry.watchedSeconds,
                        context: .history,
                        sourceLabel: String(localized: "queue.source.history"),
                        videoList: videos,
                        videoIndex: index
                    )
                }
            }
            .padding(.horizontal, Self.stripPadding)
            .padding(.vertical, 4)
        }
        #if os(tvOS)
        .scrollClipDisabled()
        #endif
    }

    /// 14:32 today, 昨天 14:32, 12月9日 otherwise.
    private static func timeText(_ date: Date) -> String {
        let calendar = Calendar.current
        let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        if calendar.isDateInToday(date) { return time }
        if calendar.isDateInYesterday(date) { return "昨天 \(time)" }
        return date.formatted(.dateTime.locale(Locale(identifier: "zh_CN")).month().day())
    }

    // MARK: - Tiles

    private var tileGrid: some View {
        LazyVGrid(columns: Self.gridColumns, spacing: Self.tileSpacing) {
            tile(.continueWatching, "继续观看", "play.circle.fill", count: continueCount)
            tile(.history, "历史", "clock.fill", count: historyCount)
            tile(.bookmarks, "书签", "bookmark.fill", count: bookmarkCount)
            tile(.playlists, "播放列表", "list.bullet.rectangle.fill", count: playlistCount)
            #if !os(tvOS)
            tile(.downloads, "下载", "arrow.down.circle.fill", count: downloadCount)
            #endif
            tile(.manageChannels, "订阅的频道", "person.2.fill", count: channelCount)
        }
    }

    /// A button, not a NavigationLink: several links in one List row all fire
    /// on a single tap (history opened channels, then downloads behind it).
    private func tile(_ destination: NavigationDestination, _ title: String, _ icon: String, count: Int?) -> some View {
        tile(title, icon, count: count) { appEnvironment?.navigationCoordinator.navigate(to: destination) }
    }

    private func tile(_ title: String, _ icon: String, count: Int?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    #if os(tvOS)
                    .frame(height: 56)  // symbols differ in height; keep the tiles equal
                    #endif
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        #if os(tvOS)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        #endif
                    Spacer(minLength: 4)
                    if let count, count > 0 {
                        Text("\(count)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(Self.tilePadding)
            .frame(maxWidth: .infinity, minHeight: Self.tileHeight, alignment: .topLeading)
            #if !os(tvOS)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(RoundedRectangle(cornerRadius: 14))
            #endif
        }
        #if os(tvOS)
        .buttonStyle(.card)
        #else
        .buttonStyle(.plain)
        #endif
    }

    // MARK: - Local data

    @State private var recent: [WatchEntry] = []
    @State private var continueCount: Int?
    @State private var historyCount: Int?
    @State private var bookmarkCount: Int?
    @State private var playlistCount: Int?
    @State private var channelCount: Int?

    #if !os(tvOS)
    private var downloadCount: Int? { appEnvironment?.downloadManager.completedDownloads.count }
    #endif

    private func reloadLocal() {
        guard let dataManager = appEnvironment?.dataManager else { return }
        let history = dataManager.watchHistory(limit: 100)
        recent = Array(history.prefix(10))
        continueCount = history.filter { !$0.isCompleted && !$0.isLive && $0.watchedSeconds > 10 }.count
        historyCount = dataManager.watchHistoryCount()
        bookmarkCount = dataManager.bookmarksCount()
        playlistCount = dataManager.playlists().count
        channelCount = dataManager.subscriptions().count
    }

    // MARK: - Sizes

    private static var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: tileSpacing), count: tileColumns)
    }

    #if os(tvOS)
    private static let tileSpacing: CGFloat = 40
    private static let tilePadding: CGFloat = 28
    #else
    private static let tileSpacing: CGFloat = 12
    private static let tilePadding: CGFloat = 14
    #endif

    #if os(tvOS)
    private static let cardWidth: CGFloat = 360
    private static let cardSpacing: CGFloat = 40
    private static let stripPadding: CGFloat = 0
    /// One row: with an empty cell in a second row, Down had nowhere to go from the tile above it.
    private static let tileColumns = 5
    private static let tileHeight: CGFloat = 120
    #elseif os(macOS)
    private static let cardWidth: CGFloat = 220
    private static let cardSpacing: CGFloat = 14
    private static let stripPadding: CGFloat = 0
    private static let tileColumns = 3
    private static let tileHeight: CGFloat = 88
    #else
    private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private static var cardWidth: CGFloat { isPad ? 220 : 170 }
    private static let cardSpacing: CGFloat = 12
    private static let stripPadding: CGFloat = 20
    private static var tileColumns: Int { isPad ? 3 : 2 }
    private static let tileHeight: CGFloat = 88
    #endif

    #if !os(tvOS)
    private func row(_ destination: NavigationDestination, _ title: String, _ icon: String) -> some View {
        NavigationLink(value: destination) {
            Label(title, systemImage: icon)
                .font(.body)
                .padding(.vertical, 6)
        }
    }

    private func actionRow(_ title: String, _ icon: String, badge: Int = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: icon)
                    .foregroundStyle(.primary)
                    .padding(.vertical, 6)
                Spacer()
                if badge > 0 {
                    Text("\(badge) 进行中")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func refreshCounts() async {
        guard let appEnvironment, let server = appEnvironment.instancesManager.enabledYatteeServerInstances.first else { return }
        if let jobs = try? await appEnvironment.contentService.transcriptJobs(instance: server) {
            transcriptsActive = jobs.filter(\.isActive).count
        }
        if let jobs = try? await appEnvironment.contentService.unspinJobs(instance: server) {
            unspinActive = jobs.filter(\.isActive).count
        }
    }
    #endif
}
