// ScreenshotAlertView.swift
// DynamicNotch / Features / Screenshot
//
// Apple-grade Vertical Centered Screenshot Card for Dynamic Notch (AirPods Style):
//   1. Top: Minimalist Header Title + Close '✕' button
//   2. Center: Really Big Screenshot Hero Stage (2:1 aspect ratio with live preview)
//   3. Bottom: SADECE APPLE LOGOLARIYLA Dairesel Butonlar (AirDrop, WhatsApp, Paylaşım)

import SwiftUI
import AppKit
import ImageIO
import Vision

struct ScreenshotAlertView: View {

    let item: ScreenshotItem
    let observer: ScreenshotObserver
    var notchBottomY: CGFloat = 0
    let onDismiss: () -> Void

    @State private var isCopied: Bool = false
    @State private var isOCRDone: Bool = false
    @State private var isHoveringHero: Bool = false
    @State private var shareButtonView: NSView? = nil

    private let appleBlue     = Color(red: 0.04, green: 0.52, blue: 1.0)
    private let whatsAppGreen = Color(red: 0.16, green: 0.78, blue: 0.38)
    private let ocrPurple     = Color(red: 0.75, green: 0.35, blue: 0.95)

    private var isTurkish: Bool {
        Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
    }

    private var titleText: String {
        isTurkish ? "Ekran Görüntüsü Alındı" : "Screenshot Captured"
    }

    private let heroWidth: CGFloat  = 240
    private let heroHeight: CGFloat = 114

    var body: some View {
        VStack(spacing: 9) {
            headerView
            heroStageView
            actionButtonsDock
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    // MARK: - 1. TOP: Minimalist Header + Close '✕'
    private var headerView: some View {
        HStack(alignment: .center, spacing: 6) {
            Text(item.recognizedText != nil ? (isTurkish ? "Metin Panoya Kopyalandı" : "Text Copied") : titleText)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)

            if item.recognizedText != nil {
                Text("OCR")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(LinearGradient(
                                colors: [Color(red: 0.68, green: 0.32, blue: 0.90), Color(red: 0.42, green: 0.28, blue: 0.86)],
                                startPoint: .top, endPoint: .bottom
                            ))
                    )
            }

            Spacer(minLength: 4)

            AppleTintedIconCircleButton(
                systemImage: "xmark",
                role: .neutral,
                diameter: 20,
                iconSize: 8.5,
                action: onDismiss
            )
            .help(isTurkish ? "Kapat" : "Dismiss")
        }
        .frame(width: heroWidth)
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }

    // MARK: - 2. CENTER: Screenshot Hero Stage
    private var heroStageView: some View {
        Button {
            observer.openInPreview(for: item)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.black.opacity(0.40))
                    .frame(width: heroWidth, height: heroHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Color.white.opacity(isHoveringHero ? 0.35 : 0.16), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.45), radius: 6, x: 0, y: 3)

