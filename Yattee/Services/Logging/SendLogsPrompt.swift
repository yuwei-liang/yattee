//
//  SendLogsPrompt.swift
//  Yattee
//
//  Yattee Y: "发生了什么？" before 「发日志给 Claude」. Quick tags plus an
//  optional line (dictation works), presented above whatever is on screen —
//  the player lives in its own window on iOS, so a root .sheet would hide
//  behind it.
//

import SwiftUI

struct SendLogsView: View {
    var screenshot: Data?
    let onSend: (_ note: String, _ keepsScreenshot: Bool) -> Void
    let onCancel: () -> Void

    @State private var tags: Set<String> = []
    @State private var text = ""
    @State private var keepsScreenshot = true
    @FocusState private var textFocused: Bool

    static let quickTags = ["卡住了", "没声音", "画面问题", "闪退", "很慢", "按钮不对", "其他"]

    private var note: String {
        let picked = Self.quickTags.filter { tags.contains($0) }.joined(separator: "、")
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (picked.isEmpty, line.isEmpty) {
        case (true, true): return ""
        case (false, true): return picked
        case (true, false): return line
        case (false, false): return "\(picked) — \(line)"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("发生了什么？")
                .font(.title2.weight(.bold))
            Text("选一个或者说一句，也可以留空直接发。")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            tagGrid

            screenshotRow

            #if os(tvOS)
            // A vertical-axis field takes all the free height on tvOS.
            TextField("补充一句（可以语音输入）", text: $text)
                .focused($textFocused)
            #else
            TextField("补充一句（可以语音输入）", text: $text, axis: .vertical)
                .lineLimit(1...4)
                .focused($textFocused)
                .textFieldStyle(.roundedBorder)
            #endif

            HStack {
                Button("取消", role: .cancel) { onCancel() }
                Spacer()
                Button {
                    onSend(note, screenshot != nil && keepsScreenshot)
                } label: {
                    Label("发送", systemImage: "paperplane.fill")
                        .padding(.horizontal, 8)
                }
                #if !os(tvOS)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                #endif
            }
        }
        .padding(24)
        #if os(macOS)
        .frame(width: 420)
        #elseif os(tvOS)
        .frame(maxWidth: 1000)
        // Opaque: over the player, the page behind showed through the prompt.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tvFullScreenCoverBackground()
        #endif
    }

    /// The picture that goes along, with a way to leave it out.
    @ViewBuilder private var screenshotRow: some View {
        #if !os(macOS)
        if let screenshot, let image = UIImage(data: screenshot) {
            HStack(spacing: 16) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(height: Self.previewHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .opacity(keepsScreenshot ? 1 : 0.3)
                Toggle("附上截图", isOn: $keepsScreenshot)
            }
        }
        #endif
    }

    #if os(tvOS)
    private static let previewHeight: CGFloat = 180
    #else
    private static let previewHeight: CGFloat = 90
    #endif

    private var tagGrid: some View {
        #if os(tvOS)
        let columns = [GridItem(.adaptive(minimum: 220), spacing: 16)]
        #else
        let columns = [GridItem(.adaptive(minimum: 88), spacing: 8)]
        #endif
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            ForEach(Self.quickTags, id: \.self) { tag in
                let on = tags.contains(tag)
                Button {
                    if on { tags.remove(tag) } else { tags.insert(tag) }
                } label: {
                    #if os(tvOS)
                    // A mark, not a tint: a tinted button was white on white while focused.
                    let label = on ? "✓ \(tag)" : tag
                    #else
                    let label = tag
                    #endif
                    Text(label)
                        .font(.subheadline.weight(on ? .semibold : .regular))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        #if !os(tvOS)
                        .background(on ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.12),
                                    in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Color.accentColor : .clear))
                        #endif
                }
                #if !os(tvOS)
                .buttonStyle(.plain)
                #endif
            }
        }
    }
}

@MainActor
enum SendLogsPrompt {
    #if !os(macOS)
    private static weak var presented: UIViewController?
    static var isPresented: Bool { presented != nil }
    #endif

    static func present(screenshot: Data? = nil, onSend: @escaping (_ note: String, _ keepsScreenshot: Bool) -> Void) {
        #if os(macOS)
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else { onSend("", screenshot != nil); return }
        var sheetWindow: NSWindow?
        let view = SendLogsView(
            screenshot: screenshot,
            onSend: { note, keeps in
                if let sheetWindow { window.endSheet(sheetWindow) }
                onSend(note, keeps)
            },
            onCancel: { if let sheetWindow { window.endSheet(sheetWindow) } })
        let host = NSHostingController(rootView: view)
        let sheet = NSWindow(contentViewController: host)
        sheetWindow = sheet
        window.beginSheet(sheet)
        #else
        guard let top = topViewController() else { onSend("", screenshot != nil); return }
        var hostRef: UIViewController?
        let view = SendLogsView(
            screenshot: screenshot,
            onSend: { note, keeps in hostRef?.dismiss(animated: true); onSend(note, keeps) },
            onCancel: { hostRef?.dismiss(animated: true) })
        let host = UIHostingController(rootView: view)
        hostRef = host
        #if os(iOS)
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        #endif
        presented = host
        top.present(host, animated: true)
        #endif
    }

    #if !os(macOS)
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
            .filter { !$0.isHidden && $0.alpha > 0 && $0.rootViewController != nil }
            .sorted { $0.windowLevel.rawValue > $1.windowLevel.rawValue }
        let window = windows.first(where: \.isKeyWindow) ?? windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
        return top
    }
    #endif
}
