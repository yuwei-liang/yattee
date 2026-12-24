//
//  ReportScreenshot.swift
//  Yattee
//
//  Yattee Y: a picture of the page a problem is reported from. On Apple TV, holding
//  Play/Pause on any page takes it and opens the report (in the player: the 报告 button);
//  on iPhone and iPad, a system screenshot offers to send it.
//

#if !os(macOS)
import SwiftUI
import UIKit

@MainActor
enum ReportScreenshot {
    /// What is on screen now, as JPEG: every visible window, lowest level first.
    static func capture() -> Data? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return nil }
        let windows = scene.windows
            .filter { !$0.isHidden && $0.alpha > 0 }
            .sorted { $0.windowLevel.rawValue < $1.windowLevel.rawValue }
        guard let bounds = windows.first?.screen.bounds, !bounds.isEmpty else { return nil }
        let format = UIGraphicsImageRendererFormat()
        #if os(tvOS)
        format.scale = 1
        #else
        format.scale = 2
        #endif
        format.opaque = true
        return UIGraphicsImageRenderer(bounds: bounds, format: format).jpegData(withCompressionQuality: 0.8) { _ in
            for window in windows {
                window.drawHierarchy(in: window.frame, afterScreenUpdates: false)
            }
        }
    }
}

#if os(iOS)
@MainActor
enum ScreenshotReportOffer {
    /// After a system screenshot: a toast that sends the same picture as a report.
    static func offer(_ appEnvironment: AppEnvironment) {
        guard !appEnvironment.instancesManager.enabledYatteeServerInstances.isEmpty,
              let image = ReportScreenshot.capture() else { return }
        appEnvironment.toastManager.show(
            category: .info, title: "有问题要反馈？", subtitle: "截图和日志一起发给 Claude",
            icon: "camera.viewfinder", iconColor: .accentColor,
            action: ToastAction(label: "报告", systemImage: "ladybug") {
                DiagnosticsSender.ask(appEnvironment, screenshot: image)
            },
            autoDismissDelay: 6)
    }
}
#endif

#if os(tvOS)
/// Invisible view that watches its window for a held Play/Pause button.
struct TVHoldToReport: UIViewRepresentable {
    let onHold: @MainActor () -> Void

    func makeUIView(context: Context) -> HostView { HostView(onHold: onHold) }
    func updateUIView(_ view: HostView, context: Context) { view.onHold = onHold }

    final class HostView: UIView {
        var onHold: @MainActor () -> Void
        private var recognizer: UILongPressGestureRecognizer?

        init(onHold: @escaping @MainActor () -> Void) {
            self.onHold = onHold
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override var canBecomeFocused: Bool { false }

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
            recognizer = nil
            guard let newWindow else { return }
            let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
            hold.allowedPressTypes = [NSNumber(value: UIPress.PressType.playPause.rawValue)]
            hold.minimumPressDuration = 0.8
            newWindow.addGestureRecognizer(hold)
            recognizer = hold
        }

        @objc private func held(_ gesture: UILongPressGestureRecognizer) {
            if gesture.state == .began { onHold() }
        }
    }
}
#endif
#endif