                Image(nsImage: item.thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: heroWidth - 2, maxHeight: heroHeight - 2)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                if isHoveringHero {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(0.35))
                        .frame(maxWidth: heroWidth - 2, maxHeight: heroHeight - 2)

                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .bold))
                        Text(isTurkish ? "Önizle" : "Preview")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(0.65))
                            .overlay(Capsule().stroke(Color.white.opacity(0.30), lineWidth: 0.8))
                    )
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { isHoveringHero = $0 }
        .help(isTurkish ? "Önizlemede Aç" : "Open in Preview")
    }

    // MARK: - 3. BOTTOM: Dairesel Aksiyon Butonları Dock
    private var actionButtonsDock: some View {
        HStack(spacing: 9) {
            copyButton
            ocrButton
            airDropButton
            whatsAppButton
            shareButton
        }
        .padding(.top, 2)
        .padding(.bottom, 2)
    }

    // 1. Copy Only Button (Sadece Kopyala)
    private var copyButton: some View {
        AppleTintedIconCircleButton(
            systemImage: isCopied ? "checkmark" : "doc.on.doc.fill",
            role: isCopied ? .success : .neutral,
            diameter: 38,
            iconSize: 15
        ) {
            guard !isCopied else { return }
            observer.copyToClipboard(for: item)
            withAnimation(.spring(response: 0.28, dampingFraction: 0.70)) {
                isCopied = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                onDismiss()
            }
        }
        .help(isTurkish ? "Panoya Kopyala (Sadece Kopyala)" : "Copy to Clipboard")
    }

    // 1b. OCR Text Copy Button (Metni Kopyala)
    private var ocrButton: some View {
        AppleTintedIconCircleButton(
            systemImage: isOCRDone ? "checkmark" : "text.viewfinder",
            role: isOCRDone ? .success : .custom(ocrPurple),
            diameter: 38,
            iconSize: 15
        ) {
            guard !isOCRDone else { return }
            Task {
                let recognized = await VisionOCRService.shared.recognizeText(fromFileURL: item.fileURL, fallbackImage: item.thumbnail)
                await MainActor.run {
                    if let text = recognized, !text.isEmpty {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.70)) {
                            isOCRDone = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.60) {
                            onDismiss()
                        }
                    } else {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
                    }
                }
            }
        }
        .help(isTurkish ? "Metni Kopyala (OCR)" : "Copy Text (OCR)")
    }

    // 2. AirDrop Button
    private var airDropButton: some View {
        AppleTintedCustomCircleButton(
            role: .custom(appleBlue),
            diameter: 38
        ) {
            AirDropIconView(color: appleBlue)
        } action: {
            observer.shareViaAirDrop(for: item)
            onDismiss()
        }
        .help(isTurkish ? "AirDrop ile Paylaş" : "Share via AirDrop")
    }

    // 3. WhatsApp Button
    private var whatsAppButton: some View {
        AppleTintedCustomCircleButton(
            role: .custom(whatsAppGreen),
            diameter: 38
        ) {
            WhatsAppIconView(color: whatsAppGreen)
        } action: {
            observer.shareViaWhatsApp(for: item)
            onDismiss()
        }
        .help(isTurkish ? "WhatsApp ile Paylaş" : "Share via WhatsApp")
    }

    // 4. Universal Share Button
    private var shareButton: some View {
        AppleTintedCustomCircleButton(
            role: .neutral,
            diameter: 38
        ) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(AppleTintedCapsuleRole.neutral.foregroundColor)
                .offset(y: -1)
        } action: {
            observer.openUniversalSharePicker(
                for: item,
                relativeTo: shareButtonView,
                notchBottomY: notchBottomY
            ) {
                onDismiss()
            }
        }
        .background(NSViewAccessor { shareButtonView = $0 })
        .help(isTurkish ? "Diğer Paylaşım Seçenekleri…" : "More Share Options…")
    }
}

// MARK: - AirDrop Official Icon View

struct AirDropIconView: View {
    var color: Color = .white

    private static let officialSidebarIcon: NSImage? = {
        let path = "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/SidebarAirDrop.icns"
        guard FileManager.default.fileExists(atPath: path),
              let img = NSImage(contentsOfFile: path) else {
            return nil
        }
        img.isTemplate = true
        return img
    }()

    var body: some View {
        if let icon = Self.officialSidebarIcon {
            Image(nsImage: icon)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(color)
                .frame(width: 22, height: 22)
        } else {
            // Elegant Vector Radar Wave Fallback
            AirDropRadarFallback(color: color)
                .frame(width: 22, height: 22)
        }
    }
}

/// Fallback radar wave drawing if system icns is ever unreachable
struct AirDropRadarFallback: View {
    var color: Color = .white

    var body: some View {
        ZStack {
            Circle()
                .fill(color)
                .frame(width: 4, height: 4)

            ForEach([7.0, 11.0, 15.0], id: \.self) { r in
                Circle()
                    .stroke(color, lineWidth: 1.6)
                    .frame(width: r * 2, height: r * 2)
                    .mask(
                        HStack {
                            Rectangle()
                            Spacer()
                            Rectangle()
                        }
                    )
            }
        }
    }
}

// MARK: - WhatsApp Minimalist Line Icon View

