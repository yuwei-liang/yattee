//
//  StallCardView.swift
//  Yattee
//
//  Yattee Y: when the video stalls (waiting for data), a card in the middle of the
//  player says so: buffer %, then speed and seconds waited, then — after 20 s —
//  「换服务器」 and 「降到 720p」.
//

#if os(macOS) || os(iOS)
import SwiftUI

struct StallCardView: View {
    let playerState: PlayerState

    @Environment(\.appEnvironment) private var appEnvironment

    @State private var stallStart: Date?
    @State private var snapshot: MPVBackend.StallSnapshot?
    @State private var now = Date()
    @State private var acting = false

    private var waited: Int {
        guard let stallStart else { return 0 }
        return Int(now.timeIntervalSince(stallStart))
    }

    var body: some View {
        Group {
            if stallStart != nil, waited >= 2 {
                card
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: stallStart != nil && waited >= 2)
        .task { await watch() }
    }

    private var card: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(acting ? "正在切换…" : "正在缓冲…\(percentText)")
                    .font(.headline)
            }
            if waited >= 8 {
                Text("\(speedText) · 已等 \(waited) 秒")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if waited >= 20, !acting, hasOtherServer || lowerStream != nil {
                HStack(spacing: 10) {
                    if hasOtherServer {
                        Button("换服务器") { Task { await switchServer() } }
                    }
                    if let lower = lowerStream {
                        Button("降到 \(lower.resolution?.height ?? 0)p") { Task { await lowerQuality(lower) } }
                    }
                }
                .controlSize(.regular)
                .buttonStyle(.bordered)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .environment(\.colorScheme, .dark)
    }

    // MARK: - Text

    private var percentText: String {
        guard let percent = snapshot?.bufferPercent, percent > 0, percent < 100 else { return "" }
        return " \(percent)%"
    }

    private var speedText: String {
        guard let bytes = snapshot?.bytesPerSecond else { return "网速未知" }
        if bytes < 1 { return "没有收到数据" }
        let formatted = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .binary)
        return "网速 \(formatted)/s"
    }

    // MARK: - Watching

    private var isLocal: Bool {
        playerState.currentStream?.url.isFileURL == true
    }

    private func watch() async {
        while !Task.isCancelled {
            let backend = appEnvironment?.playerService.currentBackend as? MPVBackend
            let snap = await backend?.stallSnapshot()
            let state = playerState.playbackState
            let stalled = !isLocal && (snap?.isWaitingForData == true || state == .buffering)
            snapshot = snap
            now = Date()
            if stalled {
                if stallStart == nil { stallStart = now }
            } else {
                if let stallStart, now.timeIntervalSince(stallStart) >= 2 {
                    UsageLog.shared.log("stall", ["seconds": String(Int(now.timeIntervalSince(stallStart)))])
                }
                stallStart = nil
                acting = false
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    // MARK: - Actions

    private var hasOtherServer: Bool {
        (appEnvironment?.instancesManager.enabledYatteeServerInstances.count ?? 0) > 1
            && playerState.currentVideo.map { if case .global = $0.id.source { return true } else { return false } } == true
    }

    /// The best video stream below the current one, preferring 720p or lower.
    private var lowerStream: Stream? {
        guard let service = appEnvironment?.playerService,
              let currentHeight = playerState.currentStream?.resolution?.height else { return nil }
        let lower = service.availableStreams.filter {
            !$0.isAudioOnly && ($0.resolution?.height ?? 0) > 0 && ($0.resolution?.height ?? 0) < currentHeight
        }
        let preferred = lower.filter { ($0.resolution?.height ?? 0) <= 720 }
        let pool = preferred.isEmpty ? lower : preferred
        return pool.max { ($0.resolution?.height ?? 0) < ($1.resolution?.height ?? 0) }
    }

    private func switchServer() async {
        guard let appEnvironment, let video = playerState.currentVideo,
              await appEnvironment.instancesManager.switchAwayFromCurrentYatteeServer() else { return }
        acting = true
        UsageLog.shared.log("stall_action", ["action": "switch_server", "waited": String(waited)])
        LoggingService.shared.logPlayer("Stall card: switching server for \(video.id.videoID)")
        await appEnvironment.playerService.play(video: video, startTime: playerState.currentTime, forceStartTime: true)
    }

    private func lowerQuality(_ stream: Stream) async {
        guard let appEnvironment else { return }
        acting = true
        UsageLog.shared.log("stall_action", ["action": "lower_quality", "waited": String(waited)])
        LoggingService.shared.logPlayer("Stall card: lowering quality to \(stream.qualityLabel)")
        await appEnvironment.playerService.selectStreamManually(stream, audioStream: playerState.currentAudioStream)
    }
}
#endif
