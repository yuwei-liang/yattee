//
//  RecommendedFeedSection.swift
//  Yattee
//
//  Yattee Y: the home page's recommendation feed, YouTube style. Shows the
//  list Claude curates on our Yattee Server (`/api/v1/popular`), each with the
//  reason it was picked, and sends feedback (more / deeper / less / channel)
//  back so the next round learns from it.
//

import SwiftUI

struct RecommendedFeedSection: View {
    @Environment(\.appEnvironment) private var appEnvironment
    /// Bumped by the home page's pull-to-refresh; any change reloads the list (free: no Claude round).
    var refreshToken = 0
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    @State private var videos: [Video] = []
    /// The feed as the curator's rows (美国政治 / 故事 / … / 背景音乐).
    @State private var rows: [RecommendationRow] = []
    /// Rows the viewer opened with 「全部 ›」 (shown as a grid instead of a swipe row).
    @State private var expandedRows: Set<String> = []
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var isRebuilding = false
    /// What the last curated round changed because of the viewer's ratings and feedback.
    @State private var note = ""
    /// Videos the viewer dismissed, waiting out the undo window or showing reasons.
    @State private var dismissed: [String: DismissState] = [:]
    @State private var pendingSends: [String: Task<Void, Never>] = [:]
    /// 「跟推荐说一句」: what the viewer asked for, and the panel.
    @State private var wishStatus: FeedWishesStatus?
    @State private var showingWishSheet = false
    @State private var rebuildingForWish = false
    /// The ⋯ menu's 「已下载」 item asks before deleting.
    @State private var showingDeleteDownloadConfirmation = false
    @State private var downloadToDelete: Download?
    /// Which server + refresh the shown list came from, so switching sources reloads it.
    @State private var loadedKey: String?

    private enum DismissState { case undoable, thanked }

    private static let reasons = ["看过了", "对这个话题没兴趣", "太长", "标题党"]
    private static let undoWindow: Duration = .seconds(6)

    private var server: Instance? {
        appEnvironment?.instancesManager.enabledYatteeServerInstances.first
    }

    private var reloadKey: String {
        "\(server?.id.uuidString ?? "none")#\(refreshToken)"
    }

    private var visibleVideos: [Video] {
        videos.filter { dismissed[$0.id.videoID] == nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            if rows.isEmpty {
                placeholder
            } else {
                ForEach(rows) { row in
                    rowView(row)
                }
                footer
            }
        }
        #if os(tvOS)
        .padding(.horizontal, 48)
        .padding(.bottom, 60)
        #else
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
        #endif
        .task(id: reloadKey) {
            if videos.isEmpty || loadedKey != reloadKey { await load() }
        }
        .sheet(isPresented: $showingWishSheet) {
            FeedWishSheet(status: wishStatus, remove: removeWish, submit: submitWishes)
        }
        #if !os(tvOS)
        .alert(String(localized: "videoInfo.download.remove.title"), isPresented: $showingDeleteDownloadConfirmation) {
            Button(String(localized: "common.cancel"), role: .cancel) {}
            Button(String(localized: "videoInfo.download.remove.confirm"), role: .destructive) {
                if let download = downloadToDelete {
                    Task { await appEnvironment?.downloadManager.delete(download) }
                }
            }
        } message: {
            Text(String(localized: "videoInfo.download.remove.message"))
        }
        #endif
    }

    // MARK: - Pieces

    /// Mac and wide iPad show the feed as a YouTube-style grid; iPhone keeps one column.
    private var usesGrid: Bool {
        #if os(macOS) || os(tvOS)
        true
        #elseif os(iOS)
        horizontalSizeClass == .regular
        #else
        false
        #endif
    }

    /// Apple TV: four fixed columns read from the couch; elsewhere cards fill the width.
    private var gridColumns: [GridItem] {
        #if os(tvOS)
        Array(repeating: GridItem(.flexible(), spacing: 48, alignment: .top), count: 4)
        #else
        [GridItem(.adaptive(minimum: 280), spacing: 20, alignment: .top)]
        #endif
    }

    private var gridSpacing: CGFloat {
        #if os(tvOS)
        56
        #else
        28
        #endif
    }

    // MARK: - Rows

    /// iPhone sees a bit over two cards of a row; wider screens see four.
    private var cardsPerScreen: (count: Int, span: Int) {
        #if os(iOS)
        horizontalSizeClass == .regular ? (4, 1) : (9, 4)
        #else
        (4, 1)
        #endif
    }

