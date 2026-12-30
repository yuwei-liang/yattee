//
//  YatteeYTests.swift
//  YatteeTests
//
//  Tests for Yattee Y fork additions: the add-source link and CJK subtitle fonts.
//

import Foundation
import Testing
@testable import Yattee

// MARK: - Source Link

@Suite("Source Link")
struct SourceLinkTests {

    @Test("Parses a full add-source link")
    func parsesFullLink() throws {
        let url = try #require(URL(string:
            "yattee://add-source?url=http%3A%2F%2Fnas.example.ts.net%3A8085&name=NAS&proxy=1&user=me&pass=p%40ss%26w0rd"))
        let request = try #require(SourceLink.parse(url))
        #expect(request.url.absoluteString.hasPrefix("http://nas.example.ts.net:8085"))
        #expect(request.name == "NAS")
        #expect(request.proxiesVideos)
        #expect(request.username == "me")
        #expect(request.password == "p@ss&w0rd")
    }

    @Test("Proxy defaults on and can be turned off")
    func proxyFlag() throws {
        let on = try #require(SourceLink.parse(URL(string: "yattee://add-source?url=http://a.example:8085")!))
        #expect(on.proxiesVideos)
        let off = try #require(SourceLink.parse(URL(string: "yattee://add-source?url=http://a.example:8085&proxy=0")!))
        #expect(!off.proxiesVideos)
        #expect(off.username == nil && off.password == nil)
    }

    @Test("Ignores other links and links without a server")
    func ignoresOtherLinks() {
        #expect(SourceLink.parse(URL(string: "yattee://video/dQw4w9WgXcQ")!) == nil)
        #expect(SourceLink.parse(URL(string: "yattee://add-source")!) == nil)
        #expect(SourceLink.parse(URL(string: "https://add-source?url=http://a.example")!) == nil)
    }
}

// MARK: - Subtitle Fonts

@Suite("Subtitle Fonts")
struct SubtitleFontTests {

    @Test("Text font options use the bundled CJK font")
    func cjkFamilies() {
        #expect(SubtitleFont.sansSerif.mpvFontName == "Noto Sans SC")
        #expect(SubtitleFont.serif.mpvFontName == "Noto Sans SC")
    }

    @Test("Bundled font is copied into its own fonts directory")
    func fontsDirectory() throws {
        let dir = try #require(SubtitleFonts.directory)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir)
        #expect(files == ["NotoSansSC-Regular.otf"])
    }
}

// MARK: - Tap Behavior

@Suite("Tap Behavior")
@MainActor
struct TapBehaviorTests {

    @Test("Tapping a video's title plays it by default, like YouTube")
    func textAreaDefaultsToPlay() {
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: "textAreaTapAction")
        defaults.removeObject(forKey: "textAreaTapAction")
        defer { if let saved { defaults.set(saved, forKey: "textAreaTapAction") } }
        #expect(SettingsManager().textAreaTapAction == .playVideo)
    }
}

// MARK: - Watch Progress

@Suite("Watch Progress")
@MainActor
struct WatchProgressTests {

    @Test("Watching a finished video again puts it back in Continue Watching")
    func rewatchClearsFinished() {
        let entry = WatchEntry(
            videoID: "rewatch", sourceRawValue: "youtube", title: "T",
            authorName: "C", authorID: "c", duration: 100
        )
        entry.updateProgress(seconds: 95)
        #expect(entry.isFinished)
        entry.updateProgress(seconds: 20)
        #expect(!entry.isFinished)
        #expect(entry.finishedAt == nil)
    }
}

// MARK: - Sleep Timer

@Suite("Sleep Timer", .serialized)
@MainActor
struct SleepTimerTests {

    @Test("Countdown shows minutes and seconds, and cancel clears it")
    func countdown() {
        let timer = SleepTimer.shared
        defer { timer.cancel() }
        timer.start(minutes: 15, environment: nil)
        #expect(timer.isActive)
        #expect(["15:00", "14:59"].contains(timer.caption ?? ""))
        #expect(timer.selectedMinutes == 15)
        timer.cancel()
        #expect(!timer.isActive && timer.caption == nil)
    }

