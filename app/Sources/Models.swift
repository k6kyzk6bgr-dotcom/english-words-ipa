import Foundation
import SwiftUI

struct LessonBook: Codable {
    var lessons: [Lesson]
}

struct Lesson: Codable, Identifiable, Hashable {
    var id: Int
    var title: String
    var words: [WordItem]
    var sentences: [SentenceItem]

    enum CodingKeys: String, CodingKey { case id, title, words, sentences }

    init(id: Int, title: String, words: [WordItem], sentences: [SentenceItem]) {
        self.id = id; self.title = title; self.words = words; self.sentences = sentences
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Lesson \(id)"
        words = try c.decodeIfPresent([WordItem].self, forKey: .words) ?? []
        sentences = try c.decodeIfPresent([SentenceItem].self, forKey: .sentences) ?? []
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(words, forKey: .words)
        try c.encode(sentences, forKey: .sentences)
    }
}

struct WordItem: Codable, Identifiable, Hashable {
    var word: String
    var ipa: String
    var meaning: String
    var example: String
    var id: String { word }

    enum CodingKeys: String, CodingKey { case word, ipa, meaning, example }
    init(word: String, ipa: String, meaning: String, example: String) {
        self.word = word; self.ipa = ipa; self.meaning = meaning; self.example = example
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        word = try c.decode(String.self, forKey: .word)
        ipa = try c.decodeIfPresent(String.self, forKey: .ipa) ?? ""
        meaning = try c.decodeIfPresent(String.self, forKey: .meaning) ?? ""
        example = try c.decodeIfPresent(String.self, forKey: .example) ?? ""
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(word, forKey: .word)
        try c.encode(ipa, forKey: .ipa)
        try c.encode(meaning, forKey: .meaning)
        try c.encode(example, forKey: .example)
    }
}

struct SentenceItem: Codable, Identifiable, Hashable {
    var en: String
    var zh: String
    var id: String { en }
    enum CodingKeys: String, CodingKey { case en, zh }
    init(en: String, zh: String) { self.en = en; self.zh = zh }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        en = try c.decode(String.self, forKey: .en)
        zh = try c.decodeIfPresent(String.self, forKey: .zh) ?? ""
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(en, forKey: .en)
        try c.encode(zh, forKey: .zh)
    }
}

struct StudyWord: Identifiable, Hashable {
    var lessonId: Int
    var lessonTitle: String
    var item: WordItem
    var id: String { "\(lessonId):\(item.word.lowercased())" }
}

enum Mark: String, Codable, CaseIterable {
    case known, fuzzy, unknown
    var label: String {
        switch self {
        case .known: return "认识"
        case .fuzzy: return "模糊"
        case .unknown: return "不认识"
        }
    }
    var color: Color {
        switch self {
        case .known: return .green
        case .fuzzy: return .orange
        case .unknown: return .red
        }
    }
}

struct WordProgress: Codable, Identifiable {
    var id: String
    var lessonId: Int
    var word: String
    var mark: String
    var level: Int
    var correct: Int
    var wrong: Int
    var fuzzyCount: Int
    var dueDate: Date
    var lastReviewed: Date?
    var updatedAt: Date
    var inWrongBook: Bool

    var accuracy: Double {
        let total = correct + wrong + fuzzyCount
        if total == 0 { return 0 }
        return Double(correct) / Double(total)
    }
}

struct SyncPayload: Codable {
    var updatedAt: Date
    var records: [WordProgress]
}

/// 服务端信封格式（server/API.md）：{"updatedAt": "...", "data": {"records": [...]}}
struct SyncEnvelope: Codable {
    var updatedAt: Date?
    var data: SyncData?
    var applied: Bool?
}
struct SyncData: Codable {
    var records: [WordProgress]
}

enum AppTheme: String, CaseIterable, Identifiable {
    case sky, pink, cyan, purple, green, orange
    var id: String { rawValue }
    var label: String {
        switch self {
        case .sky: return "天空蓝"
        case .pink: return "粉色"
        case .cyan: return "青蓝"
        case .purple: return "紫色"
        case .green: return "绿色"
        case .orange: return "橙色"
        }
    }
    var color: Color {
        switch self {
        case .sky: return Color(red: 0.29, green: 0.65, blue: 0.95)
        case .pink: return Color(red: 0.96, green: 0.45, blue: 0.65)
        case .cyan: return Color(red: 0.10, green: 0.75, blue: 0.80)
        case .purple: return Color(red: 0.58, green: 0.40, blue: 0.92)
        case .green: return Color(red: 0.25, green: 0.75, blue: 0.45)
        case .orange: return Color(red: 0.97, green: 0.55, blue: 0.20)
        }
    }
}

/// ISO8601 日期编解码：兼容带毫秒（服务端）和不带毫秒（本机）两种格式。
enum DateCoding {
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { dec in
            let container = try dec.singleValueContainer()
            let text = try container.decode(String.self)
            let withFraction = ISO8601DateFormatter()
            withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = withFraction.date(from: text) { return date }
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let date = plain.date(from: text) { return date }
            throw DecodingError.dataCorruptedError(in: container,
                                                   debugDescription: "bad date: \(text)")
        }
        return decoder
    }
}
