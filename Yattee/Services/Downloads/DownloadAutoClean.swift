//
//  DownloadAutoClean.swift
//  Yattee
//
//  Yattee Y: delete downloads some time after they've been watched.
//

import Foundation

/// How long after a video is watched its download is deleted.
enum DownloadAutoCleanDelay: Int, CaseIterable, Identifiable, Sendable {
    case off = -1
    case immediately = 0
    case oneDay = 1
    case threeDays = 3
    case sevenDays = 7
    case thirtyDays = 30

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .off: "关"
        case .immediately: "立即"
        case .oneDay: "1 天"
        case .threeDays: "3 天"
        case .sevenDays: "7 天"
        case .thirtyDays: "30 天"
        }
    }

    var interval: TimeInterval? {
        self == .off ? nil : TimeInterval(rawValue) * 86_400
    }
}

enum DownloadAutoClean {
    /// The completed downloads due for deletion: watched to the end at least `delay` ago,
    /// not bookmarked, and not the video that's playing now.
    /// - Parameter watchedAt: when the video was watched to the end, or nil if it wasn't.
    static func due(
        _ downloads: [Download],
        delay: DownloadAutoCleanDelay,
        now: Date = Date(),
        playingVideoID: String? = nil,
        watchedAt: (String) -> Date?,
        isBookmarked: (String) -> Bool
    ) -> [Download] {
        guard let interval = delay.interval else { return [] }
        return downloads.filter { download in
            let id = download.videoID.videoID
            guard id != playingVideoID, let watched = watchedAt(id) else { return false }
            return now.timeIntervalSince(watched) >= interval && !isBookmarked(id)
        }
    }
}

#if !os(tvOS)
extension DownloadManager {
    /// Runs the auto-clean setting once; returns how many downloads it deleted and their size.
    @discardableResult
    func runAutoClean(
        settings: DownloadSettings,
        dataManager: DataManager,
        playingVideoID: String?
    ) async -> (count: Int, bytes: Int64) {
        let due = DownloadAutoClean.due(
            completedDownloads,
            delay: settings.autoCleanDelay,
            playingVideoID: playingVideoID,
            watchedAt: { id in
                guard let entry = dataManager.watchEntry(for: id), entry.isCompleted else { return nil }
                return entry.finishedAt ?? entry.updatedAt
            },
            isBookmarked: { dataManager.isBookmarked(videoID: $0) }
        )
        guard !due.isEmpty else { return (0, 0) }
        let bytes = due.reduce(Int64(0)) { $0 + $1.totalBytes }
        await delete(due)
        LoggingService.shared.logDownload("Auto-clean deleted \(due.count) watched downloads", details: "\(bytes) bytes")
        return (due.count, bytes)
    }
}
#endif
