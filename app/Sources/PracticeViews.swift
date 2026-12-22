import SwiftUI

/// 听力模式：只放音，选中文释义。
struct ListeningView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var audio: AudioManager
    @State private var current: StudyWord? = nil
    @State private var options: [String] = []
    @State private var picked: String? = nil
    @State private var score: Int = 0
    @State private var total: Int = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("只听发音，选出正确释义")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let word = current {
                    Button {
                        audio.speak(word)
                    } label: {
                        Image(systemName: "speaker.wave.3.fill")
                            .font(.system(size: 64))
                            .foregroundStyle(store.theme.color)
                            .padding(28)
                            .background(store.theme.color.opacity(0.12))
                            .clipShape(Circle())
                    }
                    Text("点喇叭重听 · 第 \(word.lessonId) 课")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                        Button {
                            pick(option, word: word)
                        } label: {
                            HStack {
                                Text(option).font(.headline)
                                Spacer()
                                if let picked = picked {
                                    if option == word.item.meaning {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.green)
                                    } else if option == picked {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.red)
                                    }
                                }
                            }
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(Color.secondary.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .disabled(picked != nil)
                    }
                    if picked != nil {
                        Text("答案：\(word.item.word) \(word.item.ipa) — \(word.item.meaning)")
                            .font(.subheadline).bold()
                        Button("下一题") { nextQuestion() }
                            .buttonStyle(.borderedProminent)
                            .tint(store.theme.color)
                    }
                    Text("得分 \(score) / \(total)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("词库为空，先去设置里更新词库")
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .navigationTitle("听力")
            .onAppear { if current == nil { nextQuestion() } }
        }
    }

    private func pick(_ option: String, word: StudyWord) {
        picked = option
        total += 1
        if option == word.item.meaning {
            score += 1
            store.record(word, mark: .known)
        } else {
            store.record(word, mark: .unknown)
            audio.retainWrongWord(word)
        }
    }

    private func nextQuestion() {
        // 优先当前课，其次全部词库
        var pool: [StudyWord] = []
        if let lesson = store.lesson(id: store.currentLessonId) {
            pool = store.studyWords(for: lesson)
        }
        if pool.count < 4 { pool = store.allStudyWords() }
        guard let word = pool.randomElement() else { current = nil; return }
        var meanings = Set(pool.map { $0.item.meaning })
        meanings.remove(word.item.meaning)
        var opts = Array(meanings.shuffled().prefix(3))
        opts.append(word.item.meaning)
        options = opts.shuffled()
        picked = nil
        current = word
        audio.speak(word)
    }
}

/// 错词本专页：模糊/不认识的词都在这里，音频永久保留。
struct WrongBookView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        NavigationStack {
            Group {
                if store.wrongWords.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(store.theme.color)
                        Text("错词本是空的").font(.headline)
                        Text("背词时标「模糊」或「不认识」的词会自动进来")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                } else {
                    List {
                        Section {
                            NavigationLink {
                                StudySessionView(words: store.wrongWords, title: "错词复习")
                            } label: {
                                Label("复习全部错词 \(store.wrongWords.count) 个",
                                      systemImage: "play.fill")
                                    .font(.headline)
                                    .foregroundStyle(store.theme.color)
                            }
                        }
                        Section("错词") {
                            ForEach(store.wrongWords) { word in
                                WordRow(word: word)
                                    .swipeActions {
                                        Button("已掌握") {
                                            store.removeFromWrongBook(word)
                                        }
                                        .tint(.green)
                                    }
                            }
                        }
                    }
                }
            }
            .navigationTitle("错词本")
        }
    }
}

/// 拼写练习（可选，设置里可关入口）。
struct SpellingView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var audio: AudioManager
    var word: StudyWord
    @State private var input: String = ""
    @State private var result: String = ""
    @State private var showHint: Bool = false

    var body: some View {
        VStack(spacing: 18) {
            Text(word.item.meaning).font(.title2).bold()
            Text(word.item.ipa).foregroundStyle(.secondary)
            Button {
                audio.speak(word)
            } label: {
                Label("听发音", systemImage: "speaker.wave.2.fill")
            }
            TextField("输入英文拼写", text: $input)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
                .font(.title3)
            if showHint {
                Text("提示：\(String(word.item.word.prefix(1)))… 共 \(word.item.word.count) 个字母")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 16) {
                Button("提示") { showHint = true }
                Button("检查") { check() }
                    .buttonStyle(.borderedProminent)
                    .tint(store.theme.color)
            }
            if !result.isEmpty {
                Text(result).font(.headline)
            }
            Spacer()
        }
        .padding()
        .navigationTitle("拼写")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func check() {
        let answer = input.trimmingCharacters(in: .whitespaces).lowercased()
        if answer == word.item.word.lowercased() {
            result = "拼对了：\(word.item.word)"
            store.record(word, mark: .known)
        } else {
            result = "不对，正确拼写是 \(word.item.word)"
            store.record(word, mark: .fuzzy)
            audio.retainWrongWord(word)
        }
    }
}

/// 跟读打分：单词本地识别粗判；句子可走云端精评（占位，默认关）。
struct PronunciationView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var audio: AudioManager
    @AppStorage("cloudSentenceEval") private var cloudSentenceEval: Bool = false
    var word: StudyWord
    @StateObject private var speech = SpeechManager()
    @State private var cloudResult: String = ""

    var body: some View {
        VStack(spacing: 18) {
            Text(word.item.word).font(.system(size: 40, weight: .bold))
            Text("\(word.item.ipa)  \(word.item.meaning)")
                .foregroundStyle(.secondary)
            Button {
                audio.speak(word)
            } label: {
                Label("先听一遍", systemImage: "speaker.wave.2.fill")
            }
            Button {
                speech.toggleRecording(target: word.item.word)
            } label: {
                Label(speech.isRecording ? "停止录音" : "开始跟读",
                      systemImage: speech.isRecording ? "stop.circle.fill" : "mic.fill")
                    .font(.headline)
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(speech.isRecording ? Color.red : store.theme.color)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
            if !speech.transcript.isEmpty {
                Text("识别到：\(speech.transcript)")
                    .font(.subheadline)
            }
            if let score = speech.score {
                Text("粗判得分 \(score) / 100")
                    .font(.title3).bold()
                    .foregroundStyle(score >= 80 ? .green : (score >= 50 ? .orange : .red))
                Text(score >= 80 ? "读得很准" : "再听一遍，跟着读")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !speech.message.isEmpty {
                Text(speech.message).font(.caption).foregroundStyle(.red)
            }
            Divider()
            if !word.item.example.isEmpty {
                Text("例句：\(word.item.example)")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                Button("例句云端精评") {
                    SyncManager.evaluateSentenceCloud(text: word.item.example) { result in
                        cloudResult = result
                    }
                }
                .disabled(!cloudSentenceEval)
                if !cloudSentenceEval {
                    Text("云端句子精评默认关，在设置里开启")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !cloudResult.isEmpty {
                    Text(cloudResult).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding()
        .navigationTitle("跟读打分")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { if speech.isRecording { speech.stop() } }
    }
}
