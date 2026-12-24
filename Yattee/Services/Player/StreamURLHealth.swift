//
//  StreamURLHealth.swift
//  Yattee
//
//  Yattee Y: tells whether a stream URL has expired, and whether a refused load
//  (HTTP 403) came from YouTube's CDN, so the player can recover instead of
//  asking for the same URL again.
//

import Foundation

enum StreamURLHealth {
    /// Seconds before the stated expiry from which a URL is no longer worth opening.
    static let expiryMargin: TimeInterval = 60

    /// A signed YouTube CDN URL that the player opens directly.
    static func isDirectYouTube(_ url: URL?) -> Bool {
        guard let host = url?.host()?.lowercased() else { return false }
        return host == "googlevideo.com" || host.hasSuffix(".googlevideo.com")
    }

    /// The same stream, fetched through our Yattee Server.
    static func isServerRelay(_ url: URL?) -> Bool {
        url?.path().hasSuffix("/proxy/relay") == true
    }

    /// True when the URL's own expiry time has passed. Queue items keep the URL they were
    /// preloaded with, which can be days old by the time the video's turn comes.
    static func isExpired(_ url: URL?, now: Date = Date()) -> Bool {
        guard let url else { return false }
        let key: String
        if isDirectYouTube(url) {
            key = "expire"
        } else if isServerRelay(url) {
            key = "exp"
        } else {
            return false
        }
        guard let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == key })?.value,
            let expiry = TimeInterval(value) else { return false }
        return expiry - expiryMargin <= now.timeIntervalSince1970
    }

    /// Whether mpv's log lines for a load show that the server refused the URL.
    static func isRefusal(logLines: [String]) -> Bool {
        logLines.contains { $0.localizedCaseInsensitiveContains("HTTP error 403") }
    }

    /// Drops URLs from an error message: a signed stream URL is a thousand characters
    /// of noise on screen.
    static func withoutURLs(_ message: String) -> String {
        message.replacing(/https?:\/\/\S+/, with: "…")
    }
}
