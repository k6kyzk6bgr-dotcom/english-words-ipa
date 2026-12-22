import SwiftUI

/// 卡片背词：右滑认识 / 左滑不认识，也可点三标记按钮（认识/模糊/不认识）。
struct StudySessionView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var audio: AudioManager
    @AppStorage("spellingEnabled") private var spellingEnabled: Bool = true

    var title: String
    @State private var queue: [StudyWord]
    @State private var index: Int = 0
    @State private var showMeaning: Bool = false
    @State private var offset: CGSize = .zero
    @State private var requeued: Set<String> = []
    @State private var knownCount: Int = 0
    @State private var fuzzyCount: Int = 0
    @State private var unknownCount: Int = 0

    init(words: [StudyWord], title: String) {
        self.title = title
        _queue = State(initialValue: words)
    }

    private var current: StudyWord? {
        index < queue.count ? queue[index] : nil
    }

    var body: some View {
        VStack(spacing: 16) {
            if queue.isEmpty {
                Text("这一课还没有单词").foregroundStyle(.secondary)
            } else if let word = current {
                ProgressView(value: Double(index), total: Double(max(queue.count, 1)))
                    .tint(store.theme.color)
                Text("\(index + 1) / \(queue.count) · 右滑认识，左滑不认识，点卡片看释义")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                card(word: word)
                markButtons(word: word)
                HStack(spacing: 24) {
                    if spellingEnabled {
                        NavigationLink {
                            SpellingView(word: word)
                        } label: {
                            Label("拼写", systemImage: "keyboard")
                        }
                    }
                    NavigationLink {
                        PronunciationView(word: word)
                    } label: {
                        Label("跟读打分", systemImage: "mic.fill")
                    }
                }
                .font(.subheadline)
            } else {
                finishedView
            }
        }
        .padding()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func card(word: StudyWord) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24)
                .fill(store.theme.color.opacity(0.12))
            RoundedRectangle(cornerRadius: 24)
                .stroke(store.theme.color.opacity(0.5), lineWidth: 2)
            VStack(spacing: 14) {
                Text(word.item.word)
                    .font(.system(size: 44, weight: .bold))
                Text(word.item.ipa)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Button {
                    audio.speak(word)
                } label: {
                    Label("英式发音", systemImage: "speaker.wave.2.fill")
                        .font(.headline)
                }
                if showMeaning {
                    Divider()
                    Text(word.item.meaning)
                        .font(.title3).bold()
                    if !word.item.example.isEmpty {
                        Text(word.item.example)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("读例句") { audio.speakText(word.item.example) }
                            .font(.caption)
                    }
                } else {
                    Text("点卡片显示释义")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(24)
            if offset.width > 40 {
                Text("认识").font(.title).bold().foregroundStyle(.green)
                    .rotationEffect(.degrees(-12))
                    .offset(x: -90, y: -120)
            } else if offset.width < -40 {
                Text("不认识").font(.title).bold().foregroundStyle(.red)
                    .rotationEffect(.degrees(12))
                    .offset(x: 90, y: -120)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 360)
        .offset(offset)
        .rotationEffect(.degrees(Double(offset.width) / 25))
        .onTapGesture { showMeaning.toggle() }
        .gesture(
            DragGesture()
                .onChanged { value in offset = value.translation }
                .onEnded { value in
                    if value.translation.width > 90 {
                        mark(word, .known)
                    } else if value.translation.width < -90 {
                        mark(word, .unknown)
                    } else {
                        withAnimation(.spring()) { offset = .zero }
                    }
                }
        )
        .onAppear { audio.speak(word) }
        .id(word.id + "-\(index)")
    }

    private func markButtons(word: StudyWord) -> some View {
        HStack(spacing: 12) {
            ForEach(Mark.allCases, id: \.rawValue) { mark in
                Button {
                    self.mark(word, mark)
                } label: {
                    Text(mark.label)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(mark.color.opacity(0.15))
                        .foregroundStyle(mark.color)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }

    private func mark(_ word: StudyWord, _ mark: Mark) {
        store.record(word, mark: mark)
        switch mark {
        case .known: knownCount += 1
        case .fuzzy: fuzzyCount += 1
        case .unknown: unknownCount += 1
        }
        if mark != .known {
            audio.retainWrongWord(word)
            // 本轮末尾再出现一次，强化记忆（只重排一次）
            if !requeued.contains(word.id) {
                requeued.insert(word.id)
                queue.append(word)
            }
        }
        withAnimation(.spring()) { offset = .zero }
        showMeaning = false
        index += 1
        // 下一张卡片出现时由 onAppear 自动发音
    }

    private var finishedView: some View {
        VStack(spacing: 14) {
            Image(systemName: "party.popper.fill")
                .font(.system(size: 48))
                .foregroundStyle(store.theme.color)
            Text("这一组背完了").font(.title2).bold()
            Text("认识 \(knownCount) · 模糊 \(fuzzyCount) · 不认识 \(unknownCount)")
                .foregroundStyle(.secondary)
            Text("模糊和不认识的词已进错词本，并按遗忘曲线排了复习日期")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("再来一遍") {
                index = 0
                knownCount = 0; fuzzyCount = 0; unknownCount = 0
                requeued = []
            }
            .buttonStyle(.borderedProminent)
            .tint(store.theme.color)
        }
        .padding()
    }
}
