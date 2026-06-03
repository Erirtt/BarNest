import Foundation

/// 用 `ps` 批量取回进程的 CPU / 内存 / 运行时长。
enum MetricsProvider {

    struct Metrics {
        let cpu: Double
        let memMB: Double
        let uptime: String
    }

    static func fetch(pids: [Int32]) -> [Int32: Metrics] {
        guard !pids.isEmpty else { return [:] }
        let list = pids.map(String.init).joined(separator: ",")
        guard let raw = run("/bin/ps", ["-o", "pid=,%cpu=,rss=,etime=", "-p", list]) else { return [:] }

        var result: [Int32: Metrics] = [:]
        for line in raw.split(separator: "\n") {
            let cols = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard cols.count >= 4,
                  let pid = Int32(cols[0]),
                  let cpu = Double(cols[1]),
                  let rssKB = Double(cols[2]) else { continue }
            let etime = cols[3]
            result[pid] = Metrics(
                cpu: cpu,
                memMB: rssKB / 1024.0,
                uptime: prettyUptime(etime)
            )
        }
        return result
    }

    /// 把 ps 的 etime（[[dd-]hh:]mm:ss）转成「2时13分 / 3天5时 / 45分」这类可读形式。
    static func prettyUptime(_ etime: String) -> String {
        var days = 0
        var rest = etime
        if let dash = etime.firstIndex(of: "-") {
            days = Int(etime[..<dash]) ?? 0
            rest = String(etime[etime.index(after: dash)...])
        }
        let parts = rest.split(separator: ":").map { Int($0) ?? 0 }
        var h = 0, m = 0, s = 0
        switch parts.count {
        case 3: h = parts[0]; m = parts[1]; s = parts[2]
        case 2: m = parts[0]; s = parts[1]
        case 1: s = parts[0]
        default: break
        }
        if days > 0 { return "\(days)天\(h)时" }
        if h > 0 { return "\(h)时\(m)分" }
        if m > 0 { return "\(m)分" }
        return "\(s)秒"
    }

    private static func run(_ launchPath: String, _ args: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8)
    }
}
