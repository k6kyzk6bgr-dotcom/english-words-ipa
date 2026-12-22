import Foundation
import SwiftUI

final class AppStore: ObservableObject {
    @Published var lessons: [Lesson] = []
    @Published var progress: [String: WordProgress] = [:]
    @Published var currentLessonId: Int {
        didSet { UserDefaults.standard.set(currentLessonId, forKey: "currentLessonId") }
    }
    @Published var themeName: String {
        didSet { UserDefaults.standard.set(themeName, forKey: "themeName") }
    }
    @Published var statusMessage: String = ""

    static let intervals: [Int] = [1, 2, 4, 7, 15, 30]

    var theme: AppTheme { AppTheme(rawValue: themeName) ?? .sky }

    init() {
        let savedLesson = UserDefaults.standard.integer(forKey: "currentLessonId")
        currentLessonId = savedLesson == 0 ? 10 : savedLesson
        themeName = UserDefaults.standard.string(forKey: "themeName") ?? AppTheme.sky.rawValue
        loadLessons()
        loadProgress()
        checkCloudUpdates()
    }

    /// 云端更新清单：词库/音频模板/主题/公告改云端即可，App 启动自动检查，
    /// 无需重装 IPA。清单在仓库 cloud/manifest.json，version 递增触发应用。
    static let cloudManifestURL =
        "https://raw.githubusercontent.com/k6kyzk6bgr-dotcom/english-words-ipa/main/cloud/manifest.json"
    static let defaultLessonsURL =
        "https://raw.githubusercontent.com/k6kyzk6bgr-dotcom/english-words-ipa/main/data/lessons.json"

    private struct CloudManifest: Decodable {
        var version: Int
        var lessonsURL: String?
        var audioURLTemplate: String?
        var theme: String?
        var announcement: String?
    }

