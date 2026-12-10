//
//  SeekToastView.swift
//  Yattee
//
//  Yattee Y: big "+10s" / "-10s" readout in the middle of the player when the
//  seek buttons are tapped. Repeated taps in the same direction add up.
//

import SwiftUI

#if os(iOS)

@MainActor
@Observable
final class SeekToast {
    static let shared = SeekToast()

    /// Signed total of the current burst of taps, in seconds.
    private(set) var total: Int = 0
    private(set) var isVisible = false
    private(set) var bump = 0

    private var lastTap: Date = .distantPast
    private var hideTask: Task<Void, Never>?

    func add(_ seconds: Int) {
        let now = Date()
        let sameDirection = (total >= 0) == (seconds >= 0)
        if isVisible, sameDirection, now.timeIntervalSince(lastTap) < 1.2 {
            total += seconds
        } else {
            total = seconds
        }
        lastTap = now
        bump += 1
        isVisible = true
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { self?.isVisible = false }
        }
    }
}

struct SeekToastView: View {
    private var toast = SeekToast.shared

    var body: some View {
        Group {
            if toast.isVisible {
                let forward = toast.total >= 0
                HStack(spacing: 8) {
                    Image(systemName: forward ? "goforward" : "gobackward")
                        .font(.system(size: 26, weight: .semibold))
                    Text(forward ? "+\(toast.total)s" : "\(toast.total)s")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .background(.black.opacity(0.55), in: Capsule())
                .scaleEffect(toast.isVisible ? 1 : 0.9)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                .animation(.spring(duration: 0.2), value: toast.bump)
                .offset(x: forward ? 70 : -70, y: -90)
            }
        }
        .allowsHitTesting(false)
    }
}

#endif
