//
//  YogaView.swift
//  Yattee
//
//  Yattee Y: the 瑜伽 tab on Apple TV. The classes practised before come first,
//  the most repeated one under the focus, so starting it takes two presses.
//  Then classes by the same teachers and by new ones, all by length.
//

import Combine
import SwiftUI

/// How long a class to show. Kept from one visit to the next.
enum YogaLength: String, CaseIterable, Identifiable {
    case all, ten, twenty, thirty, long

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "全部"
        case .ten: "10 分钟"
        case .twenty: "20 分钟"
        case .thirty: "30 分钟"
        case .long: "45 分钟以上"
        }
    }

    func contains(_ duration: TimeInterval) -> Bool {
        let minutes = duration / 60
        return switch self {
        case .all: true
        case .ten: minutes < 15
        case .twenty: minutes >= 15 && minutes < 25
        case .thirty: minutes >= 25 && minutes < 38
        case .long: minutes >= 38
        }
    }

    /// The rows with only the classes of this length; rows left empty go away.
    func filter(_ rows: [RecommendationRow]) -> [RecommendationRow] {
        rows.compactMap { row in
            var row = row
            row.videos = row.videos.filter { contains($0.duration) }
            return row.videos.isEmpty ? nil : row
        }
    }
}

#if os(tvOS)
struct YogaView: View {
    @Environment(\.appEnvironment) private var appEnvironment
    @AppStorage("yogaLength") private var length: YogaLength = .all

    @State private var rows: [RecommendationRow] = []
    @State private var loadError: String?
    @State private var hasPlacedFocus = false
    @FocusState private var focused: String?

    private var server: Instance? { appEnvironment?.instancesManager.enabledYatteeServerInstances.first }

    var body: some View {
        let shown = length.filter(rows)
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                lengthButtons

                if rows.isEmpty {
                    placeholder
                } else if shown.isEmpty {
                    Text("这个时长还没有课，换一个试试。")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 300)
                } else {
                    ForEach(shown) { row in
                        rowView(row)
                    }
                }
            }
            .padding(.horizontal, 48)
            .padding(.vertical, 40)
        }
        .scrollClipDisabled()
        .task { await load() }
        // Back from a class: the count and the order may have changed.
        .onReceive(NotificationCenter.default.publisher(for: .watchHistoryDidChange).debounce(for: .seconds(5), scheduler: RunLoop.main)) { _ in
            Task { await load() }
        }
        .onAppear { UsageLog.shared.log("page_yoga") }
    }

    private var lengthButtons: some View {
        HStack(spacing: 28) {
            ForEach(YogaLength.allCases) { option in
                Button {
                    length = option
                } label: {
                    Label(option.label, systemImage: "checkmark")
                        .labelStyle(SelectedLabelStyle(selected: length == option))
                }
                .accessibilityAddTraits(length == option ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }

    private func rowView(_ row: RecommendationRow) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(row.name).font(.title3.bold())
            if !row.why.isEmpty {
                Text(row.why).font(.caption).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 48) {
                    ForEach(row.videos, id: \.id.videoID) { video in
                        card(video, focusID: row.id + video.id.videoID)
                            .containerRelativeFrame(.horizontal, count: 4, span: 1, spacing: 48)
                    }
                }
                .padding(.vertical, 24)
            }
            .scrollClipDisabled()
            .focusSection()
        }
    }

    /// Plays at once: no queue question, and after the class it stays quiet.
    private func card(_ video: Video, focusID: String) -> some View {
        Button {
            play(video)
        } label: {
            VideoCardView(video: video, customMetadata: video.description, reservesTitleSpace: true)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
        .focused($focused, equals: focusID)
        .videoContextMenu(video: video)
    }

    /// From the start, as a class is repeated; one stopped less than two hours ago goes on where it was.
    private func play(_ video: Video) {
        guard let appEnvironment else { return }
        var start: TimeInterval = 0
        if let entry = appEnvironment.dataManager.watchEntry(for: video.id.videoID),
           Date().timeIntervalSince(entry.updatedAt) < 2 * 3600 {
            start = entry.watchedSeconds
        }
        appEnvironment.queueManager.playAlone(video, startTime: start)
    }

    @ViewBuilder
    private var placeholder: some View {
        VStack(spacing: 24) {
            if server == nil {
                Text("需要先连上 Yattee Server")
            } else if let loadError {
                Text("瑜伽课没加载出来").font(.headline)
                Text(loadError).font(.caption).foregroundStyle(.secondary)
                Button("重试") { Task { await load() } }
            } else {
                ProgressView()
                Text("正在找瑜伽课…").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 400)
    }

    private func load() async {
        guard let server, let appEnvironment else { return }
        loadError = nil
        do {
            rows = try await appEnvironment.contentService.yogaRows(instance: server)
        } catch {
            if !Task.isCancelled, rows.isEmpty { loadError = error.localizedDescription }
            return
        }
        // Once: the class practised most, ready for a press.
        guard !hasPlacedFocus, let row = length.filter(rows).first, let video = row.videos.first else { return }
        hasPlacedFocus = true
        try? await Task.sleep(for: .milliseconds(100))
        focused = row.id + video.id.videoID
    }
}

/// The checkmark shows on the chosen length only.
private struct SelectedLabelStyle: LabelStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            if selected { configuration.icon }
            configuration.title
        }
    }
}
#endif
