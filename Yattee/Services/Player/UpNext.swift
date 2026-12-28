//
//  UpNext.swift
//  Yattee
//
//  Yattee Y: what plays when the queue runs out. When a video starts, the server
//  is asked for two lists: one for someone watching, one for someone only
//  listening (driving, phone locked). The first of each is prepared right away,
//  and the choice is made when the video ends. Videos the viewer queued always
//  come first; a queue made by tapping a home recommendation puts the ones that
//  need the picture behind while listening.
//

import Foundation
import Observation

@MainActor
@Observable
final class UpNext {
    struct Candidate: Sendable {
        var video: Video
        var stream: Stream?
        var audioStream: Stream?
    }

    /// `sourceLabel` of queues made by tapping a home recommendation.
    static let feedLabel = "推荐"

    /// The video the lists were fetched for; nil when the server had no answer.
    fileprivate(set) var videoID: String?
    fileprivate(set) var watch: [Candidate] = []
    fileprivate(set) var listen: [Candidate] = []
    fileprivate(set) var listenIDs: Set<String> = []

    /// Videos queued by tapping a home recommendation rather than one by one.
    var feedIDs: Set<String> = []
    /// The queue entry put there by us, not by the viewer.
    fileprivate(set) var queueItemID: QueuedVideo.ID?

    /// A video that nothing follows by itself: a yoga class ends in quiet.
    fileprivate(set) var aloneID: String?

    fileprivate var requestedID: String?
    fileprivate var recent: [String] = []
    fileprivate var task: Task<Void, Never>?

    /// Someone who isn't looking at the screen. Picture in picture means they are.
    nonisolated static func isListening(driving: Bool, audioOnly: Bool, carPlay: Bool, background: Bool, pip: Bool) -> Bool {
        !pip && (driving || audioOnly || carPlay || background)
    }

    /// Which queue entry to play while listening: the first one the viewer chose or that works
    /// by sound alone. Nil when every entry is a home recommendation that needs the picture.
    nonisolated static func listenIndex(queue: [String], feedIDs: Set<String>, listenIDs: Set<String>) -> Int? {
        guard !listenIDs.isEmpty else { return queue.isEmpty ? nil : 0 }
        return queue.firstIndex { !feedIDs.contains($0) || listenIDs.contains($0) }
    }

    fileprivate func store(_ lists: UpNextLists, for id: String) {
        videoID = id
        watch = lists.watch.map { Candidate(video: $0) }
        listen = lists.listen.map { Candidate(video: $0) }
        listenIDs = lists.listenIDs
    }

    fileprivate func reset() {
        videoID = nil
        watch = []
        listen = []
    }

    fileprivate func take(listening: Bool) -> Candidate? {
        guard let pick = (listening ? listen : watch).first else { return nil }
        let id = pick.video.id
        watch.removeAll { $0.video.id == id }
        listen.removeAll { $0.video.id == id }
        recent = (recent + [id.videoID]).suffix(30)
        return pick
    }

    fileprivate func prepared(_ id: VideoID, stream: Stream?, audioStream: Stream?, video: Video) {
        let ready = Candidate(video: video, stream: stream, audioStream: audioStream)
        if let i = watch.firstIndex(where: { $0.video.id == id }) { watch[i] = ready }
        if let i = listen.firstIndex(where: { $0.video.id == id }) { listen[i] = ready }
    }
}

extension QueueManager {
    /// Whether the viewer queued something (our own suggestion doesn't count).
    var hasViewerQueue: Bool {
        playerState?.queue.contains { $0.id != upNext.queueItemID } ?? false
    }

    func playsAlone(_ video: Video?) -> Bool {
        video != nil && video?.id.videoID == upNext.aloneID
    }

    /// Plays a video right away, and nothing by itself afterwards.
    func playAlone(_ video: Video, startTime: TimeInterval) {
        upNext.aloneID = video.id.videoID
        playFromList(videos: [video], index: 0, queueSource: nil, startTime: startTime)
    }

    /// Fetches the lists for the video that just started and prepares the first of each.
    func refreshUpNext() {
        guard isQueueEnabled, let playerState, let video = playerState.currentVideo else { return }
        let id = video.id.videoID
        guard upNext.requestedID != id else { return }
        dropSuggestion()
        upNext.requestedID = id
        upNext.task?.cancel()
        upNext.reset()
        playerState.hasUpNext = false
        guard id != upNext.aloneID else { return }
        guard case .global = video.id.source, !video.isFromMediaSource,
              let instance = instancesManager?.instance(for: video), instance.isYatteeServerInstance else { return }

        let exclude = Array(Set(playerState.history.suffix(50).map(\.video.id.videoID) + upNext.recent))
        upNext.task = Task {
            do {
                let lists = try await contentService.upNext(videoID: id, exclude: exclude, instance: instance)
                guard !Task.isCancelled, playerState.currentVideo?.id == video.id else { return }
                upNext.store(lists, for: id)
                playerState.hasUpNext = !lists.watch.isEmpty || !lists.listen.isEmpty
            } catch {
                LoggingService.shared.logPlayerError("Up next failed", error: error)
                if !Task.isCancelled { upNext.requestedID = nil }
                return
            }
            // With videos still queued, the queue's own preload is the one that matters.
            guard playerState.queue.isEmpty else { return }
            let listening = playerService?.isListening == true
            let firsts = (listening ? [upNext.listen.first, upNext.watch.first] : [upNext.watch.first, upNext.listen.first])
                .compactMap { $0?.video }
            for next in firsts where !Task.isCancelled {
                await prepare(next, instance: instance)
            }
        }
    }

