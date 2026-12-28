//
//  YatteeServerAPI+Recommendations.swift
//  Yattee
//
//  Yattee Y: the personal recommendation endpoints on our Yattee Server
//  (feedback from the home feed, and "换一批" rebuilds).
//

import Foundation

/// Feedback the home feed can send about a recommended video.
enum RecommendationFeedback: String, Sendable, CaseIterable {
    case more      // 多来点这种
    case deeper    // 顺着这个深挖
    case less      // 不感兴趣
    case channel   // 别再推这个频道
}

private struct RecommendationFeedbackBody: Encodable, Sendable {
    let videoId: String
    let action: String
    let reason: String?
}

private struct RecommendationFeedbackResponse: Decodable, Sendable {
    let ok: Bool
    let removed: Int?
}

private struct RecommendationRebuildResponse: Decodable, Sendable {
    let results: Int
}

/// How a watch went, for the curator: seconds watched of the length, and the one-tap rating.
struct WatchReport: Encodable, Sendable {
    let videoId: String
    let title: String?
    let author: String?
    let watched: Double
    let duration: Double
    let ended: Bool
    let ratings: [String]
    let followUp: String?
}

/// Yattee Y: a speech-to-text transcript kept on the server (for videos without captions).
struct TranscriptStatus: Decodable, Sendable {
    /// none / queued / working / done / failed
    let status: String
    let text: String?
    let model: String?
    let language: String?
    let error: String?
    let position: Int?
}

/// Yattee Y: the feed's tabs — 背景音乐 / 学点东西 / 故事.
struct RecommendationTabs: Sendable {
    var music: [Video]
    var learn: [Video]
    var story: [Video]
}

private struct RecommendationTabsResponse: Decodable, Sendable {
    let music: [YatteeVideo]
    let learn: [YatteeVideo]
    let story: [YatteeVideo]
}

/// Yattee Y: the feed as rows of one theme each, named and explained by the curator.
struct RecommendationRow: Identifiable, Sendable {
    var name: String
    /// One line on why this row is here today (may be empty).
    var why: String
    /// The row answers one of the viewer's wishes.
    var wish: Bool
    var music: Bool
    var videos: [Video]
    var id: String { name }
}

struct RecommendationRows: Sendable {
    var note: String
    var rows: [RecommendationRow]
}

private struct RecommendationRowsResponse: Decodable, Sendable {
    struct Row: Decodable, Sendable {
        let name: String
        let why: String?
        let wish: Bool?
        let music: Bool?
        let items: [YatteeVideo]
    }
    let note: String?
    let rows: [Row]
}

/// Yattee Y: one entry of the server's transcript queue (the 文字稿 list).
struct TranscriptJob: Decodable, Identifiable, Sendable {
    let id: String
    let title: String
    /// queued / working / done / failed
    let state: String
    let requestedAt: Double
    let updatedAt: Double
    let startedAt: Double?
    let worker: String?
    let error: String?
    let model: String?
    let position: Int?
    let chars: Int?

    var isActive: Bool { state == "queued" || state == "working" }
}

private struct TranscriptRequestBody: Encodable, Sendable {
    let title: String
}

private struct DiagnosticsBody: Encodable, Sendable {
    let device: String
    let version: String
    let logs: String
    let note: String
    let screenshot: String?  // base64 JPEG
}

private struct UsageEventsBody: Encodable, Sendable {
    let device: String
    let version: String
    let session: String
    let events: [UsageLog.Event]
}

private struct OKResponse: Decodable, Sendable {
    let ok: Bool
}

private struct RecommendationStatusResponse: Decodable, Sendable {
    let note: String?
}

extension YatteeServerAPI {
    /// Sends one piece of feedback. Returns how many items the server dropped from the list.
    @discardableResult
    func sendRecommendationFeedback(
        videoID: String, action: RecommendationFeedback, reason: String?, instance: Instance
    ) async throws -> Int {
        let body = RecommendationFeedbackBody(videoId: videoID, action: action.rawValue, reason: reason)
        let endpoint = GenericEndpoint.post("/api/v1/recommended/feedback", body: body)
        let response: RecommendationFeedbackResponse = try await httpClient.fetch(endpoint, baseURL: instance.url)
        return response.removed ?? 0
    }

