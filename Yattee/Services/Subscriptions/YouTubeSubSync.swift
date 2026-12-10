//
//  YouTubeSubSync.swift
//  Yattee
//
//  Yattee Y: keeps local subscriptions in step with the viewer's YouTube
//  account. The Yattee Server holds the Google authorization and talks to the
//  official YouTube Data API; the app only replays its add/remove log and
//  mirrors its own subscribe/unsubscribe back. Only the local data context is
//  synced; server/Invidious/Piped accounts are left alone.
//

import Foundation

@MainActor
final class YouTubeSubSync {
    static let shared = YouTubeSubSync()

    private let cursorKey = "yatteeY.youTubeSubsCursor"
    private let minInterval: TimeInterval = 15 * 60
    private var lastRun: Date?
    private var running = false

    private var server: Instance? {
        AppEnvironment.shared.instancesManager.enabledYatteeServerInstances.first
    }

    /// Pulls YouTube-side changes into local subscriptions. Quiet no-op when the
    /// server has no linked account (409) or is unreachable.
    func sync(force: Bool = false) async {
        guard !running else { return }
        if !force, let lastRun, Date().timeIntervalSince(lastRun) < minInterval { return }
        let env = AppEnvironment.shared
        guard let server, env.subscriptionService.currentContext.isLocal else { return }
        running = true
        defer { running = false; lastRun = Date() }

        let defaults = UserDefaults.standard
        let firstRun = defaults.object(forKey: cursorKey) == nil
        let cursor = defaults.integer(forKey: cursorKey)
        let changes: YouTubeSubChanges
        do {
            changes = try await env.contentService.youTubeSubChanges(cursor: cursor, instance: server)
        } catch {
            LoggingService.shared.debug("YouTube sub sync skipped: \(error.localizedDescription)", category: .general)
            return
        }

        let dm = env.dataManager
        var toAdd: [(channelID: String, name: String)] = []
        var removed = 0
        // Replay in order so an add followed by a remove ends removed.
        var final: [String: YouTubeSubEvent] = [:]
        for event in changes.events { final[event.channelId] = event }
        for event in changes.events where final[event.channelId]?.seq == event.seq {
            if event.op == "add" {
                if !dm.isSubscribed(to: event.channelId) {
                    toAdd.append((event.channelId, event.title ?? event.channelId))
                }
            } else if event.op == "remove", dm.isSubscribed(to: event.channelId) {
                dm.unsubscribe(from: event.channelId)
                removed += 1
            }
        }
        let imported = toAdd.isEmpty ? 0 : dm.importSubscriptionsFromExternal(toAdd).imported

        // First run on this device: local-only channels go up to YouTube.
        var pushed = 0
        if firstRun {
            let onYouTube = Set(changes.channels.map(\.channelId))
            for sub in dm.subscriptions() where !onYouTube.contains(sub.channelID) {
                do {
                    try await env.contentService.youTubeSubscribe(channelID: sub.channelID, title: sub.name, instance: server)
                    pushed += 1
                } catch {
                    LoggingService.shared.warning("YouTube subscribe failed for \(sub.channelID): \(error.localizedDescription)", category: .general)
                }
            }
        }

        defaults.set(changes.cursor, forKey: cursorKey)
        LoggingService.shared.info(
            "YouTube sub sync: +\(imported) -\(removed) pushed \(pushed) (cursor \(cursor)→\(changes.cursor), \(changes.channels.count) on YouTube)",
            category: .general)
        UsageLog.shared.log("youtube_sub_sync", ["added": "\(imported)", "removed": "\(removed)", "pushed": "\(pushed)"])
    }

    /// Mirrors a local subscribe to YouTube. Fire-and-forget.
    func mirrorSubscribe(channelID: String, name: String?) {
        guard let server else { return }
        Task {
            do {
                try await AppEnvironment.shared.contentService.youTubeSubscribe(channelID: channelID, title: name, instance: server)
            } catch {
                LoggingService.shared.warning("YouTube subscribe mirror failed: \(error.localizedDescription)", category: .general)
            }
        }
    }

    /// Mirrors a local unsubscribe to YouTube. Fire-and-forget.
    func mirrorUnsubscribe(channelID: String) {
        guard let server else { return }
        Task {
            do {
                try await AppEnvironment.shared.contentService.youTubeUnsubscribe(channelID: channelID, instance: server)
            } catch {
                LoggingService.shared.warning("YouTube unsubscribe mirror failed: \(error.localizedDescription)", category: .general)
            }
        }
    }
}
