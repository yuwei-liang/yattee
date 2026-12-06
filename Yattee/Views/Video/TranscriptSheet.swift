//
//  TranscriptSheet.swift
//  Yattee
//
//  Yattee Y: the video's captions as plain text, to read, select or copy — whole, or
//  wrapped for an AI chat (title, channel, link and an opening line on top).
//

#if !os(tvOS)
import SwiftUI
#if os(macOS)
import AppKit
#endif

struct TranscriptSheet: View {
    let video: Video

    @Environment(\.appEnvironment) private var appEnvironment
    @Environment(\.dismiss) private var dismiss

    @State private var captions: [Caption] = []
    @State private var selected: Caption?
    @State private var text = ""
    @State private var isLoading = true
    @State private var errorText: String?
    @State private var copiedNote: String?
    /// No captions: the speech-to-text transcript on the server (made by the home GPU box).
    @State private var speech: TranscriptStatus?
    @State private var noCaptions = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                header
                Divider()
                content
            }
            .padding(16)
            .navigationTitle("文字稿")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.large])
        #elseif os(macOS)
        .frame(minWidth: 560, minHeight: 560)
        #endif
        .task { await loadCaptions() }
        .onChange(of: selected) { _, caption in
            guard let caption else { return }
            Task { await loadText(caption) }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(video.title)
                .font(.headline)
                .lineLimit(2)
            HStack(spacing: 6) {
                Text(video.author.name)
                if video.duration > 0 {
                    Text("·")
                    Text(Self.durationText(video.duration))
                }
                if captions.count > 1 {
                    Text("·")
                    Picker("字幕", selection: $selected) {
                        ForEach(captions) { caption in
                            Text(Self.label(for: caption)).tag(Optional(caption))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                } else if let selected {
                    Text("·")
                    Text(Self.label(for: selected))
                } else if speech?.status == "done" {
                    Text("·")
                    Text("语音识别（可能有错字）")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    copy(text, note: "已复制全文（\(text.count) 字）")
                } label: {
                    Label("复制全文", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)

                Button {
                    copy(forAI, note: "已复制，可以直接粘贴给 AI")
                } label: {
                    Label("复制给 AI", systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)

                if let copiedNote {
                    Text(copiedNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(text.isEmpty)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if isLoading {
            VStack(spacing: 10) {
                ProgressView()
                Text("正在取字幕…").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if noCaptions, speech?.status != "done" {
            speechPanel
        } else if let errorText {
            ContentUnavailableView("没有文字稿", systemImage: "text.badge.xmark", description: Text(errorText))
        } else {
            ScrollView {
                Text(text)
                    .font(.body)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - Speech to text

    @ViewBuilder
    private var speechPanel: some View {
        VStack(spacing: 14) {
            Image(systemName: "waveform.badge.mic")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("这个视频没有字幕")
                .font(.headline)
            switch speech?.status {
            case "queued", "working":
                ProgressView()
                Text(speech?.status == "working"
                     ? "家里的 Alienware 正在听写，几分钟后出来…"
                     : "已排队\(speech?.position.map { "（第 \($0) 个）" } ?? "")，家里的 Alienware 会依次听写…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Text("可以先关掉，好了以后所有设备打开都能看到。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            default:
                if speech?.status == "failed" {
                    Text("上次没成功：\(speech?.error ?? "")")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                }
                Text("可以用语音识别生成文字稿：家里的 Alienware 来听写，几分钟后出来，存在家里的服务器上，所有设备都能看。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    Task { await requestSpeech() }
                } label: {
                    Label("用语音识别生成", systemImage: "waveform")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var transcriptServer: Instance? {
        appEnvironment?.instancesManager.enabledYatteeServerInstances.first
    }

    private func loadSpeech() async {
        guard let appEnvironment, let server = transcriptServer else {
            fail("没有可用的 Yattee 服务器。")
            return
        }
        noCaptions = true
        isLoading = false
        while !Task.isCancelled {
            guard let status = try? await appEnvironment.contentService.transcript(videoID: video.id.videoID, instance: server) else {
                fail("连不上服务器，取不到文字稿。")
                return
            }
            speech = status
            if status.status == "done", let done = status.text {
                text = done
                return
            }
            guard status.status == "queued" || status.status == "working" else { return }
            try? await Task.sleep(for: .seconds(6))
        }
    }

    private func requestSpeech() async {
        guard let appEnvironment, let server = transcriptServer else { return }
        speech = try? await appEnvironment.contentService.requestTranscript(
            videoID: video.id.videoID, title: video.title, instance: server)
        await loadSpeech()
    }

    // MARK: - Copy

    private var shareLink: String {
        "https://www.youtube.com/watch?v=\(video.id.videoID)"
    }

    private var forAI: String {
        """
        下面是一个 YouTube 视频的文字稿（字幕整理，可能有识别错误）。请先读完，我接着会问你一些问题。

        标题：\(video.title)
        频道：\(video.author.name)
        链接：\(shareLink)

        ---
        \(text)
        """
    }

    private func copy(_ string: String, note: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
        #else
        UIPasteboard.general.string = string
        #endif
        copiedNote = note
    }

    // MARK: - Loading

    private func loadCaptions() async {
        guard let appEnvironment,
              let instance = appEnvironment.instancesManager.instance(for: video) else {
            fail("没有可用的服务器。")
            return
        }
        do {
            let list = try await appEnvironment.contentService.captions(videoID: video.id.videoID, instance: instance)
            captions = Self.ordered(list, preferred: appEnvironment.settingsManager.preferredSubtitlesLanguage)
            guard let first = captions.first else {
                await loadSpeech()
                return
            }
            selected = first
        } catch {
            fail(error.localizedDescription)
        }
    }

    private func loadText(_ caption: Caption) async {
        isLoading = true
        errorText = nil
        copiedNote = nil
        do {
            let (data, _) = try await URLSession.shared.data(from: caption.url)
            let parsed = Self.plainText(fromVTT: String(decoding: data, as: UTF8.self))
            if parsed.isEmpty {
                fail("字幕是空的。")
                return
            }
            text = parsed
            isLoading = false
        } catch {
            fail(error.localizedDescription)
        }
    }

    private func fail(_ message: String) {
        errorText = message
        isLoading = false
    }

    // MARK: - Helpers

    /// Real subtitles first (the preferred language, then Chinese, then English), then the
    /// automatic captions in the video's own language ("Original"), then the rest.
    static func ordered(_ captions: [Caption], preferred: String?) -> [Caption] {
        func rank(_ c: Caption) -> Int {
            let base = c.baseLanguageCode.lowercased()
            let isOriginal = c.languageCode.hasSuffix("-orig") || c.label.contains("Original")
            if !c.isAutoGenerated {
                if let preferred, base == preferred.lowercased() { return 0 }
                if base == "zh" { return 1 }
                if base == "en" { return 2 }
                return 3
            }
            return isOriginal ? 4 : 6 + (base == "zh" || base == "en" ? 0 : 1)
        }
        return captions.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }

    static func label(for caption: Caption) -> String {
        caption.label
            .replacingOccurrences(of: " (auto-generated)", with: "（自动）")
            .replacingOccurrences(of: "auto-generated", with: "自动")
    }

    static func durationText(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// WebVTT → readable text: drops the header, cue timings and inline tags, removes the
    /// rolling repeats of automatic captions, and joins lines into paragraphs.
    static func plainText(fromVTT vtt: String) -> String {
        var lines: [String] = []
        for raw in vtt.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line == "WEBVTT" || line.hasPrefix("Kind:") || line.hasPrefix("Language:")
                || line.hasPrefix("NOTE") || line.contains("-->") || Int(line) != nil {
                continue
            }
            let clean = line
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&nbsp;", with: " ")
                .trimmingCharacters(in: .whitespaces)
            guard !clean.isEmpty, !lines.suffix(2).contains(clean) else { continue }
            lines.append(clean)
        }

        // Paragraphs: break after a sentence end once a paragraph is long enough.
        var paragraphs: [String] = []
        var current = ""
        for line in lines {
            let isCJK = line.unicodeScalars.first.map { $0.value >= 0x2E80 } ?? false
            if current.isEmpty {
                current = line
            } else {
                current += (isCJK ? "" : " ") + line
            }
            if current.count > 280, let last = line.last, ".?!。？！".contains(last) {
                paragraphs.append(current)
                current = ""
            }
        }
        if !current.isEmpty { paragraphs.append(current) }
        return paragraphs.joined(separator: "\n\n")
    }
}
#endif
