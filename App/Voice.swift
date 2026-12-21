import Foundation
import AVFoundation
import Speech

/// Voce di Jarvis: legge un testo ad alta voce in italiano.
final class JarvisSpeaker {
    static let shared = JarvisSpeaker()
    private let synth = AVSpeechSynthesizer()

    func speak(_ text: String) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("it") }
        // la voce migliore scaricata sull'iPhone (premium > migliorata > base)
        u.voice = voices.max(by: { $0.quality.rawValue < $1.quality.rawValue }) ?? AVSpeechSynthesisVoice(language: "it-IT")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
}

/// Dettatura: trascrive la voce in italiano e manda alla pagina il testo man mano.
final class JarvisDictation {
    static let shared = JarvisDictation()
    /// (tipo, testo): tipo è "partial", "final" o "state"
    var send: ((String, String) -> Void)?

    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "it-IT"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var lastText = ""

    func start(reply: @escaping (Any?, String?) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard status == .authorized else { reply(nil, "not_granted"); return }
                AVAudioApplication.requestRecordPermission { ok in
                    DispatchQueue.main.async {
                        guard ok else { reply(nil, "not_granted"); return }
                        do { try self.begin(); reply(["ok": true], nil) }
                        catch { self.cleanup(); reply(nil, error.localizedDescription) }
                    }
                }
            }
        }
    }

    private func begin() throws {
        cleanup()
        guard let recognizer, recognizer.isAvailable else { throw NSError(domain: "Jarvis", code: 1, userInfo: [NSLocalizedDescriptionKey: "Riconoscimento vocale non disponibile"]) }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        request = req
        lastText = ""

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in req.append(buffer) }
        engine.prepare()
        try engine.start()
        send?("state", "listening")

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let result {
                    self.lastText = result.bestTranscription.formattedString
                    if result.isFinal { self.finish() } else { self.send?("partial", self.lastText) }
                } else if error != nil { self.finish() }
            }
        }
    }

    /// Chiesto dalla pagina: smette di ascoltare e manda il testo definitivo.
    func stop() {
        guard request != nil else { return }
        if engine.isRunning { engine.stop(); engine.inputNode.removeTap(onBus: 0) }
        request?.endAudio()
        // se il riconoscitore non chiude da solo, chiude Jarvis
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            if self?.request != nil { self?.finish() }
        }
    }

    private func finish() {
        guard request != nil else { return }
        let text = lastText
        cleanup()
        if !text.isEmpty { send?("final", text) }
        send?("state", "idle")
    }

    private func cleanup() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        task?.cancel(); task = nil
        request = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
