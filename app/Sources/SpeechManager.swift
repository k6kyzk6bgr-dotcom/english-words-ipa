import Foundation
import AVFoundation
import Speech
import Combine

/// 单词本地语音识别粗判：SFSpeechRecognizer en-GB，识别文本与目标词比对打分。
final class SpeechManager: ObservableObject {
    @Published var transcript: String = ""
    @Published var isRecording: Bool = false
    @Published var score: Int? = nil
    @Published var message: String = ""

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-GB"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var target: String = ""

    func toggleRecording(target: String) {
        if isRecording { stop() } else { start(target: target) }
    }

    private func start(target: String) {
        self.target = target
        transcript = ""
        score = nil
        message = ""
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if status != .authorized {
                    self.message = "没有语音识别权限，去设置里打开"
                    return
                }
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    DispatchQueue.main.async {
                        if granted { self.begin() }
                        else { self.message = "没有麦克风权限，去设置里打开" }
                    }
                }
            }
        }
    }

    private func begin() {
        guard let recognizer = recognizer, recognizer.isAvailable else {
            message = "语音识别暂时不可用"
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            self.request = request

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                self?.request?.append(buffer)
            }
            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true

            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self = self else { return }
                DispatchQueue.main.async {
                    if let result = result {
                        self.transcript = result.bestTranscription.formattedString
                        if result.isFinal { self.finishScoring() }
                    }
                    if error != nil, self.isRecording {
                        self.stop()
                    }
                }
            }
        } catch {
            message = "录音启动失败：\(error.localizedDescription)"
        }
    }

    func stop() {
        if audioEngine.isRunning { audioEngine.stop() }
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isRecording = false
        finishScoring()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func finishScoring() {
        if transcript.isEmpty || target.isEmpty { return }
        score = SpeechManager.similarityScore(target: target, heard: transcript)
    }

    /// 粗判：归一化后按编辑距离算 0-100 相似度。
    static func similarityScore(target: String, heard: String) -> Int {
        let a = normalize(target)
        let b = normalize(heard)
        if a.isEmpty { return 0 }
        if a == b { return 100 }
        if b.contains(a) || a.contains(b) { return 85 }
        let distance = levenshtein(Array(a), Array(b))
        let longest = max(a.count, b.count)
        let ratio = 1.0 - Double(distance) / Double(longest)
        return max(0, Int((ratio * 100).rounded()))
    }

    private static func normalize(_ text: String) -> String {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .joined()
    }

    private static func levenshtein(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }
}
