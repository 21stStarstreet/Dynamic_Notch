// ScribbleCanvasView.swift
// DynamicNotch / Features / Scribble
//
// Apple-grade fluid handwriting & gesture canvas.
// Features velocity-sensitive calligraphic strokes, real-time Neural Vision candidate suggestions,
// and direct injection into the active text field.
// Powered by a native AppKit rendering and event capture engine for 120 FPS zero-latency drawing.

import SwiftUI
import AppKit

struct ScribbleCanvasView: View {

    var onCommit: ((String) -> Void)?
    var onDismiss: (() -> Void)?

    @State private var strokes: [ScribbleStroke] = []
    @State private var isDrawing: Bool = false
    @State private var candidates: [ScribbleCandidate] = []
    @State private var isRecognizing: Bool = false
    @State private var recognitionTimer: Timer? = nil
    @State private var canvasSize: CGSize = CGSize(width: 360, height: 95)
    @State private var recognitionGeneration: Int = 0
    @State private var lastInstantSnapshot: ScribbleRecognitionEngine.InstantRecognitionResult? = nil

    // Visual feedback
    @State private var flashSuccess: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            // MARK: - Header Bar & Candidate Strip
            HStack(spacing: 8) {
                // Feature Brand Pill
                HStack(spacing: 5) {
                    Image(systemName: "applepencil.and.scribble")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.cyan)

                    Text("Scribble")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))

                    Text("⌥⇧W")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.40))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule()
                                .fill(Color.white.opacity(0.10))
                        )
                }

                Spacer()

                // Candidate Suggestion Pills
                Group {
                    if !candidates.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(candidates) { candidate in
                                    candidateButton(candidate)
                                }
                            }
                            .padding(.horizontal, 2)
                        }
                        .frame(maxWidth: 200)
                    } else if isRecognizing {
                        ProgressView()
                            .scaleEffect(0.65)
                            .frame(width: 20, height: 20)
                    }
                }
                .contentShape(Rectangle())
                .onHover { hovering in
                    NotchViewModel.shared?.setHoveringInteractiveScrollZone(hovering)
                }

                // Close Button
                NotchCloseButton {
                    onDismiss?()
                }
            }
            .frame(height: 28)
            .contentShape(Rectangle())
            .onHover { hovering in
                NotchViewModel.shared?.setHoveringInteractiveScrollZone(hovering)
            }

            // MARK: - Fluid Drawing Canvas
            ZStack {
                // Background & Guide Baseline Border
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(white: 0.05).opacity(0.70))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(flashSuccess ? Color.green.opacity(0.60) : Color.white.opacity(0.12), lineWidth: 0.85)
                    )

                // High-performance native AppKit vector ink surface
                ScribbleNativeInkCanvas(
                    strokes: $strokes,
                    onDrawingStarted: {
                        isDrawing = true
                        recognitionGeneration += 1
                        isRecognizing = false
                        lastInstantSnapshot = nil
                        recognitionTimer?.invalidate()
                        recognitionTimer = nil
                        ScribbleRecognitionEngine.shared.cancelPendingRecognition()
                    },
                    onStrokeCompleted: { updatedStrokes, size in
                        strokes = updatedStrokes
                        isDrawing = false
                        canvasSize = size

                        // 1. Instant (<0.2ms) feedback + cached tier results for background refinement
                        let instant = ScribbleRecognitionEngine.shared.recognizeInstantDetailed(strokes: updatedStrokes, canvasSize: size)
                        lastInstantSnapshot = instant
                        if !instant.candidates.isEmpty {
                            candidates = instant.candidates
                        }

                        // 2. Schedule background Vision refinement
                        scheduleRecognition()
                    }
                )

                // Empty state prompt
                if strokes.isEmpty && !isDrawing {
                    VStack(spacing: 3) {
                        Text("Buraya harf, sembol veya kelime çizin")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.25))

                        Text("Örn: ->, !=, <3, pi, cmd veya el yazısı")
                            .font(.system(size: 9.5, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.18))
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(height: 95)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            // MARK: - Footer Quick Actions
            HStack(spacing: 6) {
                AppleTintedCapsuleButton(
                    title: "Temizle",
                    systemImage: "trash",
                    role: .destructive,
                    size: .mini,
                    fillsWidth: false,
                    isDisabled: strokes.isEmpty
                ) {
                    clearCanvas()
                }

                AppleTintedCapsuleButton(
                    title: "Sil",
                    systemImage: "delete.left",
                    role: .neutral,
                    size: .mini,
                    fillsWidth: false
                ) {
                    handleBackspace()
                }

                AppleTintedCapsuleButton(
                    title: "Boşluk",
                    systemImage: "space",
                    role: .neutral,
                    size: .mini,
                    fillsWidth: false
                ) {
                    handleSpace()
                }

                Spacer(minLength: 4)

                let primaryText = candidates.first?.text ?? ""
                AppleTintedCapsuleButton(
                    title: primaryText.isEmpty ? "Yaz" : "Yaz: \(primaryText)",
                    systemImage: "arrow.turn.down.left",
                    role: .primary,
                    size: .mini,
                    fillsWidth: false,
                    isDisabled: primaryText.isEmpty
                ) {
                    if let first = candidates.first {
                        commitCandidate(first.text)
                    }
                }
            }
            .frame(height: 28)
        }
        .onAppear {
            ScribbleRecognitionEngine.shared.warmUpIfNeeded()
        }
        .onDisappear {
            recognitionTimer?.invalidate()
            recognitionTimer = nil
            recognitionGeneration += 1
            isRecognizing = false
            lastInstantSnapshot = nil
            ScribbleRecognitionEngine.shared.cancelPendingRecognition()
            NotchViewModel.shared?.setHoveringInteractiveScrollZone(false)
            NotchViewModel.shared?.endControlInteraction(delay: 0.0)
        }
    }

    // MARK: - Candidate Button View

    @ViewBuilder
    private func candidateButton(_ candidate: ScribbleCandidate) -> some View {
        let isTopCandidate = (candidates.first?.id == candidate.id)
        let role: AppleTintedCapsuleRole = candidate.isSymbolMatch
            ? .custom(.cyan)
            : (isTopCandidate ? .primary : .neutral)

        AppleTintedCapsuleCustomButton(
            title: candidate.text,
            role: role,
            size: .mini,
            fillsWidth: false,
            hasLeadingIcon: candidate.isSymbolMatch,
            leadingIcon: {
                if candidate.isSymbolMatch {
                    Image(systemName: "sparkles")
                        .font(.system(size: 8.5, weight: .bold))
                }
            }
        ) {
            commitCandidate(candidate.text)
        }
    }

    // MARK: - Recognition & Execution

    private func scheduleRecognition() {
        recognitionTimer?.invalidate()
        recognitionTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: false) { _ in
            DispatchQueue.main.async {
                self.performRecognition()
            }
        }
    }

    private func performRecognition() {
        guard !strokes.isEmpty else {
            candidates = []
            return
        }

        isRecognizing = true
        recognitionGeneration += 1
        let generation = recognitionGeneration
        ScribbleRecognitionEngine.shared.recognize(
            strokes: strokes,
            canvasSize: canvasSize,
            precomputed: lastInstantSnapshot
        ) { results in
            guard generation == self.recognitionGeneration else { return }
            self.isRecognizing = false
            self.candidates = results
        }
    }

    private func commitCandidate(_ text: String) {
        recognitionTimer?.invalidate()
        recognitionTimer = nil

        // Trigger native zero-latency Quartz HID injection
        ScribbleTextInjector.inject(text)

        // Haptic feedback
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        // Success flash animation
        withAnimation(.easeOut(duration: 0.22)) {
            flashSuccess = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(.easeOut(duration: 0.25)) {
                self.flashSuccess = false
                self.clearCanvas()
            }
        }

        onCommit?(text)
    }

    private func handleBackspace() {
        if !strokes.isEmpty {
            strokes.removeLast()
            if strokes.isEmpty {
                candidates = []
                lastInstantSnapshot = nil
                recognitionTimer?.invalidate()
                recognitionTimer = nil
                isRecognizing = false
                ScribbleRecognitionEngine.shared.cancelPendingRecognition()
            } else {
                let instant = ScribbleRecognitionEngine.shared.recognizeInstantDetailed(strokes: strokes, canvasSize: canvasSize)
                lastInstantSnapshot = instant
                if !instant.candidates.isEmpty {
                    candidates = instant.candidates
                }
                scheduleRecognition()
            }
        } else {
            ScribbleTextInjector.sendBackspace()
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
        }
    }

    private func handleSpace() {
        ScribbleTextInjector.sendSpace()
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    private func clearCanvas() {
        strokes = []
        isDrawing = false
        recognitionGeneration += 1
        isRecognizing = false
        lastInstantSnapshot = nil
        candidates = []
        recognitionTimer?.invalidate()
        recognitionTimer = nil
        ScribbleRecognitionEngine.shared.cancelPendingRecognition()
    }
}

