//
//  PlaybackErrorHint.swift
//  Yattee
//
//  Yattee Y: says in plain words what a raw server playback error means.
//

import Foundation

enum PlaybackErrorHint {
    /// What to tell the viewer above the raw message; nil when the message has
    /// no better wording.
    static func explanation(for message: String) -> String? {
        // yt-dlp writes "you\u{2019}re" with a typographic apostrophe, so match past it.
        if message.localizedCaseInsensitiveContains("not a bot") {
            return "YouTube 暂时拦截了服务器，视频本身没问题。过一两分钟再重试。"
        }
        return nil
    }
}
