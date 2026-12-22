# 英语背词 IPA 安装说明

## 现状（2026-12-22）
源码已推送到本仓库（main）。Muse 的 GitHub App 没有 workflows 权限，无法创建 `.github/workflows/build-ipa.yml`（实测两种 API 均 403），需要老大在 GitHub 网页手动建这一个文件，建好即自动触发编译。

## 老大手动建 workflow（约2分钟，只做一次）
1. 打开仓库 → Add file → Create new file
2. 文件名输入 `.github/workflows/build-ipa.yml`（斜杠会自动建目录）
3. 把大肥鱼发的那段 YAML 全文粘贴进去 → Commit changes
4. 编译自动开始（约5-10分钟）；成功后仓库 Releases 里有「英语背词 IPA #N」，附件 EnglishWords.ipa
5. 以后改代码大肥鱼推送即自动重编译，不用再手动

## 拿到 IPA 后自签
iPhone 上从 Release 下载 EnglishWords.ipa → 分享/导入 BariStore → 用免费 ID 签名安装（占1个名额，7天续签，和 LC/Spotify 一起续）。桌面图标：天空蓝鲸鱼娘，显示名「英语背词」。

## 同步配置（可选，不配也能离线背）
App 设置里填服务器地址+密钥后开启同步；服务器在 server/（零依赖 Node，API_KEY 环境变量）。不填则纯本地+内置词库+英式TTS，功能完整。

## 功能
第10课起步按课背10词、卡片滑动、三标记、遗忘曲线、听力模式、错词本、拼写可选、跟读本地打分、六色主题（天空蓝默认）、云端词库/音频缓存（预下10课/保留5课/错词永久）。

## 云端更新（只装一次，之后尽量云端）
App 启动自动检查仓库 `cloud/manifest.json`（version 递增触发）：
- 词库：manifest.lessonsURL（默认 data/lessons.json）自动拉取缓存，离线用缓存/内置
- 音频：manifest.audioURLTemplate（{word}/{lesson} 占位）下发后自动缓存；内置真人录音优先
- 界面：manifest.theme（sky/pink/cyan/purple/green/orange）、announcement 公告
改词库/音频/主题只需改仓库云端文件并递增 version，不用重装 IPA。
只有改 Swift 功能代码才需要重新编译安装。仓库需保持公开，云端拉取才可用；转私有则云端更新失效、内置功能不受影响。