    @Test("End-of-video mode stops playback once, then turns off")
    func endOfVideo() {
        let timer = SleepTimer.shared
        defer { timer.cancel() }
        #expect(!timer.consumeEndOfVideo())
        timer.startEndOfVideo(environment: nil)
        #expect(timer.caption == "播完这条")
        #expect(timer.consumeEndOfVideo())
        #expect(!timer.isActive)
        #expect(!timer.consumeEndOfVideo())
    }
}

// MARK: - Resume

@Suite("Resume Behavior")
@MainActor
struct ResumeBehaviorTests {

    @Test("A started video continues where it stopped, without asking")
    func resumeDefaultsToContinue() {
        let settings = SettingsManager()
        let key = settings.platformKey(.resumeAction)
        let saved = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.removeObject(forKey: key)
        defer { if let saved { UserDefaults.standard.set(saved, forKey: key) } }
        settings.clearCache()
        #expect(settings.resumeAction == .continueWatching)
    }
}

// MARK: - Seeking

@Suite("Seek time gate")
struct SeekTimeGateTests {
    private let start = Date(timeIntervalSince1970: 1_000)
    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    /// `#expect` cannot call mutating methods.
    private func check(_ gate: inout SeekTimeGate, _ time: TimeInterval, now: Date, accepted: Bool,
                       sourceLocation: SourceLocation = #_sourceLocation) {
        let result = gate.accepts(time, now: now)
        #expect(result == accepted, sourceLocation: sourceLocation)
    }

    @Test("Passes everything when no seek is in flight")
    func passesWithoutSeek() {
        var gate = SeekTimeGate()
        check(&gate, 0, now: start, accepted: true)
        check(&gate, 500, now: start, accepted: true)
    }

    @Test("Drops the old position until playback restarts at the target")
    func dropsStaleTimes() {
        var gate = SeekTimeGate()
        gate.begin(target: 1_800, precision: .keyframe, now: start)
        check(&gate, 60, now: at(0.01), accepted: false)
        gate.seekingChanged(true, now: at(0.02))
        check(&gate, 60.1, now: at(3), accepted: false)
        gate.seekingChanged(false, now: at(3.1))
        check(&gate, 60.2, now: at(3.11), accepted: false)
        check(&gate, 1_795.2, now: at(3.12), accepted: true)
        check(&gate, 1_795.3, now: at(3.15), accepted: true)
    }

    @Test("A second seek ignores where the first one landed")
    func overlappingSeeks() {
        var gate = SeekTimeGate()
        gate.begin(target: 300, precision: .keyframe, now: start)
        gate.begin(target: 900, precision: .keyframe, now: at(0.2))
        // The first seek finishes after the second was requested.
        gate.seekingChanged(false, now: at(0.3))
        check(&gate, 298, now: at(0.31), accepted: false)
        gate.seekingChanged(true, now: at(0.32))
        check(&gate, 298, now: at(2), accepted: false)
        gate.seekingChanged(false, now: at(2.1))
        check(&gate, 897, now: at(2.11), accepted: true)
    }

    @Test("Follows mpv when it really landed elsewhere, and when no restart ever comes")
    func recovers() {
        var landedElsewhere = SeekTimeGate()
        landedElsewhere.begin(target: 900, precision: .exact, now: start)
        landedElsewhere.seekingChanged(false, now: at(1))
        check(&landedElsewhere, 700, now: at(1.1), accepted: false)
        check(&landedElsewhere, 700.5, now: at(1.6), accepted: true)

        var neverRestarts = SeekTimeGate()
        neverRestarts.begin(target: 900, precision: .exact, now: start)
        check(&neverRestarts, 60, now: at(9), accepted: false)
        check(&neverRestarts, 61, now: at(10), accepted: true)
    }

    @Test("Loading another video clears the pending seek")
    func resets() {
        var gate = SeekTimeGate()
        gate.begin(target: 900, precision: .exact, now: start)
        gate.reset()
        check(&gate, 0, now: start, accepted: true)
    }

    @Test("Long drags use keyframes, short ones stay exact")
    func scrubPrecision() {
        #expect(SeekPrecision.forScrub(from: 100, to: 1_000) == .keyframe)
        #expect(SeekPrecision.forScrub(from: 1_000, to: 100) == .keyframe)
        #expect(SeekPrecision.forScrub(from: 100, to: 108) == .exact)
        #expect(SeekPrecision.forScrub(from: 100, to: 92) == .exact)
    }
}