struct WhatsAppIconView: View {
    var color: Color = .white

    var body: some View {
        ZStack {
            // Speech bubble outline
            WhatsAppBubbleOutline()
                .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                .frame(width: 20, height: 20)

            // Phone handset — diagonal upright angle matching official WhatsApp logo
            Image(systemName: "phone.fill")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundColor(color)
                .rotationEffect(.degrees(10))
                .offset(x: 0.2, y: -0.2)
        }
        .frame(width: 22, height: 22)
    }
}

/// Precise vector path for WhatsApp speech bubble with pointer tail at bottom-left
struct WhatsAppBubbleOutline: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.44

        // Draw circular arc leaving a clean gap at bottom-left (between 120° and 154°)
        // In SwiftUI macOS coordinates: 0° is 3 o'clock, 90° is 6 o'clock, 180° is 9 o'clock.
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(120),
            endAngle: .degrees(154),
            clockwise: true
        )

        // Triangular speech tail pointing to bottom-left
        let tailTip = CGPoint(x: rect.minX + 1.2, y: rect.maxY - 1.2)
        let tailEnd = CGPoint(
            x: center.x + radius * cos(CGFloat(120.0 * .pi / 180.0)),
            y: center.y + radius * sin(CGFloat(120.0 * .pi / 180.0))
        )

        path.addLine(to: tailTip)
        path.addLine(to: tailEnd)
        path.closeSubpath()

        return path
    }
}

// MARK: - NSView Accessor Helper

private struct NSViewAccessor: NSViewRepresentable {
    let onView: (NSView) -> Void

    final class Coordinator {
        weak var lastReportedView: NSView?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.lastReportedView = view
        DispatchQueue.main.async {
            self.onView(view)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard context.coordinator.lastReportedView !== nsView else { return }
        context.coordinator.lastReportedView = nsView
        DispatchQueue.main.async {
            self.onView(nsView)
        }
    }
}

// MARK: - Vision OCR Service (Apple Vision Text Recognition)

final class VisionOCRService {

    static let shared = VisionOCRService()
    private let ocrQueue = DispatchQueue(label: "com.nutreon.dynamicnotch.visionocr", qos: .userInitiated)
    private init() {}

    /// Extracts recognized text from a full-resolution screenshot file URL, falling back to an image.
    func recognizeText(fromFileURL url: URL, fallbackImage: NSImage) async -> String? {
        await withCheckedContinuation { continuation in
            ocrQueue.async {
                if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                   let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                    continuation.resume(returning: Self.performOCR(on: cgImage))
                    return
                }
                if let fallbackCG = fallbackImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    continuation.resume(returning: Self.performOCR(on: fallbackCG))
                    return
                }
                continuation.resume(returning: nil)
            }
        }
    }

    /// Extracts recognized text from an NSImage using Apple's Vision framework.
    func recognizeText(from image: NSImage) async -> String? {
        let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        let tiffData = cgImage == nil ? image.tiffRepresentation : nil

        return await withCheckedContinuation { continuation in
            ocrQueue.async {
                if let cgImage {
                    continuation.resume(returning: Self.performOCR(on: cgImage))
                    return
                }
                if let tiffData, let ciImage = CIImage(data: tiffData) {
                    continuation.resume(returning: Self.performOCR(onCIImage: ciImage))
                    return
                }
                continuation.resume(returning: nil)
            }
        }
    }

    private static func performOCR(on cgImage: CGImage) -> String? {
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        return performOCR(with: handler)
    }

    private static func performOCR(onCIImage ciImage: CIImage) -> String? {
        let handler = VNImageRequestHandler(ciImage: ciImage, options: [:])
        return performOCR(with: handler)
    }

    private static func performOCR(with handler: VNImageRequestHandler) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["tr-TR", "en-US", "de-DE", "fr-FR", "es-ES"]

        do {
            try handler.perform([request])
            guard let observations = request.results else { return nil }
            let textLines = observations.compactMap { $0.topCandidates(1).first?.string }
            let fullText = textLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            return fullText.isEmpty ? nil : fullText
        } catch {
            return nil
        }
    }
}

