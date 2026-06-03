import Foundation

/// 一个正在运行的本地服务（按进程聚合，可监听多个端口）。
struct Service: Identifiable, Equatable {
    let pid: Int32
    let command: String          // lsof 报告的进程名，如 node / bun / gateway
    var ports: [Int]             // 该进程监听的全部端口
    var cwd: String?             // 进程工作目录（项目文件夹）

    var cpu: Double?             // CPU 占用百分比
    var memMB: Double?           // 常驻内存 MB
    var uptime: String?          // 运行时长，已格式化

    var id: Int32 { pid }

    /// 列表里展示的主标题：优先用工作目录的末段（项目名），否则退回进程名。
    var displayName: String {
        if let cwd, let last = URL(fileURLWithPath: cwd).lastPathComponent as String?,
           !last.isEmpty, last != "/" {
            return last
        }
        return command
    }

    /// 文件夹路径，做了 ~ 缩写，没有则为 nil。
    var prettyPath: String? {
        guard let cwd else { return nil }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if cwd == home { return "~" }
        if cwd.hasPrefix(home + "/") {
            return "~" + cwd.dropFirst(home.count)
        }
        return cwd
    }

    var portLabel: String {
        ports.sorted().map(String.init).joined(separator: " · ")
    }

    /// 是否像一个「开发服务」（用于默认过滤掉系统/桌面应用噪音）。
    var isDevService: Bool {
        let name = command.lowercased()
        for keyword in Service.devRuntimes where name.contains(keyword) {
            return true
        }
        return false
    }

    /// 根据进程名挑一个合适的 SF Symbol。
    var symbol: String {
        let name = command.lowercased()
        if name.contains("node") || name.contains("bun") || name.contains("deno") { return "hexagon.fill" }
        if name.contains("python") { return "chevron.left.forwardslash.chevron.right" }
        if name.contains("ruby") || name.contains("rails") || name.contains("puma") { return "diamond.fill" }
        if name.contains("docker") { return "shippingbox.fill" }
        if name.contains("nginx") || name.contains("caddy") || name.contains("gateway") { return "arrow.triangle.branch" }
        if name.contains("postgres") || name.contains("mysql") || name.contains("mongo") || name.contains("redis") { return "cylinder.split.1x2.fill" }
        if name.contains("java") || name.contains("go") || name.contains("php") { return "terminal.fill" }
        return "server.rack"
    }

    private static let devRuntimes: Set<String> = [
        "node", "bun", "deno", "python", "ruby", "php", "java", "dotnet",
        "rails", "puma", "unicorn", "gunicorn", "uvicorn", "hypercorn",
        "next", "vite", "webpack", "esbuild", "turbo", "nodemon", "ts-node",
        "npm", "yarn", "pnpm", "nginx", "caddy", "gateway", "cargo", "air",
        "serve", "http-server", "json-server", "mongod", "redis", "postgres",
        "mysqld", "docker", "rustc", "flask", "django", "gradle", "phpstorm",
    ]
}