@Suite("Author channel link")
struct AuthorChannelLinkTests {
    @Test("No channel ID and no URL: no channel to open")
    func emptyIDHasNoChannel() {
        #expect(!Author(id: "", name: "王志安").hasRealChannelInfo)
        #expect(Author(id: "UC123", name: "A").hasRealChannelInfo)
        #expect(Author(id: "", name: "A", url: URL(string: "https://example.com/c/a")).hasRealChannelInfo)
        #expect(!Author(id: "UC123", name: "A", hasRealChannelInfo: false).hasRealChannelInfo)
    }

    @Test("Saved authors still decode, and an empty ID stays unlinked")
    func decodesSavedAuthors() throws {
        let saved = #"{"id":"","name":"A","hasRealChannelInfo":true}"#
        let author = try JSONDecoder().decode(Author.self, from: Data(saved.utf8))
        #expect(!author.hasRealChannelInfo)
        let roundTrip = try JSONDecoder().decode(Author.self, from: JSONEncoder().encode(Author(id: "UC1", name: "B")))
        #expect(roundTrip.hasRealChannelInfo && roundTrip.id == "UC1")
    }
}

// MARK: - Download auto-clean

@Suite("Download Auto Clean")
@MainActor
struct DownloadAutoCleanTests {
    private func download(_ id: String) -> Download {
        let video = Video(
            id: .global(id), title: id, description: nil,
            author: Author(id: "UC1", name: "Channel"), duration: 600,
            publishedAt: nil, publishedText: nil, viewCount: nil, likeCount: nil,
            thumbnails: [], isLive: false, isUpcoming: false, scheduledStartTime: nil
        )
        return Download(video: video, quality: "720p", formatID: "22",
                        streamURL: URL(string: "https://example.com/v.mp4")!)
    }

    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func offDeletesNothing() {
        let due = DownloadAutoClean.due([download("a")], delay: .off, now: now,
                                        watchedAt: { _ in .distantPast }, isBookmarked: { _ in false })
        #expect(due.isEmpty)
    }

    @Test func waitsForTheDelayAndSkipsUnwatchedBookmarkedAndPlaying() {
        let watched: [String: Date] = [
            "old": now.addingTimeInterval(-4 * 86_400),
            "recent": now.addingTimeInterval(-86_400),
            "saved": now.addingTimeInterval(-10 * 86_400),
            "playing": now.addingTimeInterval(-10 * 86_400),
        ]
        let all = ["old", "recent", "saved", "playing", "unwatched"].map(download)
        let due = DownloadAutoClean.due(all, delay: .threeDays, now: now, playingVideoID: "playing",
                                        watchedAt: { watched[$0] }, isBookmarked: { $0 == "saved" })
        #expect(due.map(\.videoID.videoID) == ["old"])
    }

    @Test func immediatelyTakesEveryWatchedOne() {
        let due = DownloadAutoClean.due(["a", "b"].map(download), delay: .immediately, now: now,
                                        watchedAt: { $0 == "a" ? now : nil }, isBookmarked: { _ in false })
        #expect(due.map(\.videoID.videoID) == ["a"])
    }
}

// MARK: - Stream URL Health

@Suite("Stream URL Health")
struct StreamURLHealthTests {
    private let direct = URL(string: "https://rr2---sn-a5mlrnll.googlevideo.com/videoplayback?expire=1797680192&itag=137")!
    private let relay = URL(string:
        "http://192.168.1.2:8085/proxy/relay?url=https%3A%2F%2Frr2.googlevideo.com%2Fvideoplayback%3Fexpire%3D1&sig=x&exp=1797680192")!

    @Test("Spots expired YouTube and relay URLs")
    func expiry() {
        let before = Date(timeIntervalSince1970: 1_797_680_000)
        let after = Date(timeIntervalSince1970: 1_797_900_000)
        for url in [direct, relay] {
            #expect(!StreamURLHealth.isExpired(url, now: before))
            #expect(StreamURLHealth.isExpired(url, now: after))
        }
    }

    @Test("Never calls local files, other hosts or missing URLs expired")
    func expiryIgnoresOthers() {
        #expect(!StreamURLHealth.isExpired(nil))
        #expect(!StreamURLHealth.isExpired(URL(fileURLWithPath: "/tmp/a.mp4")))
        #expect(!StreamURLHealth.isExpired(URL(string: "https://example.com/v?expire=1")!))
    }

