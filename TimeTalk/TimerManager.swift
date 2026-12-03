//
//  TimerManager.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 15/02/25.
//

import Foundation
import AVFoundation
import UIKit

class TimerManager: ObservableObject {

    // MARK: - Published State

    @Published var minutes: Int = 0
    @Published var seconds: Int = 0
    @Published var isTimerRunning: Bool = false

    // MARK: - Private

    private var timer: DispatchSourceTimer?
    private let speechSynthesizer = AVSpeechSynthesizer()

    // Silent audio engine — keeps AVAudioSession alive in background
    private let audioEngine = AVAudioEngine()
    private let silentNode = AVAudioPlayerNode()
    private var audioEngineReady = false

    // MARK: - Public Interface

    func startTimer() {
        guard !isTimerRunning else { return }
        isTimerRunning = true
        UIApplication.shared.isIdleTimerDisabled = true
        startKeepAlive()

        timer = DispatchSource.makeTimerSource(queue: .main)
        timer?.schedule(deadline: .now(), repeating: 1)
        timer?.setEventHandler { [weak self] in
            guard let self else { return }
            self.updateTime(totalSeconds: self.minutes * 60 + self.seconds + 1)
        }
        timer?.resume()
    }

    func pauseTimer() {
        isTimerRunning = false
        timer?.cancel()
        timer = nil
        UIApplication.shared.isIdleTimerDisabled = false
        stopKeepAlive()
    }

    func resetTimer() {
        pauseTimer()
        minutes = 0
        seconds = 0
    }

    // MARK: - Time Logic

    private func updateTime(totalSeconds: Int) {
        minutes = totalSeconds / 60
        seconds = totalSeconds % 60

        if totalSeconds > 0, totalSeconds % 30 == 0, totalSeconds <= 3600 {
            speakTime()
        }
        if totalSeconds >= 3600 {
            pauseTimer()
        }
    }

    private func speakTime() {
        guard !speechSynthesizer.isSpeaking else { return }
        var text = ""
        if minutes > 0 { text += "\(minutes) minute\(minutes == 1 ? "" : "s")" }
        if seconds == 30 { text += " and thirty seconds" }
        guard !text.isEmpty else { return }
        speechSynthesizer.speak(AVSpeechUtterance(string: text))
    }

    // MARK: - Keep-Alive (silent audio loop)

    private func startKeepAlive() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) else { return }

        if !audioEngineReady {
            audioEngine.attach(silentNode)
            audioEngine.connect(silentNode, to: audioEngine.mainMixerNode, format: format)
            audioEngineReady = true
        }

        let frameCount: AVAudioFrameCount = 44100
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount   // zero-filled = silence

        silentNode.scheduleBuffer(buffer, at: nil, options: .loops)
        do {
            if !audioEngine.isRunning { try audioEngine.start() }
            silentNode.play()
        } catch {
            print("TimerManager keep-alive error: \(error)")
        }
    }

    private func stopKeepAlive() {
        silentNode.stop()
        audioEngine.stop()
    }
}
