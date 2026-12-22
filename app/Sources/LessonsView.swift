import SwiftUI

struct LessonsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var audio: AudioManager

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("新概念英语第一册")
                            .font(.title2).bold()
                        Text("从第 \(store.currentLessonId) 课继续 · 今日到期复习 \(store.dueWords.count) 词 · 错词 \(store.wrongWords.count) 词")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let lesson = store.lesson(id: store.currentLessonId) {
                            NavigationLink {
                                StudySessionView(words: store.studyWords(for: lesson),
                                                 title: "第\(lesson.id)课")
                            } label: {
                                Label("继续背第 \(lesson.id) 课（\(lesson.words.count) 词）",
                                      systemImage: "play.fill")
                                    .font(.headline)
                                    .foregroundStyle(store.theme.color)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("全部课程") {
                    ForEach(store.lessons) { lesson in
                        NavigationLink {
                            StudySessionView(words: store.studyWords(for: lesson),
                                             title: "第\(lesson.id)课")
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("第 \(lesson.id) 课 · \(lesson.title)")
                                    Text("\(lesson.words.count) 词 · 已学 \(store.learnedCount(in: lesson))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if lesson.id == store.currentLessonId {
                                    Text("当前")
                                        .font(.caption).bold()
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 8).padding(.vertical, 3)
                                        .background(store.theme.color)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        .contextMenu {
                            Button("设为当前课") {
                                store.currentLessonId = lesson.id
                                audio.prefetchAndClean(lessons: store.lessons,
                                                       currentLessonId: lesson.id)
                            }
                        }
                    }
                }
            }
            .navigationTitle("英语背词")
            .onAppear {
                audio.prefetchAndClean(lessons: store.lessons,
                                       currentLessonId: store.currentLessonId)
            }
        }
    }
}

struct ReviewView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        NavigationStack {
            Group {
                if store.dueWords.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(store.theme.color)
                        Text("今天没有到期要复习的词")
                            .font(.headline)
                        Text("背完新词后，按 1/2/4/7/15/30 天遗忘曲线自动排期")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                } else {
                    List {
                        Section {
                            NavigationLink {
                                StudySessionView(words: store.dueWords, title: "今日复习")
                            } label: {
                                Label("开始复习 \(store.dueWords.count) 词", systemImage: "play.fill")
                                    .font(.headline)
                                    .foregroundStyle(store.theme.color)
                            }
                        }
                        Section("到期单词") {
                            ForEach(store.dueWords) { word in
                                WordRow(word: word)
                            }
                        }
                    }
                }
            }
            .navigationTitle("复习")
        }
    }
}

struct WordRow: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var audio: AudioManager
    var word: StudyWord

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(word.item.word).font(.headline)
                Text("\(word.item.ipa)  \(word.item.meaning)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let p = store.progress(for: word), let mark = Mark(rawValue: p.mark) {
                Text(mark.label)
                    .font(.caption).bold()
                    .foregroundStyle(mark.color)
            }
            Button {
                audio.speak(word)
            } label: {
                Image(systemName: "speaker.wave.2.fill")
            }
            .buttonStyle(.borderless)
        }
    }
}