    @Test("Tells direct YouTube URLs from relayed ones")
    func kinds() {
        #expect(StreamURLHealth.isDirectYouTube(direct))
        #expect(!StreamURLHealth.isDirectYouTube(relay))
        #expect(StreamURLHealth.isServerRelay(relay))
        #expect(!StreamURLHealth.isServerRelay(direct))
        #expect(!StreamURLHealth.isDirectYouTube(URL(string: "https://notgooglevideo.com/x")!))
    }

    @Test("Reads a refusal from mpv's log")
    func refusal() {
        #expect(StreamURLHealth.isRefusal(logLines: ["https: HTTP error 403 Forbidden", "Failed to open x"]))
        #expect(!StreamURLHealth.isRefusal(logLines: ["https: HTTP error 500 Internal Server Error"]))
        #expect(!StreamURLHealth.isRefusal(logLines: []))
    }

    @Test("Errors on screen carry no stream URL")
    func readableErrors() {
        let raw = BackendError.loadFailed("loading failed: [stream/error] Failed to open \(direct.absoluteString).")
        #expect(raw.localizedDescription.contains("Failed to open"))
        #expect(!raw.localizedDescription.contains("googlevideo"))
        #expect(BackendError.streamRefused.localizedDescription.contains("403"))
    }
}

@Suite("Up Next")
struct UpNextTests {
    @Test("Listening: driving, sound only, CarPlay or locked, but never picture in picture")
    func listening() {
        func on(_ d: Bool, _ a: Bool, _ c: Bool, _ b: Bool, pip: Bool = false) -> Bool {
            UpNext.isListening(driving: d, audioOnly: a, carPlay: c, background: b, pip: pip)
        }
        #expect(!on(false, false, false, false))
        #expect(on(true, false, false, false))
        #expect(on(false, true, false, false))
        #expect(on(false, false, true, false))
        #expect(on(false, false, false, true))
        #expect(!on(false, false, false, true, pip: true))
    }

    @Test("While listening, feed videos that need the picture wait; the viewer's own never do")
    func listenIndex() {
        func index(_ queue: [String], feed: Set<String>, listen: Set<String>) -> Int? {
            UpNext.listenIndex(queue: queue, feedIDs: feed, listenIDs: listen)
        }
        #expect(index(["game", "talk"], feed: ["game", "talk"], listen: ["talk"]) == 1)
        #expect(index(["mine", "talk"], feed: ["talk"], listen: ["talk"]) == 0)
        #expect(index(["game"], feed: ["game"], listen: ["talk"]) == nil)
        #expect(index(["game"], feed: ["game"], listen: []) == 0)
        #expect(index([], feed: [], listen: ["talk"]) == nil)
    }
}

@Suite("Yoga lengths")
struct YogaLengthTests {
    @Test("Every class falls under exactly one length besides 全部", arguments: [5, 14, 15, 24, 25, 37, 38, 90])
    func oneBucket(minutes: Int) {
        let matching = YogaLength.allCases.filter { $0 != .all && $0.contains(Double(minutes * 60)) }
        #expect(matching.count == 1)
        #expect(YogaLength.all.contains(Double(minutes * 60)))
    }
}

// MARK: - Playback Error Hint

@Suite("Playback error hint")
struct PlaybackErrorHintTests {

    @Test("YouTube's bot check is explained, with either apostrophe", arguments: ["you're", "you\u{2019}re"])
    func botCheck(word: String) {
        let raw = "Video not found: yt-dlp failed: ERROR: [youtube] abc: Sign in to confirm \(word) not a bot. Use --cookies"
        #expect(PlaybackErrorHint.explanation(for: raw)?.contains("暂时拦截") == true)
    }

    @Test("Other errors keep only their own message")
    func otherErrors() {
        #expect(PlaybackErrorHint.explanation(for: "Video unavailable") == nil)
        #expect(PlaybackErrorHint.explanation(for: "Unknown error") == nil)
    }
}

// MARK: - Watch Progress Sync

@Suite("Watch progress to iCloud during playback")
struct WatchProgressCloudSaveTests {

