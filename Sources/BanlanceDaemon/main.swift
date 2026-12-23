import Foundation
import BanlanceKit
import Darwin

// banlanced —— 特权 Helper 进程（唯一能写 SMC 的进程）
// 由 LaunchDaemon 以 root 运行；通过 Unix 域套接字接受主 App 的白名单命令。

func adminGID() -> gid_t {
    if let gr = getgrnam("admin") { return gr.pointee.gr_gid }
    return 80
}

/// 当前登录（图形会话）用户的 uid；登录窗口 / 无人登录时返回 nil。
func consoleUserUID() -> uid_t? {
    var st = stat()
    guard stat("/dev/console", &st) == 0 else { return nil }
    return st.st_uid == 0 ? nil : st.st_uid
}

/// 令牌文件：只有当前登录用户（和 root）能读。
/// 3.0.5 及更早是 0640 + admin 组可读，等于同机任何 admin 组进程都能拿到令牌控制风扇与充电。
func secureTokenFile(_ path: String) {
    chmod(path, 0o600)
    if let uid = consoleUserUID() {
        chown(path, uid, 0)
    } else {
        chown(path, 0, 0)
    }
}

func randomHex(_ bytes: Int) -> String {
    var buf = [UInt8](repeating: 0, count: bytes)
    let fd = open("/dev/urandom", O_RDONLY)
    if fd >= 0 {
        _ = read(fd, &buf, bytes)
        close(fd)
    }
    return buf.map { String(format: "%02x", $0) }.joined()
}

guard geteuid() == 0 else {
    FileHandle.standardError.write("banlanced 必须以 root 运行（由 LaunchDaemon 启动）\n".data(using: .utf8)!)
    exit(1)
}

// MARK: - 自检模式（root 手动运行；不占用单实例锁，可与正在运行的 Helper 并存）

if CommandLine.arguments.contains("--self-test") {
    let smc = SMCConnection()
    do { try smc.open() } catch {
        print("FAIL 无法打开 AppleSMC：\(error)")
        exit(2)
    }
    func hex(_ b: [UInt8]) -> String { b.isEmpty ? "（空）" : b.map { String(format: "%02x", $0) }.joined(separator: " ") }
    var results: [[String: Any]] = []
    let profile = SystemProfile.current()
    let battery0 = BatteryReader.read()
    let fans0 = FanReader.read(smc)

    // 1) 充电写入（BCLM）：写入 80 → 重新读取 → 恢复原值 → 重新读取
    if smc.exists("BCLM") {
        let orig = (try? smc.readBytes("BCLM"))?.bytes ?? []
        var item: [String: Any] = ["test": "BCLM write 80 + fresh readback + restore", "original": hex(orig)]
        do {
            _ = try smc.writeBytes("BCLM", bytes: [80])
            let rb = (try? smc.readBytes("BCLM"))?.bytes ?? []
            let origByte = orig.first ?? 100
            _ = try smc.writeBytes("BCLM", bytes: [origByte])
            let back = (try? smc.readBytes("BCLM"))?.bytes ?? []
            item["readback"] = hex(rb)
            item["restored"] = hex(back)
            item["pass"] = (rb.first == 80) && (back == orig)
        } catch {
            _ = try? smc.writeBytes("BCLM", bytes: [orig.first ?? 100])
            item["pass"] = false
            item["error"] = "\(error)"
        }
        results.append(item)
        sleep(2)
    } else {
        results.append(["test": "BCLM", "pass": false, "error": "BCLM 键不存在"])
    }

    // 2) 风扇：F0Md=1 → 回读 → F0Tg=70% 目标 → 回读 → 等 7 秒读实际转速 → F0Md=0 恢复自动并回读
    if fans0.manualControlAvailable, let f = fans0.fans.first, let mn = f.minRPM, let mx = f.maxRPM, mx > mn {
        var item: [String: Any] = ["test": "fan0 F0Md=1 + F0Tg target + fresh readback + RPM change + restore auto", "fan": 0]
        let target = (mn + (mx - mn) * 0.70).rounded()
        item["target"] = target
        item["beforeRPM"] = f.actualRPM as Any
        do {
            _ = try smc.writeBytes("F0Md", bytes: [1])
            let mdRB = (try? smc.readBytes("F0Md"))?.bytes ?? []
            item["mdReadback"] = hex(mdRB)
            let info = try smc.keyInfo("F0Tg")
            if let bytes = SMCCodec.encode(type: info.type, value: target, size: info.size) {
                _ = try smc.writeBytes("F0Tg", bytes: bytes)
            }
            let tgRB = (try? smc.readDouble("F0Tg")) ?? -1
            item["targetReadback"] = tgRB
            sleep(7)
            let after = (try? smc.readDouble("F0Ac")) ?? -1
            item["afterRPM"] = after
            _ = try smc.writeBytes("F0Md", bytes: [0])
            sleep(2)
            let md0 = (try? smc.readBytes("F0Md"))?.bytes ?? []
            item["restoredMode"] = hex(md0)
            item["pass"] = (mdRB.first == 1) && abs(tgRB - target) <= 30 && abs(after - target) <= max(120, target * 0.08) && (md0.first == 0)
        } catch {
            _ = try? smc.writeBytes("F0Md", bytes: [0])
            item["pass"] = false
            item["error"] = "\(error)"
        }
        results.append(item)
    } else {
        results.append(["test": "fan-control", "pass": false, "error": "此机型风扇不可手动控制：\(fans0.limitation ?? "")"])
    }

    let report: [String: Any] = [
        "profile": ["model": profile.model, "chip": profile.chip, "osVersion": profile.osVersion, "arch": profile.arch],
        "batteryBefore": ["percent": battery0.percent, "charging": battery0.isCharging, "pluggedIn": battery0.isPluggedIn],
        "results": results,
        "allPass": results.allSatisfy { ($0["pass"] as? Bool) == true },
    ]
    if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
        print(String(data: data, encoding: .utf8) ?? "{}")
    }
    exit(results.allSatisfy { ($0["pass"] as? Bool) == true } ? 0 : 1)
}

