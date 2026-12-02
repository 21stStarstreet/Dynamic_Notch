// TimerSoundPlayer.swift
// DynamicNotch / Features / Timer / Services
//
// Manages alarm acoustics and audio playback when a countdown timer reaches 00:00.
// Plays looped AVAudioPlayer using Apple system ringtones, with NSSound fallback.

import AVFoundation
import AppKit
import Foundation

@MainActor
protocol TimerSoundPlaying: AnyObject {
    var isPlaying: Bool { get }
    func play(sound: TimerSound, isSoundEnabled: Bool, loop: Bool)
    func stop()
}

extension TimerSoundPlaying {
    func play(sound: TimerSound, isSoundEnabled: Bool = true, loop: Bool = true) {
        play(sound: sound, isSoundEnabled: isSoundEnabled, loop: loop)
    }
}

@MainActor
final class TimerSoundPlayer: NSObject, AVAudioPlayerDelegate, TimerSoundPlaying {
    static let shared = TimerSoundPlayer()

    private static let maxLoopDuration: TimeInterval = 60.0

    private var audioPlayer: AVAudioPlayer?
    private var nsSound: NSSound?
    private var autoStopWorkItem: DispatchWorkItem?
    private var playGeneration: UInt64 = 0

    override init() {
        super.init()
    }

    func play(sound: TimerSound, isSoundEnabled: Bool = true, loop: Bool = true) {
        stop()
        guard isSoundEnabled else { return }

        let generation = playGeneration

        if let fileURL = sound.fileURL {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                do {
                    let player = try AVAudioPlayer(contentsOf: fileURL)
                    player.prepareToPlay()
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            guard let self, self.playGeneration == generation else { return }
                            player.delegate = self
                            player.numberOfLoops = loop ? -1 : 0
                            player.play()
                            self.audioPlayer = player
                            self.scheduleAutoStopIfNeeded(loop: loop)
                        }
                    }
                } catch {
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            self?.playFallbackNSSound(sound: sound, loop: loop, generation: generation)
                        }
                    }
                }
            }
            return
        }

        playFallbackNSSound(sound: sound, loop: loop, generation: generation)
    }

    func stop() {
        playGeneration &+= 1
        autoStopWorkItem?.cancel()
        autoStopWorkItem = nil

        if let audioPlayer {
            audioPlayer.stop()
            self.audioPlayer = nil
        }
        if let nsSound {
            nsSound.stop()
            self.nsSound = nil
        }
    }

    var isPlaying: Bool {
        (audioPlayer?.isPlaying ?? false) || (nsSound?.isPlaying ?? false)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if self.audioPlayer === player {
                self.autoStopWorkItem?.cancel()
                self.autoStopWorkItem = nil
                self.audioPlayer = nil
            }
        }
    }

    private func playFallbackNSSound(sound: TimerSound, loop: Bool, generation: UInt64) {
        guard playGeneration == generation else { return }
        let fallbackName = (sound == .ping) ? "Ping" : "Glass"
        if let soundObj = NSSound(named: fallbackName) {
            soundObj.loops = loop
            soundObj.play()
            self.nsSound = soundObj
            scheduleAutoStopIfNeeded(loop: loop)
        }
    }

    private func scheduleAutoStopIfNeeded(loop: Bool) {
        autoStopWorkItem?.cancel()
        autoStopWorkItem = nil
        guard loop else { return }

        let generation = playGeneration
        let workItem = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.playGeneration == generation else { return }
                self.stop()
            }
        }
        autoStopWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.maxLoopDuration, execute: workItem)
    }
}