    private var rowSpacing: CGFloat {
        #if os(tvOS)
        48
        #else
        14
        #endif
    }

    private func rowView(_ row: RecommendationRow) -> some View {
        let shown = row.videos
        let expanded = expandedRows.contains(row.id)
        return VStack(alignment: .leading, spacing: 10) {
            rowHeader(row, expanded: expanded)
            if expanded {
                LazyVGrid(columns: gridColumns, alignment: .leading, spacing: gridSpacing) {
                    ForEach(Array(shown.enumerated()), id: \.element.id.videoID) { index, video in
                        rowCard(video, in: row, index: index)
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: rowSpacing) {
                        ForEach(Array(shown.enumerated()), id: \.element.id.videoID) { index, video in
                            rowCard(video, in: row, index: index)
                                .containerRelativeFrame(.horizontal, count: cardsPerScreen.count, span: cardsPerScreen.span, spacing: rowSpacing)
                        }
                        #if os(tvOS)
                        if !row.music {
                            Menu {
                                rowMenu(row)
                            } label: {
                                Label("这个话题…", systemImage: "ellipsis.circle")
                            }
                            .padding(.top, 80)
                        }
                        #endif
                    }
                    .scrollTargetLayout()
                    #if os(tvOS)
                    .padding(.vertical, 24)
                    #endif
                }
                .scrollTargetBehavior(.viewAligned)
                #if os(tvOS)
                .scrollClipDisabled()
                .focusSection()
                #endif
            }
        }
        .padding(.top, 6)
    }

    @ViewBuilder
    private func rowCard(_ video: Video, in row: RecommendationRow, index: Int) -> some View {
        if let state = dismissed[video.id.videoID] {
            dismissedCard(video: video, state: state)
        } else {
            feedCard(video: video, list: row.videos.filter { dismissed[$0.id.videoID] == nil }, index: index)
        }
    }

