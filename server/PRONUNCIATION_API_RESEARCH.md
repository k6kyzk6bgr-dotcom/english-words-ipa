# 免费云端发音精评 API 调研（句子精评）

调研日期：2026-12-22。需求：个人自用、句子级精评（最好到词/音素）、英式英语（IPA 课）、长期免费。

## 结论先行

**推荐 Azure AI Speech 发音评测（F0 免费层）作主力。** 它是三家里唯一有「每月持续免费额度」的：实时语音转文字 5 音频小时/月，发音评测按语音转文字计费，10 秒一句 ≈ 每月约 1800 句，个人练习绰绰有余。隐私条款也最干净（实时处理、不留存）。

**但有一个对 IPA 课很关键的限制**：Azure 支持 `en-GB` 评测（准确度/流利度/完整度、词级分、音素级分数都有），可是**音素符号、音节分组、实际说出的音素（spoken phoneme）、韵律（prosody）只对 `en-US` 返回**。也就是说英式模式下能告诉你「这个词第 2 个音素分低」，但接口不直接告诉你那个音素是哪个、你读成了什么——需要用本地词库的期望 IPA 按顺序对齐展示（可行，但对齐要小心连读/省略）。若将来发现这个限制太影响体验，再用 Speechace 试用做对照，或去讯飞控制台确认 suntone 版的免费额度。

## 三家对比

| | Azure AI Speech | 科大讯飞语音评测 | Speechace |
|---|---|---|---|
| 免费额度 | **F0：5 音频小时/月，长期**（实时转写；评测消耗同一额度） | 创建应用后**默认每日 500 次**调用（官方文档明示） | 只有免费试用，**额度/时长未公开**；之后 $40/月起（5000 次） |
| 英式支持 | ✅ `en-GB` 官方支持；但音素符号/音节/韵律仅 `en-US` | 经典流式版只有 `ent=en_vip`，**未见英式/美式开关**；suntone 版有 `dict_dialect=en_br` + IPA88 自定义音标，但**其免费额度是否同为 500 次/日未核实** | ✅ `dialect=en-gb`，词/音节/音素级 + 重音，英式细节最完整 |
| 句子精评 | 准确度/流利度/完整度 + 词级 + 音素级分数 + 漏读/多读标记 | 准确度/流畅度/完整度/标准度，句子题型 `read_sentence`，音节音素级纠错 | 词/音节/音素分 + 重音；流利度在 Pro（$80）档 |
| 录音存档/隐私 | 实时评测**不留存、不存盘**（仅内存处理）；不用于训练模型。注意别开 endpoint 日志（开了会存 30 天） | 隐私政策称网站在线体验的语音实时处理不保存，但**API 录音留存期限未找到明确条款**；SDK 合规说明称收集音频+设备标识用于评测/授权 | **默认保留录音及请求数据 90 天**（为排查支持问题），之后自动删除；声明不用于训练；处理/存储留在所选区域 |
| 接入方式 | Azure 账号建 Speech 资源选 F0；Speech SDK（JS 等）或短音频 REST（≤30 秒，`ReferenceText` 必填，评测参数放请求头）。密钥必须放服务端代理，不要嵌进前端 | WebSocket 流式（`wss://ise-api.xfyun.cn/v2/open-ise`），AppID/APIKey/APISecret 签名鉴权；16k 单声道 pcm/wav/mp3；经典版返回 XML，解析成本最高 | 最简单：REST multipart 上传音频+文本，`dialect=en-gb` 参数 |
| 主要风险 | 注册 Azure 可能要绑卡验证（未实测）；保持 F0 不要升 S0 以免产生费用；国内直连延迟需实测（可走现有代理/选就近区域） | 英式限定在经典版缺失；隐私留存不透明；XML+WebSocket 接入最重 | 不是长期免费，个人用 $40/月不划算；录音存 90 天 |

## 来源（2026-12-22 核实）

Azure：
- 定价/F0 免费额度：https://azure.microsoft.com/en-us/pricing/details/speech/
- 发音评测支持语言（含 en-GB，官方建议学英式就设 en-GB）：https://learn.microsoft.com/en-us/azure/ai-services/speech-service/language-support
- en-GB 音素符号限制（官方 Q&A）：https://learn.microsoft.com/en-us/answers/questions/5966025/when-will-azure-pronunciation-assessment-for-en-gb
- 实时评测不留存数据（官方 Q&A 引隐私文档）：https://learn.microsoft.com/en-us/answers/questions/5526514/azure-speech-to-text-cognitive-service-need-clarif
- 不用客户数据训练模型/日志关闭则不存：https://learn.microsoft.com/en-us/azure/ai-services/speech-service/speech-encryption-of-data-at-rest
- 短音频 REST 评测（ReferenceText 必填、≤30 秒）：https://learn.microsoft.com/en-us/answers/questions/6109217/azure-speech-rest-api-does-short-audio-pronunciati

讯飞：
- 流式版文档（每日 500 次、WebSocket、en_vip、read_sentence）：https://www.xfyun.cn/doc/Ise/IseAPI.html
- suntone 版（dict_dialect=en_br、IPA88 自定义音标）：https://www.xfyun.cn/doc/voiceservice/suntone/API.html
- SDK 合规说明（收集音频/设备标识）：https://www.xfyun.cn/doc/total_sdk_compliance/ise_compliance.html

Speechace：
- API 计划/免费试用：https://www.speechace.com/api-plans/
- 英式英语 dialect=en-gb：https://www.speechace.com/british-english-comes-to-speechace-api/
- API 隐私政策（保留 90 天、不训练）：https://www.speechace.com/api-privacy-policy/

## 落地建议（下一步，需老大拍板后再做）

1. 老大注册 Azure、建 Speech 资源选 **Free F0**（不要升 S0），把密钥只放服务端环境变量。
2. 在本同步服务上加 `POST /api/assess` 代理：前端录音 → 服务端带密钥调 Azure（`en-GB`、HundredMark、Phoneme 粒度）→ 返回分数；前端用本地期望 IPA 对齐音素分数展示。
3. 先拿 5–10 句真实录音验证 en-GB 音素分数对齐是否靠谱，再决定要不要 Speechace 试用对照。
