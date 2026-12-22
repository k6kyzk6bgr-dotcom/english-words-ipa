# English IPA 同步服务 API

零依赖 Node.js（只用内置模块，无需 `npm install`）。选 Node 而非 Python 的原因：客户端是 JS、JSON 原生、一句 `node server.js` 即可在任意 VPS/容器跑。

## 启动

```bash
API_KEY=<你的密钥> node server.js
```

密钥**只从环境变量读**，代码里不写死；未设置 `API_KEY` 时服务拒绝启动（防裸奔）。

| 环境变量 | 默认 | 说明 |
|---|---|---|
| `API_KEY` | （必填） | 客户端请求头 `X-Api-Key` 须与此一致 |
| `PORT` | `8787` | 监听端口 |
| `HOST` | `0.0.0.0` | 监听地址 |
| `DATA_DIR` | `./data` | 进度落盘目录（`progress.json`，原子写入 tmp+rename） |
| `LESSONS_FILE` | `./lessons.json` | 词库 JSON 路径 |
| `AUDIO_DIR` | `./audio` | 音频根目录，结构 `audio/<lesson>/<word>.<ext>` |
| `CORS_ORIGIN` | `*` | 生产环境建议改成 App 的域名 |

## 鉴权

除 `GET /health` 外，所有 `/api/*` 都要带请求头：

```
X-Api-Key: <你的密钥>
```

缺失或错误 → `401 {"error":"missing or invalid X-Api-Key"}`（常数时间比较，防时序猜测）。

## 接口

### GET /health
无鉴权。`200 {"ok":true}`，给探活/反代用。

### GET /api/progress
返回云端进度。还没有数据时 `data` 为 `null`。

```json
{"updatedAt":"2026-12-22T10:00:00.000Z","data":{"streak":3}}
```

### PUT /api/progress
上传进度。请求体：

```json
{"updatedAt":"2026-12-22T10:00:00.000Z","data":{ "...": "任意 JSON，客户端自定结构" }}
```

- `updatedAt`：ISO-8601 字符串或 epoch 毫秒，必填。
- **冲突规则：以 `updatedAt` 最新为准。** 传入时间比云端新 → 覆盖，返回 `{"applied":true,"updatedAt":...,"data":...}`。
- 传入时间 ≤ 云端（旧设备/离线迟到同步）→ **不覆盖**，返回 `{"applied":false,"reason":"stale","updatedAt":<云端>,"data":<云端>}`，客户端应拿返回的数据同步到本地。
- 请求体上限 1 MiB；非法 JSON / 缺 `data` / `updatedAt` 无法解析 → `400`。
- 数据落盘到 `DATA_DIR/progress.json`。

客户端同步流程建议：启动时 `GET` 与本地 `updatedAt` 比较取新；本地变更后防抖 `PUT`；若收到 `applied:false`，用返回数据覆盖本地。

### GET /api/lessons
下发词库 JSON（即 `LESSONS_FILE` 内容原样返回，带 `ETag`）。

词库文件须含版本号，改词库时递增：

```json
{"version":1,"lessons":[{"id":"lesson-01","title":"...","words":[{"word":"cat","ipa":"/kæt/","audio":"/api/audio/lesson-01/cat"}]}]}
```

版本检查（二选一，命中返回 `304` 空体，客户端不用重新下载）：

- `GET /api/lessons?version=1` —— 与服务端 `version` 相同 → 304，不同 → 200 全量
- 请求头 `If-None-Match: <上次的 ETag>` —— 未变化 → 304

词库文件不存在 → `404`；文件不是合法 JSON → `500`。

### GET /api/audio/:lesson/:word
下发单词音频，如 `GET /api/audio/lesson-01/cat`。

- 服务端在 `AUDIO_DIR/<lesson>/` 下依次找 `<word>.mp3/.m4a/.wav/.ogg/.opus`；`word` 也可自带扩展名（`cat.mp3`）。
- 找到 → `200` + 对应 `Content-Type` + `Cache-Control: public, max-age=86400`；支持 `HEAD`。
- 找不到 → `404 {"error":"audio not found","lesson":...,"word":...}`。
- `lesson`/`word` 只允许 `[A-Za-z0-9._-]` 且不含 `..`，防路径穿越；非法 → `400`。

### 其他
未知路径 `404`；方法不对 `405`（带 `Allow` 头）；`OPTIONS` 预检已处理（CORS）。

## 本地实测（2026-12-22，Node v24，测试密钥仅经环境变量传入，未写入任何文件）

```
1) 无密钥        GET /api/progress            -> 401 {"error":"missing or invalid X-Api-Key"}
2) 错误密钥      GET /api/progress            -> 401
3) PUT 新进度    updatedAt=10:00 streak=3     -> 200 {"applied":true,...}
4) GET 回读                                   -> 与 PUT 内容一致
5) PUT 旧时间戳  updatedAt=09:00 streak=999   -> 200 {"applied":false,"reason":"stale", 云端数据}
6) 再 GET                                     -> 仍是 streak=3，旧数据未覆盖
7) PUT 更新时间戳 updatedAt=11:00 streak=4    -> 200 {"applied":true,...}
8) GET /api/lessons?version=1 -> 304；?version=0 -> 200
9) GET /api/audio/lesson-01/cat -> 200 audio/mpeg；不存在的词 -> 404
10) data/progress.json 落盘内容为最后一次 applied 的数据
11) 未设置 API_KEY 启动 -> 报错退出（exit 1）
```

## 部署注意

- 公网部署务必套 HTTPS 反代（Caddy/Nginx），`X-Api-Key` 明文 HTTP 会被嗅探。
- 这是单用户共享密钥模型（老大自用足够）；多人/多设备隔离需再加用户维度。
- `data/progress.json` 已在 `.gitignore`，别把进度和密钥提交进仓库。
