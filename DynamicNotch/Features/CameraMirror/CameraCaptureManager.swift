// CameraCaptureManager.swift
// DynamicNotch / Features / CameraMirror

import Foundation
import AVFoundation
import Combine

// MARK: - Camera Mirror (AVFoundation Live Preview HUD)

final class CameraCaptureManager: NSObject, ObservableObject {
    static let shared = CameraCaptureManager()
    private(set) static var hasInitialized: Bool = false

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.dynamicnotch.cameraSessionQueue", qos: .userInitiated)
    private var currentInput: AVCaptureDeviceInput?
    private let maxRuntimeErrorRetries = 3
    private var runtimeErrorRetryCount = 0
    private var runtimeErrorRetryWorkItem: DispatchWorkItem?

    @Published var isRunning = false
    @Published var hasPermission = false
    @Published var permissionDenied = false
    @Published var sessionRunID = UUID()

    override init() {
        super.init()
        Self.hasInitialized = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionRuntimeError(_:)),
            name: .AVCaptureSessionRuntimeError,
            object: session
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionWasInterrupted(_:)),
            name: .AVCaptureSessionWasInterrupted,
            object: session
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionInterruptionEnded(_:)),
            name: .AVCaptureSessionInterruptionEnded,
            object: session
        )
    }

    deinit {
        runtimeErrorRetryWorkItem?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    private func logDebug(_ message: @autoclosure () -> String) {
        #if DEBUG
        print(message())
        #endif
    }

    @objc private func sessionRuntimeError(_ notification: Notification) {
        if let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError {
            logDebug("[CameraCaptureManager] Capture session runtime error: \(error.localizedDescription)")
        }
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            self.runtimeErrorRetryWorkItem?.cancel()
            self.runtimeErrorRetryWorkItem = nil

            guard self.runtimeErrorRetryCount < self.maxRuntimeErrorRetries else {
                self.logDebug("[CameraCaptureManager] Max runtime error retries (\(self.maxRuntimeErrorRetries)) reached; stopping restart attempts")
                DispatchQueue.main.async {
                    self.isRunning = false
                }
                return
            }

            self.runtimeErrorRetryCount += 1
            let delays: [TimeInterval] = [0.5, 1.5, 3.0]
            let delay = delays[min(self.runtimeErrorRetryCount - 1, delays.count - 1)]

            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                self.runtimeErrorRetryWorkItem = nil
                self.startSession()
            }
            self.runtimeErrorRetryWorkItem = work
            self.sessionQueue.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }

    @objc private func sessionWasInterrupted(_ notification: Notification) {
        logDebug("[CameraCaptureManager] Camera session was interrupted")
    }

    @objc private func sessionInterruptionEnded(_ notification: Notification) {
        logDebug("[CameraCaptureManager] Camera session interruption ended")
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            if self.session.isRunning {
                self.runtimeErrorRetryCount = 0
            }
            DispatchQueue.main.async {
                self.isRunning = self.session.isRunning
            }
        }
    }

    func checkPermissionAndStart() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            DispatchQueue.main.async {
                self.hasPermission = true
                self.permissionDenied = false
            }
            startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.hasPermission = granted
                    self?.permissionDenied = !granted
                    if granted {
                        self?.startSession()
                    }
                }
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                self.hasPermission = false
                self.permissionDenied = true
                self.isRunning = false
            }
        @unknown default:
            DispatchQueue.main.async {
                self.permissionDenied = true
                self.isRunning = false
            }
        }
    }

    func startSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            self.runtimeErrorRetryWorkItem?.cancel()
            self.runtimeErrorRetryWorkItem = nil

            self.session.beginConfiguration()
            if self.session.canSetSessionPreset(.high) {
                self.session.sessionPreset = .high
            } else {
                self.session.sessionPreset = .medium
            }

            // Always tear down existing inputs before establishing a fresh hardware stream on macOS
            for input in self.session.inputs {
                self.session.removeInput(input)
            }
            self.currentInput = nil

            let deviceTypes: [AVCaptureDevice.DeviceType]
            if #available(macOS 14.0, *) {
                deviceTypes = [.builtInWideAngleCamera, .continuityCamera, .external]
            } else {
                deviceTypes = [.builtInWideAngleCamera, .externalUnknown]
            }

            let discoverySession = AVCaptureDevice.DiscoverySession(
                deviceTypes: deviceTypes,
                mediaType: .video,
                position: .unspecified
            )

            let device = discoverySession.devices.first(where: { $0.position == .front })
                ?? discoverySession.devices.first(where: { $0.deviceType == .builtInWideAngleCamera })
                ?? discoverySession.devices.first
                ?? AVCaptureDevice.default(for: .video)

            if let device = device {
                do {
                    let input = try AVCaptureDeviceInput(device: device)
                    if self.session.canAddInput(input) {
                        self.session.addInput(input)
                        self.currentInput = input
                    }
                } catch {
                    self.logDebug("[CameraCaptureManager] Unable to add video input: \(error)")
                }
            }

            self.session.commitConfiguration()

            if !self.session.isRunning {
                self.session.startRunning()
            }

            let running = self.session.isRunning
            if running {
                self.runtimeErrorRetryCount = 0
            }
            DispatchQueue.main.async {
                self.sessionRunID = UUID()
                self.isRunning = running
            }
        }
    }

    func stopSession() {
        DispatchQueue.main.async {
            self.isRunning = false
        }

        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            self.runtimeErrorRetryWorkItem?.cancel()
            self.runtimeErrorRetryWorkItem = nil
            self.runtimeErrorRetryCount = 0

            if self.session.isRunning {
                self.session.stopRunning()
            }

            self.session.beginConfiguration()
            for input in self.session.inputs {
                self.session.removeInput(input)
            }
            self.currentInput = nil
            self.session.commitConfiguration()

            DispatchQueue.main.async {
                self.isRunning = false
            }
        }
    }
}
