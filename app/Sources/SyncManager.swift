import Foundation

/// 联网同步（本地优先）：GET 拉远端 -> 按 updatedAt 合并 -> PUT 推回。
/// 接口：GET/PUT {serverBaseURL}/api/progress，请求头 X-Api-Key。
enum SyncManager {
    enum SyncError: LocalizedError {
        case notConfigured
        case badURL
        case http(Int)
        var errorDescription: String? {
            switch self {
            case .notConfigured: return "未配置服务器地址（设置里填）"
            case .badURL: return "服务器地址无效"
            case .http(let code): return "服务器返回 \(code)"
            }
        }
    }

    static func sync(store: AppStore, completion: @escaping (String) -> Void) {
        let base = (UserDefaults.standard.string(forKey: "serverBaseURL") ?? "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if base.isEmpty { completion(SyncError.notConfigured.localizedDescription); return }
        guard let url = URL(string: base + "/api/progress") else {
            completion(SyncError.badURL.localizedDescription); return
        }
        let key = UserDefaults.standard.string(forKey: "apiKey") ?? ""

        var getRequest = URLRequest(url: url)
        getRequest.httpMethod = "GET"
        if !key.isEmpty { getRequest.setValue(key, forHTTPHeaderField: "X-Api-Key") }

        URLSession.shared.dataTask(with: getRequest) { data, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    completion("同步失败：\(error.localizedDescription)（本地数据不受影响）")
                    return
                }
                if let http = response as? HTTPURLResponse, http.statusCode >= 400, http.statusCode != 404 {
                    completion("同步失败：\(SyncError.http(http.statusCode).localizedDescription)")
                    return
                }
                // 服务端信封 {"updatedAt":..., "data":{"records":[...]}}；data 为 null 表示暂无
                if let data = data, !data.isEmpty {
                    let decoder = DateCoding.decoder()
                    if let envelope = try? decoder.decode(SyncEnvelope.self, from: data),
                       let remote = envelope.data {
                        store.merge(remote: remote.records)
                    } else if let payload = try? decoder.decode(SyncPayload.self, from: data) {
                        store.merge(remote: payload.records)
                    }
                }
                push(store: store, url: url, key: key, completion: completion)
            }
        }.resume()
    }

    private static func push(store: AppStore, url: URL, key: String,
                             completion: @escaping (String) -> Void) {
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !key.isEmpty { request.setValue(key, forHTTPHeaderField: "X-Api-Key") }
        let encoder = DateCoding.encoder()
        let envelope = SyncEnvelope(updatedAt: Date(),
                                    data: SyncData(records: Array(store.progress.values)),
                                    applied: nil)
        request.httpBody = try? encoder.encode(envelope)
        URLSession.shared.dataTask(with: request) { _, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    completion("上传失败：\(error.localizedDescription)（本地数据不受影响）")
                    return
                }
                if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                    completion("上传失败：服务器返回 \(http.statusCode)")
                    return
                }
                // applied:false = 云端更新，已在 GET 阶段合并；下次同步会以新时间戳上传
                let formatter = DateFormatter()
                formatter.dateFormat = "HH:mm:ss"
                completion("同步完成 \(formatter.string(from: Date()))")
            }
        }.resume()
    }

    /// 句子云端精评接口占位（默认关）：POST {base}/api/pronunciation/sentence
    /// 请求 {"text": "...", "audioBase64": "..."}，预期返回 {"score": 0-100, "feedback": "..."}。
    /// 服务端未就绪前不发请求，直接返回提示。
    static func evaluateSentenceCloud(text: String, completion: @escaping (String) -> Void) {
        let enabled = UserDefaults.standard.bool(forKey: "cloudSentenceEval")
        if !enabled {
            completion("云端句子精评未开启（设置里可开，默认关）")
            return
        }
        completion("云端精评接口占位：服务端 /api/pronunciation/sentence 就绪后启用")
    }
}