    private func prepare(_ video: Video, instance: Instance) async {
        guard downloadManager?.download(for: video.id)?.status != .completed,
              !upNext.watch.contains(where: { $0.video.id == video.id && $0.stream != nil }),
              let result = try? await contentService.videoForPreload(id: video.id.videoID, instance: instance),
              !Task.isCancelled, let playerService else { return }
        let (stream, audioStream) = playerService.selectStreamsForPreload(from: result.streams)
        upNext.prepared(video.id, stream: stream, audioStream: audioStream, video: result.video)
        await contentService.preloadOnServer([audioStream, stream], instance: instance)
    }

    /// Makes sure the front of the queue is what should play next. Call before advancing.
    func fillNext() {
        guard isQueueEnabled, let playerState, playerState.queueMode != .repeatOne else { return }
        if playerState.queue.isEmpty, playsAlone(playerState.currentVideo) { return }
        let listening = playerService?.isListening == true

        if !playerState.queue.isEmpty {
            guard listening, playerState.queueMode == .normal else { return }
            let ids = playerState.queue.map(\.video.id.videoID)
            if let i = UpNext.listenIndex(queue: ids, feedIDs: upNext.feedIDs, listenIDs: upNext.listenIDs) {
                if i > 0 { playerState.moveQueueItem(from: i, to: 0) }
            } else if let pick = upNext.take(listening: true) {
                suggest(pick, listening: true)
            }
            return
        }

        if playerState.queueMode == .repeatAll, !playerState.history.isEmpty {
            playerState.recycleHistoryToQueue()
        } else if let pick = upNext.take(listening: listening) {
            suggest(pick, listening: listening)
        } else if upNext.videoID == nil || !listening, let related = playerState.relatedNextCandidate {
            // No answer from a server: YouTube's first related video, as "Next" always did.
            suggest(UpNext.Candidate(video: related), listening: listening)
        }
    }

    private func suggest(_ pick: UpNext.Candidate, listening: Bool) {
        playerState?.insertNext(pick.video, stream: pick.stream, audioStream: pick.audioStream, queueSource: .manual)
        upNext.queueItemID = playerState?.queue.first?.id
        UsageLog.shared.log("up_next", [
            "mode": listening ? "listen" : "watch", "video": pick.video.id.videoID, "ready": pick.stream == nil ? "0" : "1",
        ])
    }

    /// Takes our suggestion back out of the queue (countdown cancelled, or something else started).
    func dropSuggestion() {
        guard let id = upNext.queueItemID else { return }
        playerState?.removeFromQueue(id: id)
        upNext.queueItemID = nil
    }
}

// MARK: - Server

struct UpNextLists: Sendable {
    var watch: [Video]
    var listen: [Video]
    /// Every video on the home feed that works by sound alone.
    var listenIDs: Set<String>
}

private struct UpNextResponse: Decodable, Sendable {
    let watch: [YatteeVideo]
    let listen: [YatteeVideo]
    let listenIds: [String]
}

private struct PreloadBody: Encodable, Sendable {
    let urls: [String]
}

private struct PreloadResponse: Decodable, Sendable {
    let ok: Bool
}

extension YatteeServerAPI {
    func upNext(videoID: String, exclude: [String], instance: Instance) async throws -> UpNextLists {
        let r: UpNextResponse = try await httpClient.fetch(
            GenericEndpoint.get("/api/v1/recommended/next", query: ["videoId": videoID, "exclude": exclude.joined(separator: ",")]),
            baseURL: instance.url)
        return UpNextLists(watch: r.watch.map { $0.toVideo() }, listen: r.listen.map { $0.toVideo() }, listenIDs: Set(r.listenIds))
    }

    func preload(urls: [URL], instance: Instance) async throws {
        let _: PreloadResponse = try await httpClient.fetch(
            GenericEndpoint.post("/api/v1/preload", body: PreloadBody(urls: urls.map(\.absoluteString))), baseURL: instance.url)
    }
}

extension ContentService {
    func upNext(videoID: String, exclude: [String], instance: Instance) async throws -> UpNextLists {
        try await yatteeServerAPI(for: instance).upNext(videoID: videoID, exclude: exclude, instance: instance)
    }

    func videoForPreload(id: String, instance: Instance) async throws -> (video: Video, streams: [Stream]) {
        if instance.isYatteeServerInstance {
            return try await yatteeServerAPI(for: instance).videoForPreload(id: id, instance: instance)
        }
        let result = try await videoWithStreamsAndCaptions(id: id, instance: instance)
        return (result.video, result.streams)
    }

    /// Asks the server to fetch these streams to its disk now (sound first). Best effort.
    func preloadOnServer(_ streams: [Stream?], instance: Instance) async {
        let urls = streams.compactMap { $0?.url }.filter { $0.path.hasSuffix("/proxy/relay") }
        guard instance.isYatteeServerInstance, !urls.isEmpty else { return }
        try? await yatteeServerAPI(for: instance).preload(urls: urls, instance: instance)
    }
}
