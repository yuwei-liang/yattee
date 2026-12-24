//
//  DiagnosticsSender.swift
//  Yattee
//
//  Yattee Y: 「发日志给 Claude」 — uploads the in-app log to the Yattee Server
//  (data/diagnostics on the home NAS), where whoever is debugging reads it.
//

import SwiftUI

@MainActor
enum DiagnosticsSender {
    /// Asks what happened (quick tags + optional text), then sends.
    /// The page behind the prompt is captured first, unless a picture is passed in.
    static func ask(_ appEnvironment: AppEnvironment, screenshot: Data? = nil) {
        #if os(macOS)
        let image = screenshot
        #else
        let image = screenshot ?? ReportScreenshot.capture()
        #endif
        SendLogsPrompt.present(screenshot: image) { note, keepsImage in
            Task { await send(appEnvironment, note: note, screenshot: keepsImage ? image : nil) }
        }
    }

    static func send(_ appEnvironment: AppEnvironment, note: String = "", screenshot: Data? = nil) async {
        UsageLog.shared.log("send_logs", UsageLog.shared.location().merging(["note": String(note.prefix(120))]) { a, _ in a })
        guard let server = appEnvironment.instancesManager.enabledYatteeServerInstances.first else {
            appEnvironment.toastManager.show(
                category: .error, title: "日志没发出去", subtitle: "没有可用的 Yattee 服务器。",
                icon: "exclamationmark.triangle", iconColor: .red)
            return
        }
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        #if os(tvOS)
        let device = "Apple TV"
        #elseif os(iOS)
        let device = UIDevice.current.model
        #else
        let device = "Mac"
        #endif
        do {
            try await appEnvironment.contentService.uploadDiagnostics(
                logs: LoggingService.shared.exportLogs(), device: device, version: version, note: note, screenshot: screenshot, instance: server)
            appEnvironment.toastManager.show(
                category: .success, title: "日志已发送", subtitle: "存到了 \(server.displayName)",
                icon: "checkmark.circle", iconColor: .green)
        } catch {
            appEnvironment.toastManager.show(
                category: .error, title: "日志没发出去", subtitle: error.localizedDescription,
                icon: "exclamationmark.triangle", iconColor: .red)
        }
    }
}