    @Test("At the start of a video, then every two minutes")
    func due() {
        let now = Date()
        #expect(PlayerService.isCloudSaveDue(videoID: "a", last: nil, now: now))
        #expect(PlayerService.isCloudSaveDue(videoID: "a", last: ("b", now), now: now))
        #expect(!PlayerService.isCloudSaveDue(videoID: "a", last: ("a", now.addingTimeInterval(-60)), now: now))
        #expect(PlayerService.isCloudSaveDue(videoID: "a", last: ("a", now.addingTimeInterval(-120)), now: now))
    }
}

// MARK: - Server Health

@Suite("Yattee Server health answer")
struct ServerHealthAnswerTests {

    @Test("Only a Yattee Server's own answer counts as healthy")
    func healthAnswer() {
        #expect(InstancesManager.isHealthAnswer(Data(#"{"status":"ok"}"#.utf8)))
        #expect(!InstancesManager.isHealthAnswer(Data("<!DOCTYPE html> <html lang=\"en\">".utf8)))
        #expect(!InstancesManager.isHealthAnswer(Data(#"{"status":"starting"}"#.utf8)))
        #expect(!InstancesManager.isHealthAnswer(Data("[]".utf8)))
        #expect(!InstancesManager.isHealthAnswer(Data()))
    }
}

// MARK: - Request Failure Log

/// Answers every request with a prepared page.
private final class CannedURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "text/html"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("<!DOCTYPE html> <html lang=\"en\">".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite("Request failure log")
struct RequestFailureLogTests {

    private func failure(_ address: String, message: String = "broken", body: String = "") -> RequestFailure {
        RequestFailure(message: message, method: "GET", url: URL(string: address)!, response: nil, data: Data(body.utf8))
    }

    @Test("A web page instead of video info is reported with ID, address, status and body")
    func webPageAnswer() async throws {
        struct Answer: Decodable, Sendable { let title: String }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CannedURLProtocol.self]
        let client = HTTPClient(session: URLSession(configuration: configuration))
        var message = ""
        do {
            let _: Answer = try await client.fetch(
                GenericEndpoint.get("/api/v1/videos/failLogTest"), baseURL: URL(string: "http://mac.example.com:8085")!
            )
        } catch {
            message = error.localizedDescription
        }

        let failure = try #require(RequestFailureLog.shared.failure(message: message, videoID: "failLogTest"))
        let report = ErrorReport.text(message: message, failure: failure)
        #expect(report.hasPrefix("Failed to decode response: The answer is not JSON\nID: \(failure.id)\n"))
        #expect(report.contains("GET http://mac.example.com:8085/api/v1/videos/failLogTest\n200 text/html, 32 bytes\nBody: <!DOCTYPE html>"))
        #expect(PlaybackErrorHint.explanation(for: message, failure: failure)?.contains("mac.example.com") == true)
    }

    @Test("Only a failure about the same video is found, the video itself first")
    func lookup() {
        let log = RequestFailureLog()
        log.record(failure("http://a.example.com/api/v1/videos/abc"))
        log.record(failure("http://a.example.com/api/v1/comments/abc?page=1"))
        log.record(failure("http://a.example.com/api/v1/popular"))
        #expect(log.failure(message: "broken", videoID: "abc")?.url.path == "/api/v1/videos/abc")
        #expect(log.failure(message: "broken", videoID: "other") == nil)
        #expect(log.failure(message: "else", videoID: "abc") == nil)
        #expect(log.failure(message: "broken", videoID: nil) == nil)
    }

    @Test("Logins, tokens and query values are left out", arguments: [
        #"{"token": "hunter2", "title": "ok"}"#,
        #"{"access_token":"hunter2"}"#,
        "password=hunter2&x=1",
        "Authorization: Basic hunter2",
        "see http://me:hunter2@nas.example.com/x",
        "see http://nas.example.com/relay?u=hunter2",
        "hunter2hunter2hunter2hunter2hunter2",
    ])
    func redaction(body: String) {
        let summary = failure("http://me:hunter2@nas.example.com/v/abc?token=hunter2", body: body).summary
        #expect(!summary.contains("hunter2"))
        #expect(summary.contains("GET http://nas.example.com/v/abc?token=…"))
    }

    @Test("Ordinary fields stay readable")
    func ordinaryFields() {
        #expect(failure("http://a.example.com/x", body: #"{"author": "Molly"}"#).summary.contains("Molly"))
    }
}
