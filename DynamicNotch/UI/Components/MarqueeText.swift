// MarqueeText.swift
// DynamicNotch / UI / Components
//
// Auto-scrolling marquee label for long track titles.
//
// Engineering details
// ───────────────────
// Uses `NotchSizeCalculator.measureText` (`NSString.size(withAttributes:)`)
// instead of a nested GeometryReader-in-GeometryReader pattern, preventing
// AppKit/SwiftUI `-layoutSubtreeIfNeeded` recursion during spring animations.

import SwiftUI
import AppKit

struct MarqueeText: View {

    let text: String
    let font: Font
    var nsFont: NSFont = .systemFont(ofSize: 13, weight: .semibold)
    var containerWidth: CGFloat = 150.0
    var speed: Double = 28.0   // points per second
    var isPaused: Bool = false

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible
    @State private var offset: CGFloat = 0
    @State private var isScrolling: Bool = false
    @State private var scrollDuration: Double = 2.5
    @State private var animationToken: Int = 0
    @State private var pendingWorkItem: DispatchWorkItem? = nil

    private var lineHeight: CGFloat {
        max(16.0, ceil(nsFont.ascender - nsFont.descender + nsFont.leading) + 2.0)
    }

    var body: some View {
        let safeWidth = max(1.0, containerWidth)
        let edgeFraction = isScrolling ? min(0.12, 6.0 / safeWidth) : 0.0

        Text(text)
            .font(font)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .offset(x: offset)
            .animation(
                isScrolling
                    ? .linear(duration: scrollDuration).repeatForever(autoreverses: true)
                    : .linear(duration: 0.01),
                value: offset
            )
            .frame(width: safeWidth, height: lineHeight, alignment: .leading)
            .clipped()
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: isScrolling ? .clear : .black, location: 0.0),
                        .init(color: .black, location: edgeFraction),
                        .init(color: .black, location: 1.0 - edgeFraction),
                        .init(color: isScrolling ? .clear : .black, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .onAppear {
                recalculateAndAnimate()
            }
            .onChange(of: text) { _, _ in
                recalculateAndAnimate()
            }
            .onChange(of: containerWidth) { _, _ in
                recalculateAndAnimate()
            }
            .onChange(of: isPaused) { _, _ in
                recalculateAndAnimate()
            }
            .onChange(of: isNotchContentVisible) { _, _ in
                recalculateAndAnimate()
            }
            .onDisappear {
                cancelPendingAndReset()
            }
    }

    private func cancelPendingAndReset() {
        pendingWorkItem?.cancel()
        pendingWorkItem = nil
        animationToken &+= 1
        isScrolling = false
        offset = 0
    }

    private func recalculateAndAnimate() {
        cancelPendingAndReset()

        guard !isPaused, isNotchContentVisible, containerWidth > 0 else { return }

        let textWidth = NotchSizeCalculator.measureText(text, font: nsFont)
        guard textWidth > containerWidth + 1.0 else { return }

        let travelDistance = textWidth - containerWidth + 14.0
        let duration = max(Double(travelDistance) / speed, 2.5)
        let token = animationToken

        let workItem = DispatchWorkItem {
            guard token == animationToken, !isPaused, isNotchContentVisible else { return }
            scrollDuration = duration
            isScrolling = true
            offset = -travelDistance
        }
        pendingWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: workItem)
    }
}
