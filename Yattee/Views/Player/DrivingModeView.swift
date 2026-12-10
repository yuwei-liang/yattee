//
//  DrivingModeView.swift
//  Yattee
//
//  Yattee Y: full-screen driving mode on iPhone. Three huge buttons
//  (previous / play-pause / next) and the title; everything else hidden.
//  "黑屏" blacks the screen out and dims it while the sound keeps playing.
//

import SwiftUI

#if os(iOS)
import UIKit

@MainActor
@Observable
final class DrivingMode {
    static let shared = DrivingMode()
    var isOn = false
}

struct DrivingModeView: View {
    @Environment(\.appEnvironment) private var appEnvironment
    @State private var isDark = false
    @State private var savedBrightness: CGFloat?
    @State private var nextBump = 0
    @State private var previousBump = 0

    private var playerService: PlayerService? { appEnvironment?.playerService }
    private var state: PlayerState? { playerService?.state }

    private var isPlaying: Bool { state?.playbackState == .playing }
    private var isLoading: Bool {
        state?.playbackState == .loading || state?.playbackState == .buffering
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isDark {
                darkScreen
            } else {
                controls
            }
        }
        .statusBarHidden(isDark)
        .persistentSystemOverlays(isDark ? .hidden : .automatic)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            UsageLog.shared.log("driving_mode", ["on": "1"])
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            restoreBrightness()
        }
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    DrivingMode.shared.isOn = false
                } label: {
                    Label("退出", systemImage: "xmark")
                        .font(.title3.weight(.semibold))
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .background(.white.opacity(0.15), in: Capsule())
                }
                Spacer()
                Button {
                    goDark()
                } label: {
                    Label("黑屏", systemImage: "moon.fill")
                        .font(.title3.weight(.semibold))
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .background(.white.opacity(0.15), in: Capsule())
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 8)

            Spacer(minLength: 16)

            VStack(spacing: 6) {
                Text(state?.currentVideo?.title ?? "")
                    .font(.title2.weight(.bold))
                    .lineLimit(3)
                Text(state?.currentVideo?.author.name ?? "")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, 24)

            Spacer(minLength: 16)

            bigButton(icon: isLoading ? "hourglass" : (isPlaying ? "pause.fill" : "play.fill"),
                      size: 200, tint: .white.opacity(0.22)) {
                playerService?.togglePlayPause()
                UsageLog.shared.log("driving_button", ["button": "playPause"])
            }

            Spacer(minLength: 16)

            HStack(spacing: 16) {
                bigButton(icon: "backward.end.fill", size: nil, tint: .white.opacity(0.14), bump: previousBump) {
                    previousBump += 1
                    UsageLog.shared.log("driving_button", ["button": "previous"])
                    Task { await playerService?.playPrevious() }
                }
                bigButton(icon: "forward.end.fill", size: nil, tint: .white.opacity(0.14), bump: nextBump) {
                    nextBump += 1
                    UsageLog.shared.log("driving_button", ["button": "next"])
                    Task { await playerService?.playNext() }
                }
                .disabled(state?.canPlayNext != true)
                .opacity(state?.canPlayNext == true ? 1 : 0.35)
            }
            .frame(height: 150)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    private func bigButton(icon: String, size: CGFloat?, tint: Color, bump: Int = 0,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                if let size {
                    Circle().fill(tint).frame(width: size, height: size)
                } else {
                    RoundedRectangle(cornerRadius: 28).fill(tint)
                }
                Image(systemName: icon)
                    .font(.system(size: size == nil ? 64 : 84, weight: .bold))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, value: bump)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(maxWidth: size == nil ? .infinity : size, maxHeight: size == nil ? .infinity : size)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Dark screen

    private var darkScreen: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("轻点恢复")
                .font(.headline)
                .foregroundStyle(.white.opacity(0.18))
                .padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { wake() }
    }

    private func goDark() {
        UsageLog.shared.log("driving_button", ["button": "dark"])
        savedBrightness = UIScreen.main.brightness
        UIScreen.main.brightness = 0.02
        // Let the phone lock on its own; background audio keeps playing.
        UIApplication.shared.isIdleTimerDisabled = false
        withAnimation(.easeInOut(duration: 0.3)) { isDark = true }
    }

    private func wake() {
        restoreBrightness()
        UIApplication.shared.isIdleTimerDisabled = true
        withAnimation(.easeInOut(duration: 0.3)) { isDark = false }
    }

    private func restoreBrightness() {
        if let savedBrightness {
            UIScreen.main.brightness = savedBrightness
            self.savedBrightness = nil
        }
    }
}

#endif