    private func rowHeader(_ row: RecommendationRow, expanded: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(row.name)
                        .font(.title3.bold())
                    if row.wish {
                        Text("你说想看")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.purple.opacity(0.14), in: Capsule())
                    }
                }
                if !row.why.isEmpty {
                    Text(row.why)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            // Not on Apple TV: the row scrolls to its last video anyway, and a button at the
            // right end caught every press of Down and pulled the focus to that side.
            #if !os(tvOS)
            if row.videos.count > cardsPerScreen.count / cardsPerScreen.span {
                Button(expanded ? "收起" : "全部 \(row.videos.count) ›") {
                    withAnimation {
                        if expanded { expandedRows.remove(row.id) } else { expandedRows.insert(row.id) }
                    }
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
            }
            if !row.music {
                Menu {
                    rowMenu(row)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 26)
                        .contentShape(Rectangle())
                }
                .menuIndicator(.hidden)
                #if os(macOS)
                .menuStyle(.borderlessButton)
                .fixedSize()
                #endif
                .accessibilityLabel("「\(row.name)」这排的选项")
            }
            #endif
        }
    }

    /// The row's ⋯: each choice becomes a wish the curator reads at its next round.
    @ViewBuilder
    private func rowMenu(_ row: RecommendationRow) -> some View {
        Button { addRowWish("多推一点「\(row.name)」", until: nil, toast: "好的，多推「\(row.name)」") } label: {
            Label("这个话题多一点", systemImage: "plus.circle")
        }
        Button { addRowWish("少推一点「\(row.name)」", until: nil, toast: "好的，少推「\(row.name)」") } label: {
            Label("这个话题少一点", systemImage: "minus.circle")
        }
        Button(role: .destructive) {
            addRowWish("这周别推「\(row.name)」", until: Date().addingTimeInterval(7 * 86400), toast: "这周不推「\(row.name)」")
        } label: {
            Label("这周别再推这个话题", systemImage: "hand.raised")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("推荐")
                    .font(.title2.bold())
                Spacer()
                if !videos.isEmpty {
                    Text("Claude 挑了 \(visibleVideos.count) 条，分 \(rows.filter { !$0.music }.count) 排")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button {
                    Task { await load() }
                } label: {
                    if isLoading {
                        ProgressView()
                            #if !os(tvOS)
                            .controlSize(.small)
                            #endif
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline)
                    }
                }
                #if !os(tvOS)
                .buttonStyle(.borderless)
                #endif
                .disabled(server == nil || isLoading)
                .accessibilityLabel("刷新推荐列表")
                .help("重新取一次推荐列表（不会让 Claude 重挑）")
            }
            wishBar
            if rebuildingForWish {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("正在按你说的重挑，大约一分钟…")
                        .font(.subheadline)
                        .foregroundStyle(.purple)
                }
                .padding(.vertical, 4)
            }
            if let wishes = wishStatus?.wishes, !wishes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(wishes.prefix(3)) { wish in
                        FeedWishRow(wish: wish) { removeWish(wish) }
                    }
                    if wishes.count > 3 {
                        Button("还有 \(wishes.count - 3) 句") { showingWishSheet = true }
                            .font(.caption)
                    }
                }
                #if !os(tvOS)
                .frame(maxWidth: usesGrid ? 560 : .infinity, alignment: .leading)
                #endif
            }
            if !note.isEmpty {
                Label(note, systemImage: "checkmark.bubble")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// 「跟推荐说一句」 as a field-like bar at the top, so it is the first thing to reach for.
    private var wishBar: some View {
        Button {
            showingWishSheet = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "bubble.left.and.text.bubble.right")
                Text("想看点什么？跟 Claude 说一句…")
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .foregroundStyle(.primary.opacity(0.75))
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            #if os(tvOS)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            #endif
            .background(Color.yellow.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.yellow.opacity(0.55)))
            .contentShape(Rectangle())
        }
        #if os(tvOS)
        // The default style drew its own pill around the yellow bar.
        .buttonStyle(.card)
        #else
        .buttonStyle(.plain)
        .frame(maxWidth: usesGrid ? 560 : .infinity, alignment: .leading)
        #endif
        .disabled(server == nil)
        .accessibilityLabel("跟推荐说一句")
    }

    @ViewBuilder
    private var placeholder: some View {
        if isLoading {
            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
        } else if let loadError {
            VStack(spacing: 10) {
                Text("推荐没加载出来").font(.headline)
                Text(loadError).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("重试") { Task { await load() } }
            }
            .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            Text("服务器还没有推荐。看几个视频后会自动生成。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 80)
        }
    }

    #if os(tvOS)
    /// Clear of the focused card, which grows over what is right below it.
    private static let reasonSpacing: CGFloat = 30
    #else
    private static let reasonSpacing: CGFloat = 6
    #endif

    private func feedCard(video: Video, list: [Video], index: Int) -> some View {
        VStack(alignment: .leading, spacing: Self.reasonSpacing) {
            VideoCardView(video: video, reservesTitleSpace: true)
                .tappableVideo(
                    video,
                    customActions: cardMenuActions(for: video),
                    sourceLabel: UpNext.feedLabel,
                    videoList: list,
                    videoIndex: list.firstIndex(where: { $0.id == video.id }) ?? index
                )
                #if os(tvOS)
                // The row takes its height from the first card; a longer title shrank the picture.
                .fixedSize(horizontal: false, vertical: true)
                #endif

            // The reason has the card's full width to itself: next to the buttons, a half-screen
            // card left it room for a single character.
            if let why = video.description?.trimmingCharacters(in: .whitespacesAndNewlines), !why.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Image(systemName: "sparkles")
                    Text(why)
                        .lineLimit(2...3)   // two lines kept even when short, so the buttons line up
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.tint)
                #if !os(tvOS)
                .help(why)
                #endif
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityElement(children: .combine)
            }

            #if !os(tvOS)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                // One tap fills the download queue (long-press: sound only), for the road.
                QuickDownloadButton(video: video)
                // Same items as the long-press menu: feedback first, then the app's usual video actions.
                Menu {
                    VideoContextMenuContent(
                        video: video,
                        customActions: feedbackActions(for: video),
                        showingDeleteDownloadConfirmation: $showingDeleteDownloadConfirmation,
                        downloadToDelete: $downloadToDelete,
                        appEnvironment: appEnvironment
                    )
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 28)
                        .contentShape(Rectangle())
                }
                .menuIndicator(.hidden)
                #if os(macOS)
                .menuStyle(.borderlessButton)
                .fixedSize()
                #endif
                .accessibilityLabel("推荐选项")
            }
            #endif
        }
    }

    private func dismissedCard(video: Video, state: DismissState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(state == .thanked ? "收到，以后少推这类" : "已从推荐里拿掉")
                    .font(.subheadline.weight(.medium))
                Spacer()
                if state == .undoable {
                    Button("撤销") { undoDismiss(video) }
                        .font(.subheadline.weight(.semibold))
                }
            }
            if state == .undoable {
                Text("顺便说一下原因（可以不选）：")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                FlowChips(items: Self.reasons) { reason in
                    sendDismiss(video, reason: reason)
                }
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 8) {
            if isRebuilding {
                ProgressView()
                Text("Claude 正在重新挑，大约一分钟…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button {
                    Task { await rebuild() }
                } label: {
                    Label("换一批", systemImage: "arrow.clockwise")
                        .frame(maxWidth: usesGrid ? 320 : .infinity)
                }
                .buttonStyle(.bordered)
                Text("让 Claude 马上重新挑一批")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    // MARK: - Actions

    private func feedbackActions(for video: Video) -> [VideoContextAction] {
        [
            VideoContextAction("多来点这种", systemImage: "plus.circle") { send(.more, for: video, toast: "好的，多推这种") },
            VideoContextAction("顺着这个深挖", systemImage: "arrow.down.forward.circle") { send(.deeper, for: video, toast: "好的，下一轮帮你深挖") },
            VideoContextAction("不感兴趣", systemImage: "hand.thumbsdown") { beginDismiss(video) },
            VideoContextAction("别再推这个频道", systemImage: "person.crop.circle.badge.xmark", role: .destructive) { blockChannel(of: video) },
        ]
    }

    /// The card's long-press menu. On Apple TV it also carries unspin, since there is no ⋯ button.
    private func cardMenuActions(for video: Video) -> [VideoContextAction] {
        #if os(tvOS)
        menuActions(for: video)
        #else
        feedbackActions(for: video)
        #endif
    }

    /// The card's ⋯ menu: unspin first (as in the design), then the feedback actions.
    private func menuActions(for video: Video) -> [VideoContextAction] {
        [VideoContextAction("用 unspin 分析", systemImage: "scope") { UnspinSubmitter.submit(video, in: appEnvironment) }]
            + feedbackActions(for: video)
    }

    private func load() async {
        guard let server, let appEnvironment else {
            loadError = "没有启用的 Yattee Server 源。"
            return
        }
        let key = reloadKey
        isLoading = true
        defer { isLoading = false }
        do {
            if let feed = try? await appEnvironment.contentService.recommendationRows(instance: server) {
                rows = feed.rows.filter { !$0.videos.isEmpty }
                note = feed.note
            } else {
                // An older server without rows: one row of the curated list.
                let list = try await appEnvironment.contentService.popular(for: server)
                rows = [RecommendationRow(name: "推荐", why: "", wish: false, music: false, videos: list)]
                note = (try? await appEnvironment.contentService.recommendationNote(instance: server)) ?? ""
            }
            videos = rows.filter { !$0.music }.flatMap(\.videos)
            loadedKey = key
            wishStatus = try? await appEnvironment.contentService.feedWishes(instance: server)
            dismissed = [:]
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func rebuild() async {
        guard let server, let appEnvironment else { return }
        isRebuilding = true
        defer { isRebuilding = false }
        do {
            try await runRebuild(on: server, appEnvironment: appEnvironment)
        } catch {
            _ = appEnvironment.toastManager.showError("换一批失败", subtitle: error.localizedDescription)
        }
    }

    /// Starts a rebuild on the server, waits for it by polling (up to five minutes), then reloads the feed.
    private func runRebuild(on server: Instance, appEnvironment: AppEnvironment) async throws {
        try await appEnvironment.contentService.startRecommendationRebuild(instance: server)
        let deadline = Date().addingTimeInterval(300)
        while Date() < deadline {
            try? await Task.sleep(for: .seconds(4))
            // A failed poll (flaky network) just means "ask again".
            if let status = try? await appEnvironment.contentService.feedWishes(instance: server), !status.rebuilding {
                break
            }
        }
        await load()
    }

    // MARK: - Wishes

    private func removeWish(_ wish: FeedWish) {
        guard let server, let appEnvironment else { return }
        Task {
            do {
                let status = try await appEnvironment.contentService.removeFeedWish(id: wish.id, instance: server)
                withAnimation { wishStatus = status }
            } catch {
                _ = appEnvironment.toastManager.showError("没撤回成功", subtitle: error.localizedDescription)
            }
        }
    }

    private func submitWishes(_ texts: [String], until: Date?, now: Bool) {
        guard let server, let appEnvironment else { return }
        Task {
            do {
                let status = try await appEnvironment.contentService.addFeedWishes(texts, until: until, instance: server)
                withAnimation { wishStatus = status }
                guard now else {
                    _ = appEnvironment.toastManager.showSuccess("记下了", subtitle: "下次更新时用：\(status.nextUpdateLabel)\(status.sooner)")
                    return
                }
                let newIDs = Set(status.wishes.filter { $0.used == nil }.map(\.id))
                rebuildingForWish = true
                defer { rebuildingForWish = false }
                try await runRebuild(on: server, appEnvironment: appEnvironment)
                let unused = wishStatus?.wishes.contains { newIDs.contains($0.id) && $0.used == nil } ?? false
                if unused {
                    _ = appEnvironment.toastManager.showError("这次没用上", subtitle: "可能今天的重挑次数用完了，会在下次更新时用")
                }
            } catch {
                rebuildingForWish = false
                _ = appEnvironment.toastManager.showError("没发出去", subtitle: error.localizedDescription)
            }
        }
    }

    private func send(_ action: RecommendationFeedback, for video: Video, reason: String? = nil, toast: String? = nil) {
        guard let server, let appEnvironment else { return }
        let videoID = video.id.videoID
        Task {
            do {
                _ = try await appEnvironment.contentService.sendRecommendationFeedback(
                    videoID: videoID, action: action, reason: reason, instance: server)
                if let toast { _ = appEnvironment.toastManager.showSuccess(toast) }
            } catch {
                _ = appEnvironment.toastManager.showError("反馈没发出去", subtitle: error.localizedDescription)
            }
        }
    }

    /// "不感兴趣": hide now, send after the undo window unless a reason is picked first.
    private func beginDismiss(_ video: Video) {
        let videoID = video.id.videoID
        withAnimation { dismissed[videoID] = .undoable }
        pendingSends[videoID]?.cancel()
        pendingSends[videoID] = Task {
            try? await Task.sleep(for: Self.undoWindow)
            guard !Task.isCancelled else { return }
            await MainActor.run { sendDismiss(video, reason: nil) }
        }
    }

    private func sendDismiss(_ video: Video, reason: String?) {
        let videoID = video.id.videoID
        pendingSends[videoID]?.cancel()
        pendingSends[videoID] = nil
        send(.less, for: video, reason: reason)
        withAnimation { dismissed[videoID] = .thanked }
        Task {
            try? await Task.sleep(for: .seconds(2))
            await MainActor.run { withAnimation { removeVideos { $0.id.videoID == videoID } } }
        }
    }

    private func undoDismiss(_ video: Video) {
        let videoID = video.id.videoID
        pendingSends[videoID]?.cancel()
        pendingSends[videoID] = nil
        withAnimation { dismissed[videoID] = nil }
    }

    private func blockChannel(of video: Video) {
        let author = video.author.name
        send(.channel, for: video, toast: "以后不推「\(author)」")
        withAnimation { removeVideos { $0.author.name == author } }
    }

    private func removeVideos(where match: (Video) -> Bool) {
        videos.removeAll(where: match)
        rows = rows.compactMap { row in
            var row = row
            row.videos.removeAll(where: match)
            return row.videos.isEmpty ? nil : row
        }
    }

    private func addRowWish(_ text: String, until: Date?, toast: String) {
        guard let server, let appEnvironment else { return }
        Task {
            do {
                let status = try await appEnvironment.contentService.addFeedWishes([text], until: until, instance: server)
                withAnimation { wishStatus = status }
                _ = appEnvironment.toastManager.showSuccess(toast, subtitle: "下次更新时用：\(status.nextUpdateLabel)")
            } catch {
                _ = appEnvironment.toastManager.showError("没发出去", subtitle: error.localizedDescription)
            }
        }
    }
}

/// Small wrapping row of tappable chips.
private struct FlowChips: View {
    let items: [String]
    let onTap: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items, id: \.self) { item in
                    Button(item) { onTap(item) }
                        .font(.caption)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                }
            }
        }
    }
}
