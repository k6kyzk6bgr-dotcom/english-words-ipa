# 英语背词 IPA 安装说明

## 现状
源码、词库、同步服务、打包流水线全部就绪。本机是 Linux 无 Xcode，IPA 需在 GitHub Actions macOS runner 编译；Muse 的 GitHub App 无建仓权限（实测 403），需老大建一个空仓库后我推代码自动编译。

## 老大只需做一步（约1分钟）
1. GitHub 新建仓库 `english-words-ipa`（Private，不要勾 README 初始化）
2. 在 Muse 的 GitHub 连接里把这个仓库勾选授权
3. 告诉大肥鱼「仓库建好了」，我推代码 → Actions 自动编译 → 下载 EnglishWords.ipa 给你

## 拿到 IPA 后自签
BariStore 导入 EnglishWords.ipa → 用你的免费 ID 签名安装（占1个名额，7天续签，和 LC/Spotify 一起续）。桌面图标：天空蓝鲸鱼娘。

## 同步配置（可选，不配也能离线背）
App 设置里填服务器地址+密钥后开启同步；服务器在 server/（零依赖 Node，API_KEY 环境变量）。不填则纯本地+内置词库+英式TTS，功能完整。

## 功能
第10课起步按课背10词、卡片滑动、三标记、遗忘曲线、听力模式、错词本、拼写可选、跟读本地打分、六色主题（天空蓝默认）、云端词库/音频缓存（预下10课/保留5课/错词永久）。
