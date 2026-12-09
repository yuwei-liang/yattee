//
//  UsageLog.swift
//  Yattee
//
//  Yattee Y: what the owner does in the UI — pages, where each play comes from,
//  searches, buttons — so the app's UX can be redesigned from real use. Events go
//  only to the owner's own Yattee Server (data/events/ there), never to a third
//  party. Kept in a small file between uploads; sent every 15 minutes, when the app
//  goes to the background, or when 200 are waiting.
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class UsageLog {
    static let shared = UsageLog()

    struct Event: Codable, Sendable {
        let ts: Double
        let name: String
        let props: [String: String]
    }

    private var pending: [Event] = []
    private var lastFlush = Date()
    private var flushing = false
    private let session = String(UUID().uuidString.prefix(8))
    private let maxKept = 5000

    private lazy var fileURL: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("usage-events.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([Event].self, from: data) {
            pending = saved
        }
    }

    // MARK: - Recording

    func log(_ name: String, _ props: [String: String] = [:]) {
        pending.append(Event(ts: Date().timeIntervalSince1970, name: name, props: props))
        if pending.count > maxKept { pending.removeFirst(pending.count - maxKept) }
        persist()
        if pending.count >= 200 || Date().timeIntervalSince(lastFlush) > 15 * 60 {
            Task { await flush() }
        }
    }

    /// A play, with where it was started from: the section and the page on top of it.
    func play(videoID: String, title: String, resumeAt: Double?) {
        var props = ["video": videoID, "title": String(title.prefix(80))].merging(location()) { a, _ in a }
        if let resumeAt, resumeAt > 0 { props["resumeAt"] = String(Int(resumeAt)) }
        log("play", props)
    }

    /// Where the user is right now: section plus the kind of page on top.
    func location() -> [String: String] {
        let router = AppEnvironment.shared.navigationCoordinator.router
        let section = router.selection.id
        let top = router.stack(for: router.selection).last.map(Self.kind(of:)) ?? "root"
        return ["section": section, "page": top]
    }

    static func kind(of destination: NavigationDestination) -> String {
        let text = String(describing: destination)
        return String(text.prefix { $0 != "(" })
    }

    // MARK: - Upload

    func flush() async {
        guard !flushing, !pending.isEmpty else { return }
        let env = AppEnvironment.shared
        guard let server = env.instancesManager.enabledYatteeServerInstances.first else { return }
        flushing = true
        defer { flushing = false }
        let batch = Array(pending.prefix(1000))
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        do {
            try await env.contentService.uploadUsageEvents(
                batch, device: Self.deviceName, version: version, session: session, instance: server)
            pending.removeFirst(min(batch.count, pending.count))
            lastFlush = Date()
            persist()
        } catch {
            // Keep them; the next flush retries.
            lastFlush = Date()
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(pending) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    static var deviceName: String {
        #if os(tvOS)
        "Apple TV"
        #elseif os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        #else
        "Mac"
        #endif
    }
}
