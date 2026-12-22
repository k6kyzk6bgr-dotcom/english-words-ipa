import Foundation
import AVFoundation
import Combine

/// 发音：优先云端音频缓存（设置里填 URL 模板，{word} 占位），没有就用英式 TTS。
/// 缓存策略：预下载未来 10 课，保留最近 5 课自动清理，错词本永久保留。
final class AudioManager: NSObject, ObservableObject {
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    @Published var cacheStatus: String = ""

    private var cacheRoot: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("AudioCache", isDirectory: true)
    }
    private var wrongRoot: URL { cacheRoot.appendingPathComponent("WrongBook", isDirectory: true) }

    private func safeName(_ word: String) -> String {
        word.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).joined(separator: "_")
    }
    private func lessonFile(lessonId: Int, word: String) -> URL {
        cacheRoot.appendingPathComponent("lesson-\(lessonId)", isDirectory: true)
            .appendingPathComponent(safeName(word) + ".mp3")
    }
    private func wrongFile(word: String) -> URL {
        wrongRoot.appendingPathComponent(safeName(word) + ".mp3")
    }

    private var urlTemplate: String {
        UserDefaults.standard.string(forKey: "audioURLTemplate") ?? ""
    }

    func speak(_ word: StudyWord) {
        let candidates = [wrongFile(word: word.item.word),
                          lessonFile(lessonId: word.lessonId, word: word.item.word)]
        for file in candidates {
            if FileManager.default.fileExists(atPath: file.path), play(file: file) { return }
        }
        speakText(word.item.word)
        // 后台顺手缓存，下次直接播文件
        download(word: word.item.word, lessonId: word.lessonId, to: lessonFile(lessonId: word.lessonId, word: word.item.word))
    }

    func speakText(_ text: String) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-GB")
        utterance.rate = 0.45
        synthesizer.speak(utterance)
    }

    @discardableResult
    private func play(file: URL) -> Bool {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(contentsOf: file)
            player?.play()
            return true
        } catch {
            return false
        }
    }

    private func download(word: String, lessonId: Int, to file: URL) {
        let encoded = word.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? word
        let urlString: String
        if !urlTemplate.isEmpty {
            urlString = urlTemplate
                .replacingOccurrences(of: "{word}", with: encoded)
                .replacingOccurrences(of: "{lesson}", with: String(lessonId))
        } else {
            // 默认走自建服务器音频接口 GET /api/audio/:lesson/:word
            let base = (UserDefaults.standard.string(forKey: "serverBaseURL") ?? "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if base.isEmpty { return }
            urlString = base + "/api/audio/lesson-\(lessonId)/" + encoded
        }
        guard let url = URL(string: urlString) else { return }
        if FileManager.default.fileExists(atPath: file.path) { return }
        var request = URLRequest(url: url)
        let key = UserDefaults.standard.string(forKey: "apiKey") ?? ""
        if !key.isEmpty { request.setValue(key, forHTTPHeaderField: "X-Api-Key") }
        URLSession.shared.dataTask(with: request) { data, response, _ in
            guard let data = data, !data.isEmpty,
                  let http = response as? HTTPURLResponse, http.statusCode == 200 else { return }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try? data.write(to: file)
        }.resume()
    }

    /// 错词永久保留：把已有缓存复制一份到 WrongBook，没有就下载到那里。
    func retainWrongWord(_ word: StudyWord) {
        let target = wrongFile(word: word.item.word)
        if FileManager.default.fileExists(atPath: target.path) { return }
        let source = lessonFile(lessonId: word.lessonId, word: word.item.word)
        if FileManager.default.fileExists(atPath: source.path) {
            try? FileManager.default.createDirectory(at: wrongRoot, withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: source, to: target)
        } else {
            download(word: word.item.word, lessonId: word.lessonId, to: target)
        }
    }

    /// 预下载当前课起未来 10 课；清理比最近 5 课更旧、以及超出未来 10 课的缓存（错词本不动）。
    func prefetchAndClean(lessons: [Lesson], currentLessonId: Int) {
        let hasServer = !(UserDefaults.standard.string(forKey: "serverBaseURL") ?? "").isEmpty
        if urlTemplate.isEmpty && !hasServer {
            cacheStatus = "未配置云端音频，使用英式 TTS 发音"
            return
        }
        let keepRange = (currentLessonId - 5)...(currentLessonId + 10)
        for lesson in lessons where lesson.id >= currentLessonId && lesson.id <= currentLessonId + 10 {
            for item in lesson.words {
                download(word: item.word, lessonId: lesson.id, to: lessonFile(lessonId: lesson.id, word: item.word))
            }
        }
        if let entries = try? FileManager.default.contentsOfDirectory(atPath: cacheRoot.path) {
            for entry in entries where entry.hasPrefix("lesson-") {
                let idText = entry.replacingOccurrences(of: "lesson-", with: "")
                if let id = Int(idText), !keepRange.contains(id) {
                    try? FileManager.default.removeItem(at: cacheRoot.appendingPathComponent(entry))
                }
            }
        }
        cacheStatus = "已预下载第 \(currentLessonId)–\(currentLessonId + 10) 课音频，旧缓存已清理（错词本保留）"
    }
}
