# 英语背词（EnglishWords）

新概念英语第一册背词 App，从第 10 课起步。SwiftUI，iOS 17+，Bundle ID `com.zane.englishwords`。
Linux 无 Xcode：用 XcodeGen（`project.yml`）生成工程，GitHub Actions macOS runner 编译未签名 IPA，下载后用 BariStore 自签安装。

## 功能

- 按课背词（每课约 10 词）：卡片右滑认识 / 左滑不认识，点卡片看释义，三标记按钮（认识/模糊/不认识）；模糊/不认识本轮末尾重现一次并进错词本。
- 遗忘曲线动态排期：间隔 1/2/4/7/15/30 天，答对率 ≥85% 间隔 ×1.3，<60% ×0.7；模糊间隔减半；不认识重置为 1 天。「复习」页按到期日排。
- 听力模式：只放音选中文释义（四选一），答错自动进错词本。
- 错词本专页：全部错词列表、整组复习、左滑「已掌握」移出。
- 拼写练习（可选，设置里可关入口）。
- 英式发音：AVSpeechSynthesizer `en-GB`；可配云端音频 URL 模板（`{word}` 占位，如 `https://example.com/audio/{word}.mp3`），预下载未来 10 课、保留最近 5 课自动清理、错词本音频永久保留（`Documents/AudioCache/WrongBook/`）。
- 跟读打分：单词用 SFSpeechRecognizer `en-GB` 本地识别粗判（编辑距离相似度 0–100）；句子云端精评接口占位 + 开关（默认关）。
- 主题色：天空蓝（默认）/粉色/青蓝/紫/绿/橙，持久化。
- 词库：内置 `app/Resources/lessons.json` 兜底；设置里填词库 URL 或服务器地址后可云端拉取更新（缓存到 Documents，失败保留本地）。格式：`{"lessons":[{"id":10,"title":"...","words":[{"word":"hello","ipa":"/həˈləʊ/","meaning":"你好","example":"..."}],"sentences":[{"en":"...","zh":"..."}]}]}`。完整词库生成后覆盖 `app/Resources/lessons.json`（或放服务器 `/api/lessons`）即可。

## 同步接口（本地优先，已对接 server/API.md）

- `GET {serverBaseURL}/api/progress` 返回信封 `{"updatedAt":"ISO8601","data":{"records":[WordProgress...]}}`，`data` 为 null 表示暂无。
- `PUT {serverBaseURL}/api/progress` 请求体同信封；服务端以信封 `updatedAt` 最新为准，旧时间戳返回 `applied:false` 不覆盖。
- 客户端流程：GET 后按每词 `updatedAt` 最新合并到本地，再以当前时间 PUT 回，天然避开 stale。
- 请求头 `X-Api-Key`（设置里填）；词库 `GET /api/lessons`、音频 `GET /api/audio/lesson-{课号}/{word}` 同样带此头。
- `WordProgress` 字段：`id`（`"课号:单词小写"`）、`lessonId`、`word`、`mark`、`level`、`correct`、`wrong`、`fuzzyCount`、`dueDate`、`lastReviewed`、`updatedAt`、`inWrongBook`。
- 句子精评占位：`POST /api/pronunciation/sentence`（见 server/PRONUNCIATION_API_RESEARCH.md），开关默认关，服务端就绪前不发请求。

不配置服务器也能完整离线使用，进度存在 App Documents 的 `progress.json`。内置词库为 `data/lessons.json` 副本（30 课 300 词，默认从第 10 课开始）。

## 打包（GitHub Actions）

1. 把本目录推到 GitHub 仓库（`.github/workflows/build-ipa.yml` 需在仓库根目录，即本目录为仓库根）。
2. Actions 页手动运行 **Build unsigned IPA**（或推送 app/project.yml 改动自动触发）。
3. 下载 artifact `EnglishWords-unsigned-ipa`，得到 `EnglishWords.ipa`。
4. 用 BariStore 自签安装（未签名 IPA 不能直接装）。

本地有 Mac 时：`brew install xcodegen && xcodegen generate` 后用 Xcode 打开 `EnglishWords.xcodeproj`。

## 注意

- `Info.plist` 由 XcodeGen 按 `project.yml` 生成（含麦克风/语音识别权限说明）；为方便自建 http 服务器开了 `NSAllowsArbitraryLoads`，正式上架需收紧。
- 图标：`app/Assets.xcassets/AppIcon.appiconset/icon-1024.png`（天空蓝版 1024）。
