//
//  RequestFailureLog.swift
//  Yattee
//
//  Yattee Y: remembers the last failed requests, so an error shown on screen can say which
//  request failed, what came back, and carry an ID that is also in the app's log.
//

import Foundation

/// One failed request. `summary` is safe to copy: passwords, tokens and query values are left out.
struct RequestFailure: Sendable {
    let id: String
    let date: Date
    /// The error as the user sees it (`localizedDescription`).
    let message: String
    let method: String
    let url: URL
    /// Nil when no answer arrived.
    let statusCode: Int?
    let contentType: String?
    let byteCount: Int
    /// The start of the answer, redacted.
    let bodyStart: String
    /// The answer arrived but couldn't be decoded.
    let isDecodingFailure: Bool

    init(
        message: String,
        method: String,
        url: URL,
        response: HTTPURLResponse?,
        data: Data,
        isDecodingFailure: Bool = false,
        date: Date = Date()
    ) {
        id = String(UUID().uuidString.prefix(6))
        self.date = date
        self.message = message
        self.method = method
        self.url = url
        statusCode = response?.statusCode
        contentType = response?.mimeType
        byteCount = data.count
        bodyStart = Self.redactedStart(of: data)
        self.isDecodingFailure = isDecodingFailure
    }

    /// A web page came back where the app expected data: usually the wrong server.
    var isWebPage: Bool {
        guard isDecodingFailure else { return false }
        return contentType == "text/html" || bodyStart.lowercased().hasPrefix("<!doctype html")
    }

    var summary: String {
        var lines = ["ID: \(id)", "\(method) \(Self.redactedAddress(of: url))"]
        if let statusCode {
            lines.append("\(statusCode) \(contentType ?? "?"), \(byteCount) bytes")
        } else {
            lines.append("No response")
        }
        if !bodyStart.isEmpty { lines.append("Body: \(bodyStart)") }
        return lines.joined(separator: "\n")
    }

    // MARK: - Redaction

    /// The address without login, fragment or query values; the names of the query items stay.
    static func redactedAddress(of url: URL) -> String {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
            return url.host ?? "?"
        }
        parts.user = nil
        parts.password = nil
        parts.fragment = nil
        let names = (parts.queryItems ?? []).map { "\($0.name)=…" }
        parts.query = nil
        return (parts.string ?? "?") + (names.isEmpty ? "" : "?" + names.joined(separator: "&"))
    }

    static func redactedStart(of data: Data, limit: Int = 200) -> String {
        // Redact before cutting, so a secret can't escape by being cut in half.
        var text = String(decoding: data.prefix(4096), as: UTF8.self)
        let rules = [
            // Logins and queries inside addresses.
            (#"://[^/\s"'<>@]+@"#, "://…@"),
            (#"\?[^\s"'<>]+"#, "?…"),
            (#"(?i)\b(basic|bearer)\s+[^\s"',<>]+"#, "$1 …"),
            // "token": "…", password=…
            (#"(?i)([\w-]*(?:token|password|passwd|secret|auth(?!or(?!iz))|cookie|session|api_?key|sid)[\w-]*["']?\s*[:=]\s*)("[^"]*"?|'[^']*'?|[^\s,;}<>]+)"#, "$1…"),
            // Anything long and random-looking.
            (#"[A-Za-z0-9_+=-]{24,}"#, "…"),
            (#"\s+"#, " "),
        ]
        for (pattern, replacement) in rules {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        text = text.trimmingCharacters(in: .whitespaces)
        return text.count > limit ? text.prefix(limit) + "…" : text
    }
}

/// The last failed requests, in memory only.
final class RequestFailureLog: @unchecked Sendable {
    static let shared = RequestFailureLog()

    private static let capacity = 50
    private let lock = NSLock()
    private var failures: [RequestFailure] = []

    func record(_ failure: RequestFailure) {
        lock.withLock {
            failures.append(failure)
            if failures.count > Self.capacity { failures.removeFirst(failures.count - Self.capacity) }
        }
    }

    /// The newest failure with this message that was about this video. Many requests can fail
    /// with the same words, so without a match on the video there is no answer rather than a
    /// wrong one.
    func failure(message: String, videoID: String?) -> RequestFailure? {
        guard let videoID, !videoID.isEmpty else { return nil }
        let matches = lock.withLock { failures }.filter {
            $0.message == message && ($0.url.absoluteString.removingPercentEncoding ?? $0.url.absoluteString).contains(videoID)
        }
        // The video itself before its comments or captions.
        // (/videos/ID on Yattee Server, Invidious and PeerTube, /streams/ID on Piped).
        return matches.last {
            $0.url.path.hasSuffix("/videos/\(videoID)") || $0.url.path.hasSuffix("/streams/\(videoID)")
        } ?? matches.last
    }
}

/// What the error sheet copies and shares.
enum ErrorReport {
    static func text(message: String, failure: RequestFailure?, now: Date = Date()) -> String {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let time = (failure?.date ?? now).formatted(.iso8601.timeZone(separator: .colon))
        return [message, failure?.summary, "Yattee \(version), \(time)"].compactMap { $0 }.joined(separator: "\n")
    }
}
