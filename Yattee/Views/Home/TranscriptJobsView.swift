//
//  TranscriptJobsView.swift
//  Yattee
//
//  Yattee Y: the 文字稿 list on Home — every speech-to-text job on the Yattee Server:
//  being transcribed, queued, done (tap to read) and failed (retry).
//

#if !os(tvOS)
import SwiftUI

struct TranscriptJobsView: View {
    @Environment(\.appEnvironment) private var appEnvironment
    @Environment(\.dismiss) private var dismiss

    @State private var jobs: [TranscriptJob] = []
    @State private var loaded = false
    @State private var errorText: String?
    @State private var reading: Video?

    private var server: Instance? {
        appEnvironment?.instancesManager.enabledYatteeServerInstances.first
    }

    var body: some View {
        NavigationStack {
            Group {
                if !loaded {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorText {
                    ContentUnavailableView("取不到文字稿列表", systemImage: "exclamationmark.triangle", description: Text(errorText))
                } else if jobs.isEmpty {
                    ContentUnavailableView("还没有文字稿", systemImage: "text.quote",
                                           description: Text("没有字幕的视频，在「文字稿」里点「用语音识别生成」，或下载完会自动生成。"))
                } else {
                    List {
                        section("正在听写", jobs.filter { $0.state == "working" })
                        section("排队", jobs.filter { $0.state == "queued" })
                        section("失败", jobs.filter { $0.state == "failed" })
                        section("已完成", jobs.filter { $0.state == "done" })
                    }
                }
            }
            .navigationTitle("文字稿")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 520)
        #endif
        .task {
            // Refresh while open so running jobs move along.
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(8))
            }
        }
        .sheet(item: $reading) { video in
            TranscriptSheet(video: video)
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [TranscriptJob]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { job in
                    row(job)
                }
            }
        }
    }

    private func row(_ job: TranscriptJob) -> some View {
        HStack(alignment: .top, spacing: 10) {
            icon(job)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(job.title.isEmpty ? job.id : job.title)
                    .lineLimit(2)
                Text(detail(job))
                    .font(.caption)
                    .foregroundStyle(job.state == "failed" ? .orange : .secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            if job.state == "failed" {
                Button("重试") { Task { await retry(job) } }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            } else if job.state == "done" {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if job.state == "done" { reading = video(for: job) }
        }
    }

    @ViewBuilder
    private func icon(_ job: TranscriptJob) -> some View {
        switch job.state {
        case "working":
            ProgressView().controlSize(.small)
        case "queued":
            Image(systemName: "\(min(max(job.position ?? 0, 1), 50)).circle").foregroundStyle(.secondary)
        case "failed":
            Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
        default:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        }
    }

    private func detail(_ job: TranscriptJob) -> String {
        switch job.state {
        case "working":
            let minutes = job.startedAt.map { Int((Date().timeIntervalSince1970 - $0) / 60) } ?? 0
            return "\(job.worker?.isEmpty == false ? job.worker! : "听写中") · 已 \(minutes) 分钟"
        case "queued":
            return "第 \(job.position ?? 0) 个"
        case "failed":
            return job.error?.isEmpty == false ? job.error! : "失败了"
        default:
            let when = Date(timeIntervalSince1970: job.updatedAt).formatted(date: .abbreviated, time: .shortened)
            return "\(job.chars ?? 0) 字 · \(when)"
        }
    }

    private func video(for job: TranscriptJob) -> Video {
        Video(
            id: VideoID(source: .global(provider: ContentSource.youtubeProvider), videoID: job.id),
            title: job.title.isEmpty ? job.id : job.title, description: nil,
            author: Author(id: "", name: ""), duration: 0, publishedAt: nil, publishedText: nil,
            viewCount: nil, likeCount: nil, thumbnails: [], isLive: false, isUpcoming: false,
            scheduledStartTime: nil
        )
    }

    private func load() async {
        guard let appEnvironment, let server else {
            errorText = "没有可用的 Yattee 服务器。"
            loaded = true
            return
        }
        do {
            jobs = try await appEnvironment.contentService.transcriptJobs(instance: server)
            errorText = nil
        } catch {
            if jobs.isEmpty { errorText = error.localizedDescription }
        }
        loaded = true
    }

    private func retry(_ job: TranscriptJob) async {
        guard let appEnvironment, let server else { return }
        _ = try? await appEnvironment.contentService.requestTranscript(videoID: job.id, title: job.title, instance: server)
        await load()
    }
}
#endif
