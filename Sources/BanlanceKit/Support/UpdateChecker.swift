import Foundation
import CryptoKit

// MARK: - 更新检查（无内置公开更新源时明确显示"未配置"，绝不假装有更新）

public struct UpdateFeed: Codable, Equatable {
    public var version: String
    public var notes: String
    public var url: String
    public var sha256: String
    public var minOS: String?
}

public enum UpdateCheckResult: Equatable {
    case notConfigured
    case upToDate(latest: String)
    case available(UpdateFeed)
    case failed(String)
}

public enum UpdateChecker {

    /// 更新源地址来自 Info.plist 的 BanlanceUpdateFeed，或用户默认值 BanlanceUpdateFeed（便于内测切换）。
    public static func feedURL() -> URL? {
        if let s = UserDefaults.standard.string(forKey: "BanlanceUpdateFeed"), !s.isEmpty, let u = URL(string: s) { return u }
        if let s = Bundle.main.object(forInfoDictionaryKey: "BanlanceUpdateFeed") as? String, !s.isEmpty, let u = URL(string: s) { return u }
        return nil
    }

    public static func compare(_ a: String, _ b: String) -> Int {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }

    // MARK: - GitHub Releases（仓库自带更新源，无需额外服务器）

    public struct GitHubRelease: Equatable {
        public var tag: String          // 例如 v1.0.1
        public var pageURL: String      // Release 页面
        public var zipURL: String?      // 通用 zip 资产（*.zip）
        public var body: String
    }

    public enum GitHubCheck {
        case upToDate(latest: String)
        case newer(GitHubRelease)
        case failed(String)
    }

    /// 读取 {repo} 的最新 Release。repo 形如 "owner/name"。
    public static func checkGitHub(repo: String, currentVersion: String) -> GitHubCheck {
        let trimmed = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.contains("/"),
              let url = URL(string: "https://api.github.com/repos/\(trimmed)/releases/latest") else {
            return .failed("仓库名需为 owner/repo")
        }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Banlance/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        let sem = DispatchSemaphore(value: 0)
        var out: GitHubCheck = .failed("请求超时")
        URLSession.shared.dataTask(with: req) { data, resp, err in
            defer { sem.signal() }
            if let err { out = .failed(err.localizedDescription); return }
            guard let data,
                  let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = obj["tag_name"] as? String else {
                out = .failed("还没有可用的 Release（或网络受限）"); return
            }
            let page = obj["html_url"] as? String ?? "https://github.com/\(trimmed)/releases"
            let body = obj["body"] as? String ?? ""
            var zip: String? = nil
            if let assets = obj["assets"] as? [[String: Any]] {
                for a in assets {
                    if let n = a["name"] as? String, n.hasSuffix(".zip"),
                       let u = a["browser_download_url"] as? String {
                        zip = u
                        if n.contains("universal") { break }
                    }
                }
            }
            let rel = GitHubRelease(tag: tag, pageURL: page, zipURL: zip, body: body)
            let clean = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            out = compare(clean, currentVersion) > 0 ? .newer(rel) : .upToDate(latest: tag)
        }.resume()
        sem.wait()
        return out
    }

    /// 阻塞网络检查；在后台线程调用。
    public static func check(currentVersion: String) -> UpdateCheckResult {
        guard let url = feedURL() else { return .notConfigured }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("Banlance/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        let sem = DispatchSemaphore(value: 0)
        var result: UpdateCheckResult = .failed("请求超时")
        URLSession.shared.dataTask(with: req) { data, resp, err in
            defer { sem.signal() }
            if let err { result = .failed(err.localizedDescription); return }
            guard let data, let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                result = .failed("更新源返回异常"); return
            }
            guard let feed = try? JSONDecoder().decode(UpdateFeed.self, from: data) else {
                result = .failed("更新源格式错误"); return
            }
            result = compare(feed.version, currentVersion) > 0 ? .available(feed) : .upToDate(latest: feed.version)
        }.resume()
        sem.wait()
        return result
    }

    public static func sha256(ofFileAt url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// 下载更新包并做 SHA-256 与代码签名校验。返回校验通过的本地文件。
    public static func downloadAndVerify(_ feed: UpdateFeed, to directory: URL) -> Result<URL, UpdateError> {
        guard let url = URL(string: feed.url) else { return .failure(UpdateError("下载地址无效")) }
        let sem = DispatchSemaphore(value: 0)
        var result: Result<URL, UpdateError> = .failure(UpdateError("下载超时"))
        URLSession.shared.downloadTask(with: url) { tmp, resp, err in
            defer { sem.signal() }
            if let err { result = .failure(UpdateError("下载失败：\(err.localizedDescription)")); return }
            guard let tmp, let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                result = .failure(UpdateError("下载失败：服务器返回异常")); return
            }
            let ext = url.pathExtension.isEmpty ? "zip" : url.pathExtension
            let dest = directory.appendingPathComponent("Banlance-\(feed.version).\(ext)")
            do {
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.copyItem(at: tmp, to: dest)
            } catch {
                result = .failure(UpdateError("保存下载文件失败")); return
            }
            guard let actual = sha256(ofFileAt: dest), actual.lowercased() == feed.sha256.lowercased() else {
                try? FileManager.default.removeItem(at: dest)
                result = .failure(UpdateError("SHA-256 校验失败，已拒绝该更新包")); return
            }
            // 代码签名校验：解包后对 .app 执行 codesign --verify --deep --strict
            let verifyDir = directory.appendingPathComponent("BanlanceUpdate-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: verifyDir, withIntermediateDirectories: true)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            p.arguments = ["-x", "-k", dest.path, verifyDir.path]
            try? p.run(); p.waitUntilExit()
            let app = (try? FileManager.default.contentsOfDirectory(at: verifyDir, includingPropertiesForKeys: nil))?.first { $0.pathExtension == "app" }
            guard let appURL = app else {
                result = .failure(UpdateError("更新包内未找到 .app")); return
            }
            let cs = Process()
            cs.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            cs.arguments = ["--verify", "--deep", "--strict", appURL.path]
            cs.standardError = Pipe(); cs.standardOutput = Pipe()
            do { try cs.run() } catch { result = .failure(UpdateError("无法调用 codesign")); return }
            cs.waitUntilExit()
            guard cs.terminationStatus == 0 else {
                result = .failure(UpdateError("代码签名校验失败，已拒绝该更新包")); return
            }
            result = .success(appURL)
        }.resume()
        sem.wait()
        return result
    }
}

public struct UpdateError: Error, CustomStringConvertible {
    public let message: String
    public init(_ m: String) { message = m }
    public var description: String { message }
}
