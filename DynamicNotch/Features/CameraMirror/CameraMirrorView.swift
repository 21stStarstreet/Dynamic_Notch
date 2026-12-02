// CameraMirrorView.swift
// DynamicNotch / Features / CameraMirror

import SwiftUI
import AppKit
import AVFoundation

final class CameraVideoNSView: NSView {
    var previewLayer: AVCaptureVideoPreviewLayer?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
    }

    override func layout() {
        super.layout()
        if let previewLayer = previewLayer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            previewLayer.frame = bounds
            CATransaction.commit()
        }
    }
}

struct CameraPreviewLayerView: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> CameraVideoNSView {
        let view = CameraVideoNSView()
        view.wantsLayer = true

        let previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        if let connection = previewLayer.connection {
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
            connection.isEnabled = true
        }

        view.layer?.addSublayer(previewLayer)
        view.previewLayer = previewLayer
        return view
    }

    func updateNSView(_ nsView: CameraVideoNSView, context: Context) {
        if let previewLayer = nsView.previewLayer {
            if previewLayer.session != session {
                previewLayer.session = session
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            previewLayer.frame = nsView.bounds
            CATransaction.commit()

            if let connection = previewLayer.connection {
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = true
                }
                if !connection.isEnabled {
                    connection.isEnabled = true
                }
            }
        }
    }
}

struct CameraMirrorView: View {
    @ObservedObject private var cameraManager = CameraCaptureManager.shared
    @Environment(\.isNotchContentVisible) private var isNotchContentVisible
    let onDismiss: () -> Void

    @State private var pulseGreen = false

    private let contentWidth: CGFloat = 400.0
    private let videoHeight: CGFloat = 250.0
    private let cornerRadius: CGFloat = 16.0

    var body: some View {
        VStack(spacing: 10) {
            // Header bar (Apple Standard Modal Header - Perfectly aligned flush with video edges)
            HStack(alignment: .center) {
                // Left: Camera Icon Squircle + Title & Status
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.white.opacity(0.12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(Color.white.opacity(0.20), lineWidth: 0.5)
                            )
                        Image(systemName: "camera.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 24, height: 24)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text("Kamera Aynası")
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)

                            Circle()
                                .fill(Color(red: 0.20, green: 0.78, blue: 0.35))
                                .frame(width: 6, height: 6)
                                .scaleEffect(pulseGreen ? 1.25 : 0.85)
                                .animation(
                                    pulseGreen
                                        ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true)
                                        : .easeOut(duration: 0.15),
                                    value: pulseGreen
                                )
                        }

                        Text(cameraManager.permissionDenied ? "İzin Gerekli" : (cameraManager.isRunning ? "Canlı Önizleme" : "Kamera Başlatılıyor..."))
                            .font(.system(size: 9.5, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.50))
                    }
                }

                Spacer()

                // Right: Apple Modal Close Button (Aligned flush with right edge of video preview)
                NotchCloseButton {
                    cameraManager.stopSession()
                    onDismiss()
                }
            }
            .frame(width: contentWidth, height: 28)

            // Video Preview Frame (Concentric High-Def Mirror)
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.black.opacity(0.70))

                if cameraManager.permissionDenied {
                    VStack(spacing: 8) {
                        Image(systemName: "video.slash.fill")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundColor(.white.opacity(0.50))

                        Text("Kamera İzni Gerekli")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)

                        Text("Kamera aynasını kullanabilmek için Sistem Ayarları'ndan izin verin.")
                            .font(.system(size: 10, weight: .regular))
                            .foregroundColor(.white.opacity(0.65))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)

                        AppleTintedCapsuleButton(
                            title: "Ayarları Aç",
                            systemImage: "gearshape.fill",
                            role: .primary,
                            size: .standard,
                            fillsWidth: false
                        ) {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                    .padding(16)
                } else if cameraManager.isRunning {
                    CameraPreviewLayerView(session: cameraManager.session)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                } else {
                    VStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.85)
                            .progressViewStyle(CircularProgressViewStyle(tint: .white.opacity(0.85)))

                        Text("Kamera Başlatılıyor...")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.65))
                    }
                }
            }
            .frame(width: contentWidth, height: videoHeight)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 0.5)
            )
        }
        .frame(width: contentWidth)
        .onAppear {
            if isNotchContentVisible {
                pulseGreen = true
            }
            cameraManager.checkPermissionAndStart()
        }
        .onChange(of: isNotchContentVisible) { _, visible in
            pulseGreen = visible
        }
        .onDisappear {
            pulseGreen = false
            cameraManager.stopSession()
        }
    }
}