// MARK: - 单实例锁

let lockPath = "/var/run/banlance.lock"
let lockFD = open(lockPath, O_CREAT | O_RDWR, 0o600)
if lockFD >= 0, flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
    FileHandle.standardError.write("banlanced 已在运行\n".data(using: .utf8)!)
    exit(3)
}

// MARK: - Token

var token = (try? String(contentsOfFile: HelperConstants.tokenPath, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
if token.isEmpty {
    token = randomHex(32)
    try? FileManager.default.createDirectory(atPath: HelperConstants.installDir, withIntermediateDirectories: true)
    try? token.write(toFile: HelperConstants.tokenPath, atomically: true, encoding: .utf8)
    chmod(HelperConstants.installDir, 0o750)
    chown(HelperConstants.installDir, 0, adminGID())
}
// 每次启动都收紧一次，兼容旧版本装出来的 0640 令牌
secureTokenFile(HelperConstants.tokenPath)

// MARK: - 核心 + 套接字服务器

// SIGPIPE：客户端断开后向已关闭的套接字写入会直接杀掉进程（实测表现为 Helper 反复重启），必须忽略
signal(SIGPIPE, SIG_IGN)

let core = DaemonCore(token: token)
core.start()

final class SocketServer {
    let path: String
    let core: DaemonCore
    let handlerQueue = DispatchQueue(label: "com.banlance.socket.handler", attributes: .concurrent)
    var fd: Int32 = -1

    init(path: String, core: DaemonCore) { self.path = path; self.core = core }

    func start() throws {
        unlink(path)
        let s = socket(AF_UNIX, SOCK_STREAM, 0)
        guard s >= 0 else { throw NSError(domain: "banlanced", code: 1, userInfo: [NSLocalizedDescriptionKey: "socket() 失败"]) }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let ok: Bool = withUnsafeMutablePointer(to: &addr.sun_path) { p in
            p.withMemoryRebound(to: CChar.self, capacity: 104) { dst in
                path.withCString { src in
                    let len = strlen(src)
                    guard len < 103 else { return false }
                    strcpy(dst, src)
                    return true
                }
            }
        }
        guard ok else { throw NSError(domain: "banlanced", code: 2, userInfo: [NSLocalizedDescriptionKey: "套接字路径过长"]) }
        let bindResult = withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bindResult == 0 else { throw NSError(domain: "banlanced", code: 3, userInfo: [NSLocalizedDescriptionKey: "bind 失败 errno=\(errno)"]) }
        guard listen(s, 32) == 0 else { throw NSError(domain: "banlanced", code: 4, userInfo: [NSLocalizedDescriptionKey: "listen 失败"]) }
        chmod(path, 0o660)
        chown(path, 0, adminGID())
        fd = s
    }

    func run() {
        Thread.detachNewThread { [weak self] in
            guard let self else { return }
            while true {
                var clientAddr = sockaddr_un()
                var len = socklen_t(MemoryLayout<sockaddr_un>.size)
                let c = withUnsafeMutablePointer(to: &clientAddr) { p in
                    p.withMemoryRebound(to: sockaddr.self, capacity: 1) { accept(self.fd, $0, &len) }
                }
                if c < 0 { if errno == EINTR { continue }; usleep(100_000); continue }
                self.handlerQueue.async { self.handle(c) }
            }
        }
    }

    private func handle(_ c: Int32) {
        defer { close(c) }
        // 只接受 root 与当前登录用户：socket 是 0660 root:admin，光靠文件权限挡不住同机其他 admin 组进程
        var peerUID: uid_t = 0
        var peerGID: gid_t = 0
        guard getpeereid(c, &peerUID, &peerGID) == 0 else { return }
        guard peerUID == 0 || peerUID == consoleUserUID() else {
            FileHandle.standardError.write("拒绝来自 uid=\(peerUID) 的连接（仅允许 root 与当前登录用户）\n".data(using: .utf8)!)
            return
        }
        var tv = timeval(tv_sec: 6, tv_usec: 0)
        setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(c, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var buf = [UInt8]()
        var chunk = [UInt8](repeating: 0, count: 16384)
        while buf.count < 512 * 1024 {
            let n = recv(c, &chunk, chunk.count, 0)
            if n <= 0 { break }
            buf.append(contentsOf: chunk[0..<n])
            if chunk[0..<n].contains(0x0A) { break }
        }
        if let nl = buf.firstIndex(of: 0x0A) { buf = Array(buf[..<nl]) }
        guard !buf.isEmpty, let req = try? JSONDecoder().decode(HelperRequest.self, from: Data(buf)) else {
            send(HelperResponse(ok: false, error: "请求格式错误"), to: c)
            return
        }
        let resp: HelperResponse = core.queue.sync { core.handle(req) }
        send(resp, to: c)
    }

    private func send(_ resp: HelperResponse, to fd: Int32) {
        guard var data = try? JSONEncoder().encode(resp) else { return }
        data.append(0x0A)
        _ = data.withUnsafeBytes { Darwin.send(fd, $0.baseAddress, data.count, MSG_NOSIGNAL) }
    }
}

let server = SocketServer(path: HelperConstants.socketPath, core: core)
do {
    try server.start()
} catch {
    FileHandle.standardError.write("套接字服务器启动失败：\(error)\n".data(using: .utf8)!)
    core.shutdown(reason: "socket start failed")
    exit(4)
}
server.run()

// 信号处理：退出前恢复硬件默认
signal(SIGTERM, SIG_IGN)
signal(SIGINT, SIG_IGN)
signal(SIGHUP, SIG_IGN)
let signalQueue = DispatchQueue(label: "com.banlance.signals")
var signalSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT, SIGHUP] {
    let src = DispatchSource.makeSignalSource(signal: sig, queue: signalQueue)
    src.setEventHandler {
        core.shutdown(reason: "signal \(sig)")
        exit(0)
    }
    src.resume()
    signalSources.append(src)
}

dispatchMain()
