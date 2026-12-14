//
//  SeekTimeGate.swift
//  Yattee
//
//  Yattee Y: keeps the progress bar from jumping back after a seek. mpv's time updates
//  reach the main actor asynchronously, so positions from before the seek can arrive
//  after `currentTime` was already set to the target.
//

import Foundation

/// How precisely a seek must land.
enum SeekPrecision: Sendable, Equatable {
    /// Land on the requested frame (decodes everything since the previous keyframe).
    case exact
    /// Land on the keyframe before the target: a picture sooner, a few seconds early.
    case keyframe

    /// Scrubs shorter than this stay exact: the previous keyframe could lie behind the
    /// current position, so a short drag forward would move backward.
    static let minimumKeyframeDistance: TimeInterval = 15

    static func forScrub(from current: TimeInterval, to target: TimeInterval) -> SeekPrecision {
        abs(target - current) >= minimumKeyframeDistance ? .keyframe : .exact
    }

    var mpvMode: String {
        switch self {
        case .exact: "absolute+exact"
        case .keyframe: "absolute+keyframes"
        }
    }
}

/// Decides which time updates may be shown while a seek is in flight.
struct SeekTimeGate {
    private struct Pending {
        let target: TimeInterval
        let precision: SeekPrecision
        let startedAt: Date
        var settledAt: Date?
    }

    /// After mpv reports playback restarted, how long a position far from the target is
    /// still treated as left over from an earlier seek.
    static let settleGrace: TimeInterval = 0.5
    /// Give up waiting if mpv never reports a restart (e.g. an unseekable stream).
    static let timeout: TimeInterval = 10

    private var pending: Pending?

    mutating func begin(target: TimeInterval, precision: SeekPrecision, now: Date = Date()) {
        pending = Pending(target: target, precision: precision, startedAt: now)
    }

    mutating func reset() {
        pending = nil
    }

    /// mpv's `seeking` property changed, or playback restarted (`false`).
    mutating func seekingChanged(_ seeking: Bool, now: Date = Date()) {
        if seeking {
            pending?.settledAt = nil
        } else if pending?.settledAt == nil {
            pending?.settledAt = now
        }
    }

    /// Whether a time update reflects the current seek (or no seek is in flight).
    mutating func accepts(_ time: TimeInterval, now: Date = Date()) -> Bool {
        guard let pending else { return true }
        let accepted: Bool
        if let settledAt = pending.settledAt {
            // Keyframes can be up to ~10 s apart.
            let early: TimeInterval = pending.precision == .keyframe ? 12 : 2
            let isNearTarget = time >= pending.target - early && time <= pending.target + 3
            accepted = isNearTarget || now.timeIntervalSince(settledAt) >= Self.settleGrace
        } else {
            accepted = now.timeIntervalSince(pending.startedAt) >= Self.timeout
        }
        if accepted { self.pending = nil }
        return accepted
    }
}