    /// Asks Claude for a fresh list now (takes about a minute; costs one curator call).
    func rebuildRecommendations(instance: Instance) async throws -> Int {
        let endpoint = GenericEndpoint(path: "/api/v1/recommended/rebuild", method: .post, timeout: 300)
        let response: RecommendationRebuildResponse = try await httpClient.fetch(endpoint, baseURL: instance.url)
        return response.results
    }

    func transcript(videoID: String, instance: Instance) async throws -> TranscriptStatus {
        try await httpClient.fetch(GenericEndpoint.get("/api/v1/transcripts/\(videoID)"), baseURL: instance.url)
    }

    func transcriptJobs(instance: Instance) async throws -> [TranscriptJob] {
        try await httpClient.fetch(GenericEndpoint.get("/api/v1/transcripts"), baseURL: instance.url)
    }

    func recommendationTabs(instance: Instance) async throws -> RecommendationTabs {
        let r: RecommendationTabsResponse = try await httpClient.fetch(
            GenericEndpoint.get("/api/v1/recommended/tabs"), baseURL: instance.url)
        return RecommendationTabs(music: r.music.map { $0.toVideo() },
                                  learn: r.learn.map { $0.toVideo() },
                                  story: r.story.map { $0.toVideo() })
    }

    func recommendationRows(instance: Instance) async throws -> RecommendationRows {
        try await rows(at: "/api/v1/recommended/rows", instance: instance)
    }

    /// The 瑜伽 page: practised classes first, then their teachers' others and new teachers.
    func yogaRows(instance: Instance) async throws -> [RecommendationRow] {
        try await rows(at: "/api/v1/recommended/yoga", instance: instance).rows
    }

    private func rows(at path: String, instance: Instance) async throws -> RecommendationRows {
        let r: RecommendationRowsResponse = try await httpClient.fetch(GenericEndpoint.get(path), baseURL: instance.url)
        return RecommendationRows(note: r.note ?? "", rows: r.rows.map {
            RecommendationRow(name: $0.name, why: $0.why ?? "", wish: $0.wish ?? false, music: $0.music ?? false,
                              videos: $0.items.map { $0.toVideo() })
        })
    }

    func requestTranscript(videoID: String, title: String, instance: Instance) async throws -> TranscriptStatus {
        try await httpClient.fetch(
            GenericEndpoint.post("/api/v1/transcripts/\(videoID)", body: TranscriptRequestBody(title: title)),
            baseURL: instance.url)
    }

    /// Yattee Y: posts UI usage events to the server (data/events/) for UX redesign.
    func uploadUsageEvents(_ events: [UsageLog.Event], device: String, version: String, session: String, instance: Instance) async throws {
        let body = UsageEventsBody(device: device, version: version, session: session, events: events)
        let _: OKResponse = try await httpClient.fetch(
            GenericEndpoint.post("/api/v1/events", body: body), baseURL: instance.url)
    }

    /// Yattee Y: posts the in-app log to the server (data/diagnostics/) for debugging.
    func uploadDiagnostics(logs: String, device: String, version: String, note: String = "", screenshot: Data? = nil, instance: Instance) async throws {
        let body = DiagnosticsBody(device: device, version: version, logs: logs, note: note, screenshot: screenshot?.base64EncodedString())
        let _: OKResponse = try await httpClient.fetch(
            GenericEndpoint.post("/api/v1/diagnostics", body: body), baseURL: instance.url)
    }

    func sendWatchReport(_ report: WatchReport, instance: Instance) async throws {
        let endpoint = GenericEndpoint.post("/api/v1/recommended/watch-report", body: report)
        let _: OKResponse = try await httpClient.fetch(endpoint, baseURL: instance.url)
    }

    /// What the last curated round changed because of the viewer's feedback ("" when nothing).
    func recommendationNote(instance: Instance) async throws -> String {
        let response: RecommendationStatusResponse = try await httpClient.fetch(
            GenericEndpoint.get("/api/v1/recommended/status"), baseURL: instance.url)
        return response.note ?? ""
    }
}

/// A video brought over from YouTube, for the home row "从 YouTube 带来的".
struct YouTubePickBody: Encodable, Sendable {
    let videoId: String
    let title: String?
    let author: String?
    let origin: String?
}

struct YouTubePickResponse: Decodable, Sendable {
    let ok: Bool
    let title: String?
    let count: Int?
}

extension YatteeServerAPI {
    /// The row: picks not watched yet, newest first.
    func youTubePicks(instance: Instance) async throws -> [Video] {
        let response: [YatteeVideo] = try await httpClient.fetch(
            GenericEndpoint.get("/api/v1/recommended/picks"), baseURL: instance.url)
        return response.map { $0.toVideo() }
    }

