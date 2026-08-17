import Foundation
import AVFoundation
import os.log

/// Voice guidance synthesizer for streaming spoken navigation instructions over
/// motorcycle Bluetooth helmet intercoms (Sena, Cardo, AirPods, etc.) and speakers.
final class VoiceGuidanceManager: NSObject, @unchecked Sendable {
    static let shared = VoiceGuidanceManager()
    
    private let synthesizer = AVSpeechSynthesizer()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "VoiceGuidance")
    
    private var lastSpokenText: String = ""
    private var lastSpokenTime: Date = .distantPast
    
    override private init() {
        super.init()
        synthesizer.delegate = self
        configureAudioSession()
    }
    
    /// Configures audio session for Bluetooth headset streaming & mixing with music
    func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers, .allowBluetooth, .allowBluetoothA2DP])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            logger.error("[VOICE] Failed to configure AVAudioSession: \(error.localizedDescription)")
        }
    }
    
    /// Speaks navigation prompt if enabled and not duplicate
    func speak(instruction: String, distanceMeters: Int, isArrival: Bool = false) {
        let isEnabled = UserDefaults.standard.object(forKey: "voice_guidance_enabled") as? Bool ?? true
        guard isEnabled else { return }
        
        let now = Date()
        let cleanText: String
        
        if isArrival {
            cleanText = "You have arrived at your destination."
        } else if distanceMeters <= 25 {
            cleanText = "\(instruction) now."
        } else if distanceMeters <= 100 {
            cleanText = "In \(distanceMeters) meters, \(instruction)."
        } else if distanceMeters <= 350 {
            cleanText = "In \(distanceMeters) meters, \(instruction)."
        } else {
            cleanText = "In \(formatDistanceForVoice(distanceMeters)), \(instruction)."
        }
        
        // Prevent duplicate announcements within 6 seconds unless instruction changed
        if cleanText == lastSpokenText && now.timeIntervalSince(lastSpokenTime) < 6.0 {
            return
        }
        
        lastSpokenText = cleanText
        lastSpokenTime = now
        
        Task { @MainActor in
            if self.synthesizer.isSpeaking {
                self.synthesizer.stopSpeaking(at: .immediate)
            }
            
            let utterance = AVSpeechUtterance(string: cleanText)
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate
            utterance.pitchMultiplier = 1.0
            utterance.volume = 1.0
            
            let languageCode = Locale.current.language.languageCode?.identifier ?? "en"
            let countryCode = Locale.current.region?.identifier ?? "US"
            utterance.voice = AVSpeechSynthesisVoice(language: "\(languageCode)-\(countryCode)") ?? AVSpeechSynthesisVoice(language: "en-US")
            
            self.logger.info("[VOICE] Speaking prompt: \(cleanText)")
            self.synthesizer.speak(utterance)
        }
    }
    
    private func formatDistanceForVoice(_ meters: Int) -> String {
        let useMetric = UserDefaults.standard.object(forKey: "use_metric") as? Bool ?? true
        if useMetric {
            if meters >= 1000 {
                let km = Double(meters) / 1000.0
                return String(format: "%.1f kilometers", km)
            }
            return "\(meters) meters"
        } else {
            let feet = Int(Double(meters) * 3.28084)
            return "\(feet) feet"
        }
    }
    
    /// Speaks direct announcement (e.g. Squad alerts, route changes, SOS)
    func speakDirect(_ text: String, isInterrupt: Bool = true) {
        let isEnabled = UserDefaults.standard.object(forKey: "voice_guidance_enabled") as? Bool ?? true
        guard isEnabled else { return }
        
        Task { @MainActor in
            if isInterrupt && self.synthesizer.isSpeaking {
                self.synthesizer.stopSpeaking(at: .immediate)
            }
            
            let utterance = AVSpeechUtterance(string: text)
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate
            utterance.pitchMultiplier = 1.0
            utterance.volume = 1.0
            
            let languageCode = Locale.current.language.languageCode?.identifier ?? "en"
            let countryCode = Locale.current.region?.identifier ?? "US"
            utterance.voice = AVSpeechSynthesisVoice(language: "\(languageCode)-\(countryCode)") ?? AVSpeechSynthesisVoice(language: "en-US")
            
            self.logger.info("[VOICE] Speaking direct announcement: \(text)")
            self.synthesizer.speak(utterance)
        }
    }
    
    func stop() {
        Task { @MainActor in
            if synthesizer.isSpeaking {
                synthesizer.stopSpeaking(at: .immediate)
            }
        }
    }
}

extension VoiceGuidanceManager: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        logger.info("[VOICE] Finished speaking utterance")
    }
}