    func checkCloudUpdates() {
        guard let url = URL(string: AppStore.cloudManifestURL) else { return }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            guard let self = self, let data = data,
                  let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let manifest = try? JSONDecoder().decode(CloudManifest.self, from: data)
            else { return }
            DispatchQueue.main.async {
                let applied = UserDefaults.standard.integer(forKey: "cloudManifestVersion")
                if let template = manifest.audioURLTemplate, !template.isEmpty {
                    UserDefaults.standard.set(template, forKey: "audioURLTemplate")
                }
                if let theme = manifest.theme, !theme.isEmpty,
                   AppTheme(rawValue: theme) != nil {
                    self.themeName = theme
                }
                if let note = manifest.announcement, !note.isEmpty {
                    self.statusMessage = note
                }
                if manifest.version > applied {
                    UserDefaults.standard.set(manifest.version, forKey: "cloudManifestVersion")
                    if let lessons = manifest.lessonsURL, !lessons.isEmpty {
                        UserDefaults.standard.set(lessons, forKey: "lessonsURL")
                    }
                    self.refreshLessonsFromCloud()
                }
            }
        }.resume()
    }

    // MARK: - Lessons
    private var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    private var progressFile: URL { documentsURL.appendingPathComponent("progress.json") }
    private var lessonsCacheFile: URL { documentsURL.appendingPathComponent("lessons-cache.json") }

    func loadLessons() {
        if let data = try? Data(contentsOf: lessonsCacheFile),
           let book = try? JSONDecoder().decode(LessonBook.self, from: data),
           !book.lessons.isEmpty {
            lessons = book.lessons.sorted { $0.id < $1.id }
            return
        }
        if let url = Bundle.main.url(forResource: "lessons", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let book = try? JSONDecoder().decode(LessonBook.self, from: data) {
            lessons = book.lessons.sorted { $0.id < $1.id }
        }
    }

    /// 云端拉取词库：优先设置里的词库 URL，否则用服务器 /api/lessons。失败保留本地。
    func refreshLessonsFromCloud() {
        let custom = UserDefaults.standard.string(forKey: "lessonsURL") ?? ""
        let base = UserDefaults.standard.string(forKey: "serverBaseURL") ?? ""
        let urlString: String
        if !custom.isEmpty {
            urlString = custom
        } else if !base.isEmpty {
            urlString = base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api/lessons"
        } else {
            urlString = AppStore.defaultLessonsURL
        }
        guard let url = URL(string: urlString) else {
            statusMessage = "词库 URL 无效"
            return
        }
        var request = URLRequest(url: url)
        let key = UserDefaults.standard.string(forKey: "apiKey") ?? ""
        if !key.isEmpty { request.setValue(key, forHTTPHeaderField: "X-Api-Key") }
        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if let error = error {
                    self.statusMessage = "词库更新失败：\(error.localizedDescription)"
                    return
                }
                guard let data = data,
                      let book = try? JSONDecoder().decode(LessonBook.self, from: data),
                      !book.lessons.isEmpty else {
                    self.statusMessage = "词库更新失败：数据格式不对"
                    return
                }
                try? data.write(to: self.lessonsCacheFile)
                self.lessons = book.lessons.sorted { $0.id < $1.id }
                self.statusMessage = "词库已更新，共 \(book.lessons.count) 课"
            }
        }.resume()
    }

    func lesson(id: Int) -> Lesson? { lessons.first { $0.id == id } }

    func studyWords(for lesson: Lesson) -> [StudyWord] {
        lesson.words.map { StudyWord(lessonId: lesson.id, lessonTitle: lesson.title, item: $0) }
    }

    func allStudyWords() -> [StudyWord] {
        lessons.flatMap { studyWords(for: $0) }
    }

    func word(for progress: WordProgress) -> StudyWord? {
        guard let lesson = lesson(id: progress.lessonId),
              let item = lesson.words.first(where: { $0.word.lowercased() == progress.word.lowercased() })
        else { return nil }
        return StudyWord(lessonId: lesson.id, lessonTitle: lesson.title, item: item)
    }

    // MARK: - Progress / SRS
    private func makeCoder() -> (JSONEncoder, JSONDecoder) {
        let encoder = DateCoding.encoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (encoder, DateCoding.decoder())
    }

    func loadProgress() {
        let (_, decoder) = makeCoder()
        if let data = try? Data(contentsOf: progressFile),
           let records = try? decoder.decode([WordProgress].self, from: data) {
            progress = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
        }
    }

    func saveProgress() {
        let (encoder, _) = makeCoder()
        let records = Array(progress.values).sorted { $0.id < $1.id }
        if let data = try? encoder.encode(records) {
            try? data.write(to: progressFile)
        }
    }

    func progress(for word: StudyWord) -> WordProgress? { progress[word.id] }

    /// 遗忘曲线：间隔 1/2/4/7/15/30 天；答对率越高间隔拉得越长，模糊减半，不认识重置。
    func record(_ word: StudyWord, mark: Mark) {
        let now = Date()
        var p = progress[word.id] ?? WordProgress(
            id: word.id, lessonId: word.lessonId, word: word.item.word,
            mark: mark.rawValue, level: 0, correct: 0, wrong: 0, fuzzyCount: 0,
            dueDate: now, lastReviewed: nil, updatedAt: now, inWrongBook: false)
        p.mark = mark.rawValue
        p.lastReviewed = now
        p.updatedAt = now
        switch mark {
        case .known:
            p.correct += 1
            p.level = min(p.level + 1, AppStore.intervals.count - 1)
            p.inWrongBook = false
            let base = Double(AppStore.intervals[p.level])
            let factor: Double
            if p.accuracy >= 0.85 { factor = 1.3 }
            else if p.accuracy >= 0.6 { factor = 1.0 }
            else { factor = 0.7 }
            let days = max(1, Int((base * factor).rounded()))
            p.dueDate = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
        case .fuzzy:
            p.fuzzyCount += 1
            p.inWrongBook = true
            let base = Double(AppStore.intervals[max(0, p.level)])
            let days = max(1, Int((base / 2).rounded()))
            p.dueDate = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
        case .unknown:
            p.wrong += 1
            p.level = 0
            p.inWrongBook = true
            p.dueDate = Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now
        }
        progress[word.id] = p
        saveProgress()
    }

    func removeFromWrongBook(_ word: StudyWord) {
        guard var p = progress[word.id] else { return }
        p.inWrongBook = false
        p.updatedAt = Date()
        progress[word.id] = p
        saveProgress()
    }

    var dueWords: [StudyWord] {
        let now = Date()
        return progress.values
            .filter { $0.dueDate <= now }
            .sorted { $0.dueDate < $1.dueDate }
            .compactMap { word(for: $0) }
    }

    var wrongWords: [StudyWord] {
        progress.values
            .filter { $0.inWrongBook }
            .sorted { $0.updatedAt > $1.updatedAt }
            .compactMap { word(for: $0) }
    }

    func learnedCount(in lesson: Lesson) -> Int {
        lesson.words.filter { progress["\(lesson.id):\($0.word.lowercased())"] != nil }.count
    }

    /// 冲突合并：同一单词以 updatedAt 最新为准。
    func merge(remote: [WordProgress]) {
        for record in remote {
            if let local = progress[record.id] {
                if record.updatedAt > local.updatedAt { progress[record.id] = record }
            } else {
                progress[record.id] = record
            }
        }
        saveProgress()
    }

    func syncPayload() -> SyncPayload {
        SyncPayload(updatedAt: Date(), records: Array(progress.values))
    }
}
