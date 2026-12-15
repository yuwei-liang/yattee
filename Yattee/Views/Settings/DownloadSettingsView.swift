//
//  DownloadSettingsView.swift
//  Yattee
//
//  Settings view for download configuration.
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

#if !os(tvOS)
struct DownloadSettingsView: View {
    @Environment(\.appEnvironment) private var appEnvironment

    var body: some View {
        SettingsFormContainer {
            if let downloadSettings = appEnvironment?.downloadSettings,
               let downloadManager = appEnvironment?.downloadManager {
                StorageSection(downloadManager: downloadManager)
                AutoCleanSection(downloadSettings: downloadSettings)
                #if os(macOS)
                DownloadLocationSection(downloadManager: downloadManager)
                #endif
                QualitySection(downloadSettings: downloadSettings)
                ConcurrencySection(downloadSettings: downloadSettings)
                #if os(iOS)
                CellularSection(
                    downloadSettings: downloadSettings,
                    downloadManager: downloadManager
                )
                #endif
            }
        }
        .navigationTitle(String(localized: "settings.downloads.title"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

// MARK: - Storage Section

private struct StorageSection: View {
    let downloadManager: DownloadManager

    private var storageUsed: Int64 {
        downloadManager.storageUsed
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    var body: some View {
        SettingsFormSection {
            #if os(iOS)
            NavigationLink {
                DownloadsStorageView()
            } label: {
                HStack {
                    Text(String(localized: "settings.downloads.usedStorage"))
                    Spacer()
                    Text(formatBytes(storageUsed))
                        .foregroundStyle(.secondary)
                }
            }
            #else
            SettingsNavigationRow(
                "settings.downloads.usedStorage",
                systemImage: "internaldrive",
                trailing: { Text(formatBytes(storageUsed)) }
            ) {
                DownloadsStorageView()
            }
            #endif
        }
    }
}

#if os(macOS)
// MARK: - Download Location (Yattee Y)

/// Where downloads live on the Mac: the app's own folder or one the viewer picks, such as a
/// folder on an external drive. Switching moves the files already downloaded.
private struct DownloadLocationSection: View {
    let downloadManager: DownloadManager

    @State private var customPath = DownloadManager.customDownloadsFolderPath
    @State private var isMoving = false
    @State private var message: String?

    var body: some View {
        SettingsFormSection {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Label("下载位置", systemImage: customPath == nil ? "internaldrive" : "externaldrive")
                    Spacer()
                    Text(customPath.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "Mac 内置（app 自己的文件夹）")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if customPath != nil,
                   UserDefaults.standard.data(forKey: DownloadManager.customFolderBookmarkKey) == nil {
                    Label("需要再点一次「选择文件夹…」，选同一个文件夹：之前存的位置没带上访问授权，app 重启后读不到里面的视频。",
                          systemImage: "lock.trianglebadge.exclamationmark")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                if customPath != nil, downloadManager.isCustomDownloadsFolderMissing {
                    Label("这个盘现在没插上：新下载先存到 Mac 内置，插上后会自动挪过去；盘上的视频这时看不了。",
                          systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                HStack(spacing: 10) {
                    Button("选择文件夹…", action: chooseFolder)
                    if customPath != nil {
                        Button("改回 Mac 内置") { Task { await move(to: nil) } }
                    }
                    if isMoving {
                        ProgressView().controlSize(.small)
                        Text("正在挪已下载的视频…").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .disabled(isMoving)
                if let message {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
                Text("换位置时，已经下好的视频会一起挪过去（在外置盘上可能要几分钟）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "存到这里"
        panel.message = "选一个文件夹放下载的视频，比如外置硬盘上的一个文件夹"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await move(to: url.path) }
    }

    private func move(to path: String?) async {
        isMoving = true
        message = nil
        defer { isMoving = false }
        do {
            let moved = try await downloadManager.changeDownloadsFolder(to: path)
            customPath = path
            message = moved > 0 ? "挪好了 \(moved) 个文件。" : "好了，之后的下载存在这里。"
        } catch {
            message = error.localizedDescription
        }
    }
}
#endif

// MARK: - Quality Section

private struct QualitySection: View {
    @Bindable var downloadSettings: DownloadSettings

    var body: some View {
        SettingsFormSection("settings.downloads.quality.header") {
            Picker(
                String(localized: "settings.downloads.preferredQuality"),
                selection: $downloadSettings.preferredDownloadQuality
            ) {
                ForEach(DownloadQuality.allCases, id: \.self) { quality in
                    Text(quality.displayName).tag(quality)
                }
            }

            if downloadSettings.preferredDownloadQuality != .ask {
                Toggle(
                    String(localized: "settings.downloads.includeSubtitles"),
                    isOn: $downloadSettings.includeSubtitlesInAutoDownload
                )
            }
        } footer: {
            if downloadSettings.preferredDownloadQuality == .ask {
                Text(String(localized: "settings.downloads.quality.ask.footer"))
            } else {
                Text(String(localized: "settings.downloads.quality.auto.footer"))
            }
        }
    }
}

// MARK: - Concurrency Section

// MARK: - Auto Clean Section

/// Yattee Y: delete downloads some time after they're watched.
private struct AutoCleanSection: View {
    @Bindable var downloadSettings: DownloadSettings

    var body: some View {
        SettingsFormSection(footer: "看到最后算看完。收藏过的视频不删；每次打开 App 时检查一次。") {
            Picker("看完后自动删除", selection: $downloadSettings.autoCleanDelay) {
                ForEach(DownloadAutoCleanDelay.allCases) { delay in
                    Text(delay.displayName).tag(delay)
                }
            }
        }
    }
}

private struct ConcurrencySection: View {
    @Bindable var downloadSettings: DownloadSettings

    var body: some View {
        SettingsFormSection {
            #if os(iOS)
            Stepper(value: $downloadSettings.maxConcurrentDownloads, in: 1...5) {
                HStack {
                    Text(String(localized: "settings.downloads.maxConcurrent"))
                    Spacer()
                    Text("\(downloadSettings.maxConcurrentDownloads)")
                        .foregroundStyle(.secondary)
                }
            }
            #else
            Stepper(
                "\(String(localized: "settings.downloads.maxConcurrent")): \(downloadSettings.maxConcurrentDownloads)",
                value: $downloadSettings.maxConcurrentDownloads,
                in: 1...5
            )
            #endif
        }
    }
}

// MARK: - Cellular Section

#if os(iOS)
private struct CellularSection: View {
    @Bindable var downloadSettings: DownloadSettings
    let downloadManager: DownloadManager?

    var body: some View {
        SettingsFormSection(footer: "settings.downloads.allowCellular.footer") {
            Toggle(
                String(localized: "settings.downloads.allowCellular"),
                isOn: $downloadSettings.allowCellularDownloads
            )
            .onChange(of: downloadSettings.allowCellularDownloads) {
                downloadManager?.refreshCellularAccessSetting()
            }
        }
    }
}
#endif

#Preview {
    NavigationStack {
        DownloadSettingsView()
    }
    .appEnvironment(.preview)
}
#endif
