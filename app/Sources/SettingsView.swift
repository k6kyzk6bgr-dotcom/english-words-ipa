import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var audio: AudioManager
    @AppStorage("serverBaseURL") private var serverBaseURL: String = ""
    @AppStorage("apiKey") private var apiKey: String = ""
    @AppStorage("lessonsURL") private var lessonsURL: String = ""
    @AppStorage("audioURLTemplate") private var audioURLTemplate: String = ""
    @AppStorage("spellingEnabled") private var spellingEnabled: Bool = true
    @AppStorage("cloudSentenceEval") private var cloudSentenceEval: Bool = false
    @State private var syncStatus: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("主题色") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 72))], spacing: 12) {
                        ForEach(AppTheme.allCases) { theme in
                            Button {
                                store.themeName = theme.rawValue
                            } label: {
                                VStack(spacing: 6) {
                                    Circle()
                                        .fill(theme.color)
                                        .frame(width: 36, height: 36)
                                        .overlay(
                                            Circle().stroke(Color.primary,
                                                            lineWidth: store.theme == theme ? 3 : 0)
                                        )
                                    Text(theme.label).font(.caption)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("学习") {
                    Stepper("当前课：第 \(store.currentLessonId) 课",
                            value: $store.currentLessonId, in: 1...200)
                    Toggle("拼写练习入口", isOn: $spellingEnabled)
                    Toggle("句子云端精评（占位）", isOn: $cloudSentenceEval)
                }

                Section("联网同步（本地优先）") {
                    TextField("服务器地址，如 https://example.com", text: $serverBaseURL)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    SecureField("X-Api-Key", text: $apiKey)
                    Button("立即同步进度") {
                        syncStatus = "同步中…"
                        SyncManager.sync(store: store) { result in syncStatus = result }
                    }
                    if !syncStatus.isEmpty {
                        Text(syncStatus).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("接口：GET/PUT /api/progress，冲突以 updatedAt 最新为准。不联网也能正常背词。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("词库与音频") {
                    TextField("词库 JSON URL（留空用服务器 /api/lessons）", text: $lessonsURL)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    Button("更新词库") { store.refreshLessonsFromCloud() }
                    TextField("音频 URL 模板，{word} 占位（留空用英式 TTS）", text: $audioURLTemplate)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    Button("预下载未来 10 课音频并清理旧缓存") {
                        audio.prefetchAndClean(lessons: store.lessons,
                                               currentLessonId: store.currentLessonId)
                    }
                    if !store.statusMessage.isEmpty {
                        Text(store.statusMessage).font(.caption).foregroundStyle(.secondary)
                    }
                    if !audio.cacheStatus.isEmpty {
                        Text(audio.cacheStatus).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("缓存策略：预下载未来 10 课，保留最近 5 课自动清理，错词本音频永久保留。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("关于") {
                    Text("新概念英语第一册 · 从第 10 课起步")
                    Text("版本 1.0 · com.zane.englishwords")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
        }
    }
}