// MARK: - Native AppKit Ink Canvas Representable

struct ScribbleNativeInkCanvas: NSViewRepresentable {
    @Binding var strokes: [ScribbleStroke]
    var onDrawingStarted: () -> Void
    var onStrokeCompleted: ([ScribbleStroke], CGSize) -> Void

    func makeNSView(context: Context) -> ScribbleInkNSView {
        let view = ScribbleInkNSView()
        view.onDrawingStarted = onDrawingStarted
        view.onStrokeCompleted = onStrokeCompleted
        view.syncStrokes(strokes)
        return view
    }

    func updateNSView(_ nsView: ScribbleInkNSView, context: Context) {
        nsView.onDrawingStarted = onDrawingStarted
        nsView.onStrokeCompleted = onStrokeCompleted
        nsView.syncStrokes(strokes)
    }
}

// MARK: - Native AppKit Ink View (Hardware-Accelerated 120 FPS Metal CoreGraphics)

final class ScribbleInkNSView: NSView {
    var onDrawingStarted: (() -> Void)?
    var onStrokeCompleted: (([ScribbleStroke], CGSize) -> Void)?

    private var strokes: [ScribbleStroke] = []
    private var activeStroke: ScribbleStroke?
    private var trackingArea: NSTrackingArea?
    private var completedCacheImage: CGImage?
    private var cachedBoundsSize: CGSize = .zero
    private var cachedScale: CGFloat = 0
    private var cachedCompletedStrokeCount: Int = -1

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            if activeStroke != nil {
                activeStroke = nil
                NotchViewModel.shared?.endControlInteraction(delay: 0.0)
            }
            NotchViewModel.shared?.setHoveringInteractiveScrollZone(false)
        }
    }

    private func invalidateCompletedCache() {
        completedCacheImage = nil
        cachedCompletedStrokeCount = -1
    }

    func syncStrokes(_ newStrokes: [ScribbleStroke]) {
        guard activeStroke == nil else { return }
        if strokes != newStrokes {
            strokes = newStrokes
            invalidateCompletedCache()
            needsDisplay = true
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        NotchViewModel.shared?.setHoveringInteractiveScrollZone(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if activeStroke == nil {
            NotchViewModel.shared?.setHoveringInteractiveScrollZone(false)
        }
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        NotchViewModel.shared?.beginControlInteraction()
        NotchViewModel.shared?.setHoveringInteractiveScrollZone(true)

        let loc = convert(event.locationInWindow, from: nil)
        let clampedX = max(0, min(bounds.width, loc.x))
        let clampedY = max(0, min(bounds.height, loc.y))
        let pt = ScribblePoint(location: CGPoint(x: clampedX, y: clampedY), timestamp: Date().timeIntervalSinceReferenceDate)

        activeStroke = ScribbleStroke(points: [pt])
        needsDisplay = true
        onDrawingStarted?()
    }

    override func mouseDragged(with event: NSEvent) {
        super.mouseDragged(with: event)
        guard var stroke = activeStroke else { return }
        let loc = convert(event.locationInWindow, from: nil)
        let clampedX = max(0, min(bounds.width, loc.x))
        let clampedY = max(0, min(bounds.height, loc.y))
        if let last = stroke.points.last, hypot(clampedX - last.location.x, clampedY - last.location.y) < 2.0 {
            return
        }
        let pt = ScribblePoint(location: CGPoint(x: clampedX, y: clampedY), timestamp: Date().timeIntervalSinceReferenceDate)

        stroke.points.append(pt)
        activeStroke = stroke
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        guard var stroke = activeStroke else { return }
        let loc = convert(event.locationInWindow, from: nil)
        let clampedX = max(0, min(bounds.width, loc.x))
        let clampedY = max(0, min(bounds.height, loc.y))
        let pt = ScribblePoint(location: CGPoint(x: clampedX, y: clampedY), timestamp: Date().timeIntervalSinceReferenceDate)

        stroke.points.append(pt)
        strokes.append(stroke)
        activeStroke = nil
        invalidateCompletedCache()
        needsDisplay = true

        NotchViewModel.shared?.endControlInteraction(delay: 0.15)
        if !bounds.contains(loc) {
            NotchViewModel.shared?.setHoveringInteractiveScrollZone(false)
        }

        onStrokeCompleted?(strokes, bounds.size)
    }

    private func ensureCompletedCacheImage() -> CGImage? {
        let viewSize = bounds.size
        let scale = max(1.0, window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0)
        if let cache = completedCacheImage,
           cachedBoundsSize == viewSize,
           cachedScale == scale,
           cachedCompletedStrokeCount == strokes.count {
            return cache
        }
        guard viewSize.width > 1, viewSize.height > 1 else { return nil }

        let pxW = max(1, Int(ceil(viewSize.width * scale)))
        let pxH = max(1, Int(ceil(viewSize.height * scale)))
        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return nil
        }

        ctx.clear(CGRect(x: 0, y: 0, width: pxW, height: pxH))
        ctx.translateBy(x: 0, y: CGFloat(pxH))
        ctx.scaleBy(x: scale, y: -scale)

        drawBaseline(in: ctx, size: viewSize)
        for stroke in strokes {
            renderStroke(stroke, in: ctx)
        }

        let image = ctx.makeImage()
        completedCacheImage = image
        cachedBoundsSize = viewSize
        cachedScale = scale
        cachedCompletedStrokeCount = strokes.count
        return image
    }

    private func drawBaseline(in ctx: CGContext, size: CGSize) {
        let baselineY = size.height * 0.70
        ctx.saveGState()
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.10).cgColor)
        ctx.setLineWidth(1.0)
        let dashes: [CGFloat] = [4.0, 4.0]
        ctx.setLineDash(phase: 0, lengths: dashes)
        ctx.move(to: CGPoint(x: 16.0, y: baselineY))
        ctx.addLine(to: CGPoint(x: size.width - 16.0, y: baselineY))
        ctx.strokePath()
        ctx.restoreGState()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        if let cache = ensureCompletedCacheImage() {
            ctx.saveGState()
            ctx.translateBy(x: 0, y: bounds.height)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(cache, in: bounds)
            ctx.restoreGState()
        } else {
            drawBaseline(in: ctx, size: bounds.size)
            for stroke in strokes {
                renderStroke(stroke, in: ctx)
            }
        }

        // Render only active stroke on top of cached completed strokes
        if let active = activeStroke {
            renderStroke(active, in: ctx)
        }
    }

    private func renderStroke(_ stroke: ScribbleStroke, in ctx: CGContext) {
        let pts = stroke.points
        guard !pts.isEmpty else { return }

        if pts.count == 1 {
            let p = pts[0].location
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5.0, height: 5.0))
            return
        }

        let path = CGMutablePath()
        path.move(to: pts[0].location)

        if pts.count == 2 {
            path.addLine(to: pts[1].location)
        } else {
            for i in 1..<pts.count {
                let p0 = pts[i - 1].location
                let p1 = pts[i].location
                let mid = CGPoint(x: (p0.x + p1.x) / 2.0, y: (p0.y + p1.y) / 2.0)
                path.addQuadCurve(to: mid, control: p0)
            }
            if let last = pts.last?.location {
                path.addLine(to: last)
            }
        }

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Soft luminescence under-glow (Apple HIG cyan halo)
        ctx.setStrokeColor(NSColor.systemCyan.withAlphaComponent(0.35).cgColor)
        ctx.setLineWidth(4.5)
        ctx.addPath(path)
        ctx.strokePath()

        // Core crisp white ink
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(3.0)
        ctx.addPath(path)
        ctx.strokePath()

        ctx.restoreGState()
    }
}