    func addYouTubePick(_ body: YouTubePickBody, instance: Instance) async throws -> YouTubePickResponse {
        let endpoint = GenericEndpoint.post("/api/v1/recommended/picks", body: body)
        return try await httpClient.fetch(endpoint, baseURL: instance.url)
    }

    func removeYouTubePick(videoID: String, instance: Instance) async throws {
        let endpoint = GenericEndpoint.delete("/api/v1/recommended/picks/\(videoID)")
        let _: OKResponse = try await httpClient.fetch(endpoint, baseURL: instance.url)
    }
}

extension ContentService {
    func youTubePicks(instance: Instance) async throws -> [Video] {
        try await yatteeServerAPI(for: instance).youTubePicks(instance: instance)
    }

    func addYouTubePick(_ body: YouTubePickBody, instance: Instance) async throws -> YouTubePickResponse {
        try await yatteeServerAPI(for: instance).addYouTubePick(body, instance: instance)
    }

    func removeYouTubePick(videoID: String, instance: Instance) async throws {
        try await yatteeServerAPI(for: instance).removeYouTubePick(videoID: videoID, instance: instance)
    }
}

extension ContentService {
    func sendRecommendationFeedback(
        videoID: String, action: RecommendationFeedback, reason: String?, instance: Instance
    ) async throws -> Int {
        try await yatteeServerAPI(for: instance)
            .sendRecommendationFeedback(videoID: videoID, action: action, reason: reason, instance: instance)
    }

    func rebuildRecommendations(instance: Instance) async throws -> Int {
        try await yatteeServerAPI(for: instance).rebuildRecommendations(instance: instance)
    }

    func sendWatchReport(_ report: WatchReport, instance: Instance) async throws {
        try await yatteeServerAPI(for: instance).sendWatchReport(report, instance: instance)
    }

    func recommendationNote(instance: Instance) async throws -> String {
        try await yatteeServerAPI(for: instance).recommendationNote(instance: instance)
    }
}

// MARK: - Wishes ("跟推荐说一句")

/// Something the viewer told the feed in their own words.
struct FeedWish: Decodable, Sendable, Identifiable, Equatable {
    let id: String
    let text: String
    let ts: Double
    /// Epoch seconds; nil keeps the wish until removed.
    let until: Double?
    /// When a curated round first used it; nil while it waits for the next update.
    let used: Double?
    /// What the last round did about it, e.g. 「前面放了4部纪录片」.
    let result: String
}

struct FeedWishesStatus: Decodable, Sendable, Equatable {
    let wishes: [FeedWish]
    /// Epoch seconds of the next scheduled update.
    let nextUpdate: Double
    /// Watches that would bring the next update forward.
    let watchesToUpdate: Int
    let rebuilding: Bool
}

private struct RebuildStartResponse: Decodable, Sendable {
    let started: Bool
}

private struct FeedWishesBody: Encodable, Sendable {
    let texts: [String]
    let until: Double?
}

extension YatteeServerAPI {
    func feedWishes(instance: Instance) async throws -> FeedWishesStatus {
        try await httpClient.fetch(GenericEndpoint.get("/api/v1/recommended/wishes"), baseURL: instance.url)
    }

    func addFeedWishes(_ texts: [String], until: Date?, instance: Instance) async throws -> FeedWishesStatus {
        let body = FeedWishesBody(texts: texts, until: until?.timeIntervalSince1970)
        return try await httpClient.fetch(GenericEndpoint.post("/api/v1/recommended/wishes", body: body), baseURL: instance.url)
    }

    func removeFeedWish(id: String, instance: Instance) async throws -> FeedWishesStatus {
        try await httpClient.fetch(GenericEndpoint.delete("/api/v1/recommended/wishes/\(id)"), baseURL: instance.url)
    }

    /// Starts a rebuild on the server and returns at once (a curated round takes a minute or two,
    /// longer than a request should wait). Poll `feedWishes` until `rebuilding` is false.
    func startRecommendationRebuild(instance: Instance) async throws {
        let _: RebuildStartResponse = try await httpClient.fetch(
            GenericEndpoint.post("/api/v1/recommended/rebuild-async"), baseURL: instance.url)
    }
}

extension ContentService {
    func feedWishes(instance: Instance) async throws -> FeedWishesStatus {
        try await yatteeServerAPI(for: instance).feedWishes(instance: instance)
    }

