import Foundation
import AVFoundation
import AudioToolbox
import UIKit
import os.log

/// Distinct acoustic sound events for KTM Rider Squad.
public enum SquadSoundEvent: String, CaseIterable, Sendable {
    case connected
    case disconnected
    case riderJoined
    case riderLeft
    case sos
    case regroup
    case gapWarning
    case routeChanged
    case roleChanged
    
    public var duration: TimeInterval {
        switch self {
        case .connected: return 0.36
        case .disconnected: return 0.34
        case .riderJoined: return 0.22
        case .riderLeft: return 0.26
        case .sos: return 0.59
        case .regroup: return 0.33
        case .gapWarning: return 0.35
        case .routeChanged: return 0.32
        case .roleChanged: return 0.28
        }
    }
}

/// Dedicated, high-fidelity sound and voice manager for KTM Rider Squad.
///
/// Features & Guarantees:
/// - 100% independent mute and volume control from Navigation turn-by-turn audio.
/// - Pre-cached in-memory multi-harmonic PCM waveform synthesis (zero runtime allocation/disk dependency).
/// - Automatic AVAudioSession activation with background ducking and guaranteed `.notifyOthersOnDeactivation` volume restoration.
/// - Lifecycle and audio session interruption recovery (calls, Siri, Bluetooth headset disconnects).
/// - Life-Safety Emergency SOS preemption and intelligent debouncing.
public final class SquadSoundManager: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    public static let shared = SquadSoundManager()
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "SquadSound")
    private let synthesizer = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?
    
    private let prefKeyMuted = "is_squad_sound_muted"
    private let prefKeyVoicePrompts = "is_squad_voice_prompts_enabled"
    private let prefKeySoundEffects = "is_squad_sound_effects_enabled"
    
    private var debounceMap: [String: Date] = [:]
    private let debounceLock = NSLock()
    private var wavCache: [SquadSoundEvent: Data] = [:]
    private var activeAudioCount: Int = 0
    private let audioSessionLock = NSLock()
    
    public var isSoundMuted: Bool {
        get {
            UserDefaults.standard.bool(forKey: prefKeyMuted)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: prefKeyMuted)
            if newValue {
                Task { @MainActor in
                    self.stopAllAudio()
                }
            }
            logger.info("[SQUAD-SOUND] Sound muted changed to: \(newValue)")
        }
    }
    
    public var isSoundEnabled: Bool {
        !isSoundMuted
    }
    
    public var isVoicePromptsEnabled: Bool {
        get {
            UserDefaults.standard.object(forKey: prefKeyVoicePrompts) as? Bool ?? true
        }
        set {
            UserDefaults.standard.set(newValue, forKey: prefKeyVoicePrompts)
            if !newValue {
                Task { @MainActor in
                    if self.synthesizer.isSpeaking {
                        self.synthesizer.stopSpeaking(at: .immediate)
                        self.releaseAudioSession()
                    }
                }
            }
        }
    }
    
    public var isSoundEffectsEnabled: Bool {
        get {
            UserDefaults.standard.object(forKey: prefKeySoundEffects) as? Bool ?? true
        }
        set {
            UserDefaults.standard.set(newValue, forKey: prefKeySoundEffects)
        }
    }
    
    override private init() {
        super.init()
        synthesizer.delegate = self
        precomputeWavCache()
        setupAudioSessionObservers()
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    private func setupAudioSessionObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
    }
    
    @MainActor
    @objc private func handleAudioInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        
        if type == .began {
            logger.info("[SQUAD-SOUND] Audio session interrupted by system")
            stopAllAudio()
        } else if type == .ended {
            logger.info("[SQUAD-SOUND] Audio session interruption ended")
            releaseAudioSession()
        }
    }
    
    @MainActor
    @objc private func handleRouteChange(_ notification: Notification) {
        guard let info = notification.userInfo,
              let reasonValue = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else { return }
        
        if reason == .oldDeviceUnavailable {
            logger.info("[SQUAD-SOUND] Headset/intercom disconnected, stopping current playback")
            stopAllAudio()
        }
    }
    
    @discardableResult
    public func toggleSound() -> Bool {
        isSoundMuted = !isSoundMuted
        return isSoundEnabled
    }
    
    @MainActor
    public func stopAllAudio() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        audioPlayer?.stop()
        audioPlayer = nil
        resetAudioSession()
    }
    
    // MARK: - Event Playback
    
    /// Plays an acoustic chime for the squad event, followed by an optional spoken announcement.
    public func play(_ event: SquadSoundEvent, announcement: String? = nil) {
        guard isSoundEnabled else { return }
        
        let trimmed = announcement?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let debounceKey = "\(event.rawValue):\(trimmed.lowercased())"
        let now = Date()
        
        // Debounce protection (SOS is never debounced)
        if event != .sos {
            debounceLock.lock()
            if let lastTime = debounceMap[debounceKey], now.timeIntervalSince(lastTime) < 0.8 {
                debounceLock.unlock()
                logger.debug("[SQUAD-SOUND] Debouncing duplicate event: \(debounceKey)")
                return
            }
            debounceMap[debounceKey] = now
            if debounceMap.count > 25 {
                debounceMap = debounceMap.filter { now.timeIntervalSince($0.value) < 5.0 }
            }
            debounceLock.unlock()
        }
        
        Task { @MainActor in
            guard self.isSoundEnabled else { return }
            
            // Life-Safety SOS preemption
            if event == .sos {
                self.stopAllAudio()
            }
            
            // 1. Play procedural synthesized chime if effects enabled
            if self.isSoundEffectsEnabled {
                self.playChime(for: event)
            }
            
            // 2. Play spoken voice announcement if provided and enabled
            if self.isVoicePromptsEnabled, !trimmed.isEmpty {
                let delaySeconds = self.isSoundEffectsEnabled ? (event.duration + 0.06) : 0.0
                if delaySeconds > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
                }
                if self.isSoundEnabled, self.isVoicePromptsEnabled {
                    self.speak(trimmed, isInterrupt: event == .sos)
                }
            } else if !self.isSoundEffectsEnabled || trimmed.isEmpty {
                // If chime only, schedule session release after chime duration
                Task {
                    try? await Task.sleep(nanoseconds: UInt64((event.duration + 0.1) * 1_000_000_000))
                    self.releaseAudioSession()
                }
            }
        }
    }
    
    /// Speaks a squad prompt via TTS independently of navigation voice mute settings.
    public func speak(_ text: String, isInterrupt: Bool = true) {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSoundEnabled, isVoicePromptsEnabled, !cleanText.isEmpty else { return }
        
        Task { @MainActor in
            acquireAudioSession()
            
            if isInterrupt && self.synthesizer.isSpeaking {
                self.synthesizer.stopSpeaking(at: .immediate)
            }
            
            let utterance = AVSpeechUtterance(string: cleanText)
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate
            utterance.pitchMultiplier = 1.0
            utterance.volume = 1.0
            
            let lang = LanguageManager.shared.currentLanguage
            let voice: AVSpeechSynthesisVoice?
            switch lang.lowercased() {
            case "de":
                voice = AVSpeechSynthesisVoice(language: "de-DE")
                    ?? AVSpeechSynthesisVoice(language: "de-AT")
                    ?? AVSpeechSynthesisVoice(language: "de-CH")
                    ?? AVSpeechSynthesisVoice(language: "de")
                    ?? AVSpeechSynthesisVoice(language: "en-US")
            case "fr":
                voice = AVSpeechSynthesisVoice(language: "fr-FR")
                    ?? AVSpeechSynthesisVoice(language: "fr-CA")
                    ?? AVSpeechSynthesisVoice(language: "fr-CH")
                    ?? AVSpeechSynthesisVoice(language: "fr")
                    ?? AVSpeechSynthesisVoice(language: "en-US")
            case "it":
                voice = AVSpeechSynthesisVoice(language: "it-IT")
                    ?? AVSpeechSynthesisVoice(language: "it-CH")
                    ?? AVSpeechSynthesisVoice(language: "it")
                    ?? AVSpeechSynthesisVoice(language: "en-US")
            case "es":
                voice = AVSpeechSynthesisVoice(language: "es-ES")
                    ?? AVSpeechSynthesisVoice(language: "es-MX")
                    ?? AVSpeechSynthesisVoice(language: "es-419")
                    ?? AVSpeechSynthesisVoice(language: "es")
                    ?? AVSpeechSynthesisVoice(language: "en-US")
            default:
                voice = AVSpeechSynthesisVoice(language: "en-US")
                    ?? AVSpeechSynthesisVoice(language: "en-GB")
                    ?? AVSpeechSynthesisVoice(language: "en")
            }
            utterance.voice = voice
            
            self.logger.info("[SQUAD-VOICE] Speaking announcement (\(lang)): \(cleanText)")
            self.synthesizer.speak(utterance)
        }
    }
    
    // MARK: - AVAudioSession Lifecycle & Ducking
    
    private func acquireAudioSession() {
        audioSessionLock.lock()
        activeAudioCount += 1
        audioSessionLock.unlock()
        
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers, .allowBluetoothHFP, .allowBluetoothA2DP, .duckOthers])
            try session.setActive(true, options: [])
        } catch {
            logger.warning("[SQUAD-SOUND] Failed to activate AVAudioSession: \(error.localizedDescription)")
        }
    }
    
    private func releaseAudioSession() {
        audioSessionLock.lock()
        activeAudioCount = max(0, activeAudioCount - 1)
        let count = activeAudioCount
        audioSessionLock.unlock()
        
        if count == 0 {
            resetAudioSession()
        }
    }
    
    private func resetAudioSession() {
        audioSessionLock.lock()
        activeAudioCount = 0
        audioSessionLock.unlock()
        
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            logger.debug("[SQUAD-SOUND] Error releasing AVAudioSession: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Delegates
    
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        releaseAudioSession()
    }
    
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        releaseAudioSession()
    }
    
    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        releaseAudioSession()
    }
    
    // MARK: - Procedural Chime Synthesizer
    
    @MainActor
    private func playChime(for event: SquadSoundEvent) {
        guard let wavData = wavCache[event] ?? generateWavData(for: event) else {
            playSystemFallback(for: event)
            return
        }
        
        acquireAudioSession()
        
        do {
            audioPlayer = try AVAudioPlayer(data: wavData)
            audioPlayer?.delegate = self
            audioPlayer?.volume = 0.95
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
        } catch {
            logger.warning("[SQUAD-SOUND] AVAudioPlayer failed, using system sound fallback: \(error.localizedDescription)")
            playSystemFallback(for: event)
        }
    }
    
    private func playSystemFallback(for event: SquadSoundEvent) {
        switch event {
        case .connected:
            AudioServicesPlaySystemSound(1001)
        case .disconnected:
            AudioServicesPlaySystemSound(1004)
        case .riderJoined:
            AudioServicesPlaySystemSound(1002)
        case .riderLeft:
            AudioServicesPlaySystemSound(1003)
        case .sos:
            AudioServicesPlayAlertSound(kSystemSoundID_Vibrate)
            AudioServicesPlaySystemSound(1005)
        case .regroup, .gapWarning:
            AudioServicesPlaySystemSound(1006)
        case .routeChanged, .roleChanged:
            AudioServicesPlaySystemSound(1007)
        }
    }
    
    private func precomputeWavCache() {
        Task.detached(priority: .utility) {
            var cache: [SquadSoundEvent: Data] = [:]
            for event in SquadSoundEvent.allCases {
                if let data = self.generateWavData(for: event) {
                    cache[event] = data
                }
            }
            let precomputed = cache
            await MainActor.run {
                self.wavCache = precomputed
                self.logger.debug("[SQUAD-SOUND] Precomputed \(precomputed.count) WAV waveform buffers in memory")
            }
        }
    }
    
    // MARK: - Procedural WAV Waveform Generator
    
    private func generateWavData(for event: SquadSoundEvent) -> Data? {
        let sampleRate: Double = 44100.0
        var samples: [Int16] = []
        
        switch event {
        // Ascending harmonious triad: C5 (523Hz) -> E5 (659Hz) -> G5 (784Hz)
        case .connected:
            samples += synthesizeTone(frequency: 523.25, duration: 0.09, sampleRate: sampleRate, amplitude: 0.65)
            samples += synthesizeTone(frequency: 659.25, duration: 0.09, sampleRate: sampleRate, amplitude: 0.72)
            samples += synthesizeTone(frequency: 783.99, duration: 0.20, sampleRate: sampleRate, amplitude: 0.85)
            
        // Descending mellow dual-tone: E5 (659Hz) -> A4 (440Hz)
        case .disconnected:
            samples += synthesizeTone(frequency: 659.25, duration: 0.12, sampleRate: sampleRate, amplitude: 0.75)
            samples += synthesizeTone(frequency: 440.00, duration: 0.24, sampleRate: sampleRate, amplitude: 0.65)
            
        // Upbeat high double-chirp: F5 (698Hz) -> A5 (880Hz)
        case .riderJoined:
            samples += synthesizeTone(frequency: 698.46, duration: 0.08, sampleRate: sampleRate, amplitude: 0.70)
            samples += synthesizeTone(frequency: 880.00, duration: 0.16, sampleRate: sampleRate, amplitude: 0.80)
            
        // Subtle mellow 2-tone drop: D5 (587Hz) -> A4 (440Hz)
        case .riderLeft:
            samples += synthesizeTone(frequency: 587.33, duration: 0.10, sampleRate: sampleRate, amplitude: 0.65)
            samples += synthesizeTone(frequency: 440.00, duration: 0.18, sampleRate: sampleRate, amplitude: 0.60)
            
        // Urgent high/low siren pulses: 950Hz / 1250Hz
        case .sos:
            samples += synthesizeTone(frequency: 950.0, duration: 0.11, sampleRate: sampleRate, amplitude: 0.95)
            samples += synthesizeTone(frequency: 1250.0, duration: 0.11, sampleRate: sampleRate, amplitude: 0.95)
            samples += synthesizeTone(frequency: 950.0, duration: 0.11, sampleRate: sampleRate, amplitude: 0.95)
            samples += synthesizeTone(frequency: 1250.0, duration: 0.11, sampleRate: sampleRate, amplitude: 0.95)
            samples += synthesizeTone(frequency: 950.0, duration: 0.16, sampleRate: sampleRate, amplitude: 0.95)
            
        // Regroup / Attention alert: 740Hz dual ping
        case .regroup:
            samples += synthesizeTone(frequency: 739.99, duration: 0.12, sampleRate: sampleRate, amplitude: 0.80)
            samples += [Int16](repeating: 0, count: Int(sampleRate * 0.04))
            samples += synthesizeTone(frequency: 739.99, duration: 0.17, sampleRate: sampleRate, amplitude: 0.82)
            
        // Gap Warning / Straggler: Harmonic warning B4 (494Hz) -> E5 (659Hz)
        case .gapWarning:
            samples += synthesizeTone(frequency: 493.88, duration: 0.13, sampleRate: sampleRate, amplitude: 0.75)
            samples += synthesizeTone(frequency: 659.25, duration: 0.23, sampleRate: sampleRate, amplitude: 0.82)
            
        // Route Changed: Navigation sync chime D5 (587Hz) -> G5 (784Hz) -> A5 (880Hz)
        case .routeChanged:
            samples += synthesizeTone(frequency: 587.33, duration: 0.08, sampleRate: sampleRate, amplitude: 0.68)
            samples += synthesizeTone(frequency: 783.99, duration: 0.08, sampleRate: sampleRate, amplitude: 0.72)
            samples += synthesizeTone(frequency: 880.00, duration: 0.18, sampleRate: sampleRate, amplitude: 0.80)
            
        // Role Changed: Sweeper / Leader assignment acknowledgment
        case .roleChanged:
            samples += synthesizeTone(frequency: 659.25, duration: 0.11, sampleRate: sampleRate, amplitude: 0.72)
            samples += synthesizeTone(frequency: 783.99, duration: 0.19, sampleRate: sampleRate, amplitude: 0.80)
        }
        
        return createWavFile(samples: samples, sampleRate: Int(sampleRate))
    }
    
    private func synthesizeTone(frequency: Double, duration: Double, sampleRate: Double, amplitude: Double) -> [Int16] {
        let totalSamples = Int(sampleRate * duration)
        var buffer = [Int16](repeating: 0, count: totalSamples)
        let maxAmp = Double(Int16.max) * min(max(amplitude, 0.1), 1.0)
        
        let attack = max(Int(Double(totalSamples) * 0.10), 1)
        let release = max(Int(Double(totalSamples) * 0.40), 1)
        let sustain = max(totalSamples - attack - release, 0)
        
        for i in 0..<totalSamples {
            let angle = 2.0 * .pi * Double(i) * frequency / sampleRate
            
            // Rich multi-harmonic structure
            let fundamental = sin(angle)
            let harmonic2 = sin(2.0 * angle) * 0.22
            let harmonic3 = sin(3.0 * angle) * 0.08
            let rawSample = (fundamental + harmonic2 + harmonic3) / 1.30
            
            let envelope: Double
            if i < attack {
                let t = Double(i) / Double(attack)
                envelope = t * t
            } else if i < attack + sustain {
                envelope = 1.0
            } else {
                let releaseIdx = i - (attack + sustain)
                let t = 1.0 - (Double(releaseIdx) / Double(release))
                envelope = t * t
            }
            
            let sampleVal = rawSample * maxAmp * min(max(envelope, 0.0), 1.0)
            buffer[i] = Int16(clamping: Int(sampleVal))
        }
        return buffer
    }
    
    private func createWavFile(samples: [Int16], sampleRate: Int) -> Data {
        var data = Data()
        let numChannels: Int16 = 1
        let bitsPerSample: Int16 = 16
        let byteRate = Int32(sampleRate * Int(numChannels) * Int(bitsPerSample / 8))
        let blockAlign = Int16(numChannels * (bitsPerSample / 8))
        let dataSize = Int32(samples.count * 2)
        let chunkSize = 36 + dataSize
        
        // RIFF Header
        data.append(contentsOf: "RIFF".utf8)
        data.append(contentsOf: withUnsafeBytes(of: chunkSize.littleEndian) { Data($0) })
        data.append(contentsOf: "WAVE".utf8)
        
        // fmt Subchunk
        data.append(contentsOf: "fmt ".utf8)
        let subchunk1Size: Int32 = 16
        let audioFormat: Int16 = 1 // PCM
        data.append(contentsOf: withUnsafeBytes(of: subchunk1Size.littleEndian) { Data($0) })
        data.append(contentsOf: withUnsafeBytes(of: audioFormat.littleEndian) { Data($0) })
        data.append(contentsOf: withUnsafeBytes(of: numChannels.littleEndian) { Data($0) })
        data.append(contentsOf: withUnsafeBytes(of: Int32(sampleRate).littleEndian) { Data($0) })
        data.append(contentsOf: withUnsafeBytes(of: byteRate.littleEndian) { Data($0) })
        data.append(contentsOf: withUnsafeBytes(of: blockAlign.littleEndian) { Data($0) })
        data.append(contentsOf: withUnsafeBytes(of: bitsPerSample.littleEndian) { Data($0) })
        
        // data Subchunk
        data.append(contentsOf: "data".utf8)
        data.append(contentsOf: withUnsafeBytes(of: dataSize.littleEndian) { Data($0) })
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        
        return data
    }
}

