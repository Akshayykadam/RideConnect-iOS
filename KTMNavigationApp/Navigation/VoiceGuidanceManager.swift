import Foundation
import AVFoundation
import Combine
import os.log

/// Voice guidance synthesizer for streaming spoken navigation instructions over
/// motorcycle Bluetooth helmet intercoms (Sena, Cardo, AirPods, etc.) and speakers.
final class VoiceGuidanceManager: NSObject, @unchecked Sendable {
    static let shared = VoiceGuidanceManager()
    
    private let synthesizer = AVSpeechSynthesizer()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "VoiceGuidance")
    
    private var lastSpokenText: String = ""
    private var lastSpokenTime: Date = .distantPast
    private var cancellables = Set<AnyCancellable>()
    
    override private init() {
        super.init()
        synthesizer.delegate = self
        configureAudioSession()
        
        // Observe language changes to reset speech cache and stop any old-language prompts
        LanguageManager.shared.$currentLanguage
            .receive(on: RunLoop.main)
            .sink { [weak self] newLang in
                guard let self = self else { return }
                if self.synthesizer.isSpeaking {
                    self.synthesizer.stopSpeaking(at: .immediate)
                }
                self.lastSpokenText = ""
                self.lastSpokenTime = .distantPast
                self.logger.info("[VOICE] Language changed to \(newLang), speech cache cleared.")
            }
            .store(in: &cancellables)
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
    
    /// Returns the target TTS speech voice with robust multi-tier fallbacks
    private func getVoice(for languageCode: String) -> AVSpeechSynthesisVoice? {
        switch languageCode.lowercased() {
        case "de":
            return AVSpeechSynthesisVoice(language: "de-DE")
                ?? AVSpeechSynthesisVoice(language: "de-AT")
                ?? AVSpeechSynthesisVoice(language: "de-CH")
                ?? AVSpeechSynthesisVoice(language: "de")
                ?? AVSpeechSynthesisVoice(language: "en-US")
        case "fr":
            return AVSpeechSynthesisVoice(language: "fr-FR")
                ?? AVSpeechSynthesisVoice(language: "fr-CA")
                ?? AVSpeechSynthesisVoice(language: "fr-CH")
                ?? AVSpeechSynthesisVoice(language: "fr-BE")
                ?? AVSpeechSynthesisVoice(language: "fr")
                ?? AVSpeechSynthesisVoice(language: "en-US")
        case "it":
            return AVSpeechSynthesisVoice(language: "it-IT")
                ?? AVSpeechSynthesisVoice(language: "it-CH")
                ?? AVSpeechSynthesisVoice(language: "it")
                ?? AVSpeechSynthesisVoice(language: "en-US")
        case "es":
            return AVSpeechSynthesisVoice(language: "es-ES")
                ?? AVSpeechSynthesisVoice(language: "es-MX")
                ?? AVSpeechSynthesisVoice(language: "es-419")
                ?? AVSpeechSynthesisVoice(language: "es-US")
                ?? AVSpeechSynthesisVoice(language: "es")
                ?? AVSpeechSynthesisVoice(language: "en-US")
        default:
            return AVSpeechSynthesisVoice(language: "en-US")
                ?? AVSpeechSynthesisVoice(language: "en-GB")
                ?? AVSpeechSynthesisVoice(language: "en-AU")
                ?? AVSpeechSynthesisVoice(language: "en")
        }
    }
    
    /// Speaks navigation prompt if enabled and not duplicate
    func speak(instruction: String, distanceMeters: Int, isArrival: Bool = false) {
        let isEnabled = UserDefaults.standard.object(forKey: "voice_guidance_enabled") as? Bool ?? false
        guard isEnabled else { return }
        
        let now = Date()
        let lang = LanguageManager.shared.currentLanguage
        let cleanText: String
        
        if isArrival {
            switch lang {
            case "de": cleanText = "Sie haben Ihr Ziel erreicht."
            case "fr": cleanText = "Vous êtes arrivé à destination."
            case "it": cleanText = "Sei arrivato a destinazione."
            case "es": cleanText = "Has llegado a tu destino."
            default: cleanText = "You have arrived at your destination."
            }
        } else {
            let translatedManeuver = translateInstruction(instruction, lang: lang)
            if distanceMeters <= 25 {
                switch lang {
                case "de": cleanText = "Jetzt, \(translatedManeuver)."
                case "fr": cleanText = "Maintenant, \(translatedManeuver)."
                case "it": cleanText = "Ora, \(translatedManeuver)."
                case "es": cleanText = "Ahora, \(translatedManeuver)."
                default: cleanText = "\(instruction) now."
                }
            } else if distanceMeters <= 100 {
                switch lang {
                case "de": cleanText = "In 100 Metern, \(translatedManeuver)."
                case "fr": cleanText = "Dans 100 mètres, \(translatedManeuver)."
                case "it": cleanText = "Tra 100 metri, \(translatedManeuver)."
                case "es": cleanText = "En 100 metros, \(translatedManeuver)."
                default: cleanText = "In 100 meters, \(instruction)."
                }
            } else {
                let formattedDist = formatDistanceForVoice(distanceMeters, lang: lang)
                switch lang {
                case "de": cleanText = "In \(formattedDist), \(translatedManeuver)."
                case "fr": cleanText = "Dans \(formattedDist), \(translatedManeuver)."
                case "it": cleanText = "Tra \(formattedDist), \(translatedManeuver)."
                case "es": cleanText = "En \(formattedDist), \(translatedManeuver)."
                default: cleanText = "In \(formattedDist), \(instruction)."
                }
            }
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
            utterance.voice = self.getVoice(for: lang)
            
            self.logger.info("[VOICE] Speaking prompt (\(lang)): \(cleanText)")
            self.synthesizer.speak(utterance)
        }
    }
    
    private func formatDistanceForVoice(_ meters: Int, lang: String) -> String {
        let useMetric = UserDefaults.standard.object(forKey: "use_metric") as? Bool ?? true
        if useMetric {
            if meters >= 1000 {
                let km = Double(meters) / 1000.0
                switch lang {
                case "de": return String(format: "%.1f Kilometern", km)
                case "fr": return String(format: "%.1f kilomètres", km)
                case "it": return String(format: "%.1f chilometri", km)
                case "es": return String(format: "%.1f kilómetros", km)
                default: return String(format: "%.1f kilometers", km)
                }
            }
            switch lang {
            case "de": return "\(meters) Metern"
            case "fr": return "\(meters) mètres"
            case "it": return "\(meters) metri"
            case "es": return "\(meters) metros"
            default: return "\(meters) meters"
            }
        } else {
            let feet = Int(Double(meters) * 3.28084)
            switch lang {
            case "de": return "\(feet) Fuß"
            case "fr": return "\(feet) pieds"
            case "it": return "\(feet) piedi"
            case "es": return "\(feet) pies"
            default: return "\(feet) feet"
            }
        }
    }
    
    private func translateInstruction(_ raw: String, lang: String) -> String {
        let lower = raw.lowercased()
        switch lang {
        case "de":
            if lower.contains("slight left") || lower.contains("keep left") { return "links halten" }
            if lower.contains("slight right") || lower.contains("keep right") { return "rechts halten" }
            if lower.contains("turn left") || lower.contains("left") { return "links abbiegen" }
            if lower.contains("turn right") || lower.contains("right") { return "rechts abbiegen" }
            if lower.contains("u-turn") { return "bitte wenden" }
            if lower.contains("roundabout") { return "im Kreisverkehr die Ausfahrt nehmen" }
            if lower.contains("straight") || lower.contains("head") || lower.contains("continue") { return "geradeaus weiterfahren" }
            return raw
        case "fr":
            if lower.contains("slight left") || lower.contains("keep left") { return "serrez à gauche" }
            if lower.contains("slight right") || lower.contains("keep right") { return "serrez à droite" }
            if lower.contains("turn left") || lower.contains("left") { return "tournez à gauche" }
            if lower.contains("turn right") || lower.contains("right") { return "tournez à droite" }
            if lower.contains("u-turn") { return "faites demi-tour" }
            if lower.contains("roundabout") { return "au rond-point, prenez la sortie" }
            if lower.contains("straight") || lower.contains("head") || lower.contains("continue") { return "continuez tout droit" }
            return raw
        case "it":
            if lower.contains("slight left") || lower.contains("keep left") { return "mantieni la sinistra" }
            if lower.contains("slight right") || lower.contains("keep right") { return "mantieni la destra" }
            if lower.contains("turn left") || lower.contains("left") { return "gira a sinistra" }
            if lower.contains("turn right") || lower.contains("right") { return "gira a destra" }
            if lower.contains("u-turn") { return "fai inversione a U" }
            if lower.contains("roundabout") { return "alla rotonda prendi l'uscita" }
            if lower.contains("straight") || lower.contains("head") || lower.contains("continue") { return "continua dritto" }
            return raw
        case "es":
            if lower.contains("slight left") || lower.contains("keep left") { return "mantente a la izquierda" }
            if lower.contains("slight right") || lower.contains("keep right") { return "mantente a la derecha" }
            if lower.contains("turn left") || lower.contains("left") { return "gira a la izquierda" }
            if lower.contains("turn right") || lower.contains("right") { return "gira a la derecha" }
            if lower.contains("u-turn") { return "haz un cambio de sentido" }
            if lower.contains("roundabout") { return "en la rotonda toma la salida" }
            if lower.contains("straight") || lower.contains("head") || lower.contains("continue") { return "continúa recto" }
            return raw
        default:
            return raw
        }
    }
    
    /// Speaks direct announcement (e.g. Squad alerts, route changes, SOS)
    func speakDirect(_ text: String, isInterrupt: Bool = true) {
        let isEnabled = UserDefaults.standard.object(forKey: "voice_guidance_enabled") as? Bool ?? false
        guard isEnabled else { return }
        
        let lang = LanguageManager.shared.currentLanguage
        
        Task { @MainActor in
            if isInterrupt && self.synthesizer.isSpeaking {
                self.synthesizer.stopSpeaking(at: .immediate)
            }
            
            let utterance = AVSpeechUtterance(string: text)
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate
            utterance.pitchMultiplier = 1.0
            utterance.volume = 1.0
            utterance.voice = self.getVoice(for: lang)
            
            self.logger.info("[VOICE] Speaking direct announcement (\(lang)): \(text)")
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
