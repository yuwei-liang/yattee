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
        List {
            Section("看过和存下的") {
                row(.continueWatching, "继续观看", "play.circle")
                row(.history, "历史", "clock")
                row(.bookmarks, "书签", "bookmark")
                row(.playlists, "播放列表", "list.bullet.rectangle")
                #if !os(tvOS)
                row(.downloads, "下载", "arrow.down.circle")
                #endif
                row(.manageChannels, "订阅的频道", "person.2")
            }

            #if !os(tvOS)
            if hasServer {
                Section("工具") {
                    actionRow("文字稿", "text.quote", badge: transcriptsActive) { showingTranscripts = true }
                    actionRow("unspin", "scope", badge: unspinActive) { showingUnspin = true }
                }
            }
            #endif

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
        #endif
        #if !os(tvOS)
        .navigationTitle("我的")
        .sheet(isPresented: $showingUnspin, onDismiss: { Task { await refreshCounts() } }) {
            UnspinReportsView()
        }
        .sheet(isPresented: $showingTranscripts, onDismiss: { Task { await refreshCounts() } }) {
            TranscriptJobsView()
        }
        .task { await refreshCounts() }
        #endif
        .onAppear { UsageLog.shared.log("page_mine") }
    }

    private func row(_ destination: NavigationDestination, _ title: String, _ icon: String) -> some View {
        NavigationLink(value: destination) {
            Label(title, systemImage: icon)
        }
    }

    private func actionRow(_ title: String, _ icon: String, badge: Int = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: icon)
                    .foregroundStyle(.primary)
                Spacer()
                if badge > 0 {
                    Text("\(badge) 进行中")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        #if !os(tvOS)
        .buttonStyle(.plain)
        #endif
    }

    #if !os(tvOS)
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
