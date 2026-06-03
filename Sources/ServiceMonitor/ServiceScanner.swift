import Foundation
import Darwin

/// 负责调用 lsof 扫描监听端口的进程，并补全它们的工作目录。
enum ServiceScanner {

    /// 扫描当前用户、所有处于 LISTEN 状态的 TCP 服务，按进程聚合返回。
    static func scan() -> [Service] {
        let user = NSUserName()
        guard let raw = run("/usr/sbin/lsof",
                            ["-nP", "-a", "-iTCP", "-sTCP:LISTEN", "-u", user, "-Fpcn"])
                ?? run("/usr/bin/lsof",
                       ["-nP", "-a", "-iTCP", "-sTCP:LISTEN", "-u", user, "-Fpcn"])
        else { return [] }

        var byPid: [Int32: Service] = [:]
        var currentPid: Int32?
        var currentCmd: String = ""

        for line in raw.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let tag = line.first else { continue }
            let value = String(line.dropFirst())
            switch tag {
            case "p":
                currentPid = Int32(value)
                currentCmd = ""
            case "c":
                currentCmd = value
            case "n":
                guard let pid = currentPid, let port = port(from: value) else { continue }
                if var existing = byPid[pid] {
                    if !existing.ports.contains(port) { existing.ports.append(port) }
                    byPid[pid] = existing
                } else {
                    byPid[pid] = Service(pid: pid, command: currentCmd, ports: [port], cwd: nil)
                }
            default:
                break
            }
        }

        var services = Array(byPid.values)
        attachWorkingDirectories(&services)
        return services.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    /// 用一次 lsof 批量取回所有进程的 cwd 并回填。
    private static func attachWorkingDirectories(_ services: inout [Service]) {
        let pids = services.map { String($0.pid) }.joined(separator: ",")
        guard !pids.isEmpty,
              let raw = run("/usr/sbin/lsof", ["-a", "-d", "cwd", "-Fpn", "-p", pids])
                ?? run("/usr/bin/lsof", ["-a", "-d", "cwd", "-Fpn", "-p", pids])
        else { return }

        var cwdByPid: [Int32: String] = [:]
        var currentPid: Int32?
        for line in raw.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let tag = line.first else { continue }
            let value = String(line.dropFirst())
            if tag == "p" {
                currentPid = Int32(value)
            } else if tag == "n", let pid = currentPid {
                cwdByPid[pid] = value
            }
        }

        for i in services.indices {
            services[i].cwd = cwdByPid[services[i].pid]
        }
    }

    /// 从 lsof 的 NAME 字段（如 `*:3000`、`127.0.0.1:8080`、`[::1]:8090`）提取端口。
    private static func port(from name: String) -> Int? {
        guard let colon = name.lastIndex(of: ":") else { return nil }
        let tail = name[name.index(after: colon)...]
        let digits = tail.prefix { $0.isNumber }
        return Int(digits)
    }

    /// 发送 SIGTERM 终止进程，返回是否成功。
    @discardableResult
    static func stop(_ pid: Int32, force: Bool = false) -> Bool {
        kill(pid, force ? SIGKILL : SIGTERM) == 0
    }

    /// 进程是否仍存活（kill(pid, 0) 不发信号，只探测）。
    static func isAlive(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0
    }

    private static func run(_ launchPath: String, _ args: [String]) -> String? {
        guard FileManager.default.isExecutableFile(atPath: launchPath) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8)
    }
}