    func addFeedWishes(_ texts: [String], until: Date?, instance: Instance) async throws -> FeedWishesStatus {
        try await yatteeServerAPI(for: instance).addFeedWishes(texts, until: until, instance: instance)
    }

    func removeFeedWish(id: String, instance: Instance) async throws -> FeedWishesStatus {
        try await yatteeServerAPI(for: instance).removeFeedWish(id: id, instance: instance)
    }

    func startRecommendationRebuild(instance: Instance) async throws {
        try await yatteeServerAPI(for: instance).startRecommendationRebuild(instance: instance)
    }

    func uploadUsageEvents(_ events: [UsageLog.Event], device: String, version: String, session: String, instance: Instance) async throws {
        try await yatteeServerAPI(for: instance).uploadUsageEvents(events, device: device, version: version, session: session, instance: instance)
    }

    func uploadDiagnostics(logs: String, device: String, version: String, note: String = "", screenshot: Data? = nil, instance: Instance) async throws {
        try await yatteeServerAPI(for: instance).uploadDiagnostics(logs: logs, device: device, version: version, note: note, screenshot: screenshot, instance: instance)
    }

    func transcript(videoID: String, instance: Instance) async throws -> TranscriptStatus {
        try await yatteeServerAPI(for: instance).transcript(videoID: videoID, instance: instance)
    }

    func transcriptJobs(instance: Instance) async throws -> [TranscriptJob] {
        try await yatteeServerAPI(for: instance).transcriptJobs(instance: instance)
    }

    func recommendationTabs(instance: Instance) async throws -> RecommendationTabs {
        try await yatteeServerAPI(for: instance).recommendationTabs(instance: instance)
    }

    func recommendationRows(instance: Instance) async throws -> RecommendationRows {
        try await yatteeServerAPI(for: instance).recommendationRows(instance: instance)
    }

    func yogaRows(instance: Instance) async throws -> [RecommendationRow] {
        try await yatteeServerAPI(for: instance).yogaRows(instance: instance)
    }

    func requestTranscript(videoID: String, title: String, instance: Instance) async throws -> TranscriptStatus {
        try await yatteeServerAPI(for: instance).requestTranscript(videoID: videoID, title: title, instance: instance)
    }
}

// MARK: - YouTube subscription sync (official YouTube Data API on the server)

struct YouTubeSubEvent: Decodable, Sendable {
    let seq: Int
    let op: String
    let channelId: String
    let title: String?
}

struct YouTubeSubChannel: Decodable, Sendable {
    let channelId: String
    let title: String?
}

struct YouTubeSubChanges: Decodable, Sendable {
    let events: [YouTubeSubEvent]
    let cursor: Int
    let channels: [YouTubeSubChannel]
}

private struct YouTubeSubscribeBody: Encodable, Sendable {
    let channelId: String
    let title: String?
}

extension YatteeServerAPI {
    func youTubeSubChanges(cursor: Int, instance: Instance) async throws -> YouTubeSubChanges {
        try await httpClient.fetch(
            GenericEndpoint.get("/api/v1/google/subscriptions/changes", query: ["cursor": String(cursor)]), baseURL: instance.url)
    }

    func youTubeSubscribe(channelID: String, title: String?, instance: Instance) async throws {
        let _: OKResponse = try await httpClient.fetch(
            GenericEndpoint.post("/api/v1/google/subscriptions", body: YouTubeSubscribeBody(channelId: channelID, title: title)),
            baseURL: instance.url)
    }

    func youTubeUnsubscribe(channelID: String, instance: Instance) async throws {
        let _: OKResponse = try await httpClient.fetch(
            GenericEndpoint.delete("/api/v1/google/subscriptions/\(channelID)"), baseURL: instance.url)
    }
}

extension ContentService {
    func youTubeSubChanges(cursor: Int, instance: Instance) async throws -> YouTubeSubChanges {
        try await yatteeServerAPI(for: instance).youTubeSubChanges(cursor: cursor, instance: instance)
    }
    func youTubeSubscribe(channelID: String, title: String?, instance: Instance) async throws {
        try await yatteeServerAPI(for: instance).youTubeSubscribe(channelID: channelID, title: title, instance: instance)
    }
    func youTubeUnsubscribe(channelID: String, instance: Instance) async throws {
        try await yatteeServerAPI(for: instance).youTubeUnsubscribe(channelID: channelID, instance: instance)
    }
}
