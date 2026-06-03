import AppKit
import ApplicationServices

/// 一个状态栏（菜单栏右侧）图标项。持有非 Sendable 的 AXUIElement / NSImage。
struct StatusBarEntry: Identifiable {
    let id: String
    let title: String
    let appName: String
    let bundleID: String?
    let stableID: String?      // bundleURL 末段（不随语言变化），用于无 bundleID 的退路
    let appIcon: NSImage?
    let element: AXUIElement

    /// 固定（pin）用的稳定 key：跨重启不变。优先 bundleID，再退到不随语言变的
    /// 可执行包名，最后才用本地化名；保证永不为空、不会把多个匿名 App 撞成同一个 key。
    var pinKey: String {
        if let bundleID, !bundleID.isEmpty { return bundleID }
        if let stableID, !stableID.isEmpty { return "app:" + stableID }
        if !appName.isEmpty { return "name:" + appName }
        return "pid:\(id)"
    }
}

/// 主线程上抓取的 App 元数据快照，用来喂给后台扫描线程。
struct AppSnapshot: @unchecked Sendable {
    let pid: pid_t
    let name: String
    let bundleID: String?
    let stableID: String?
    let icon: NSImage?
}

/// 把后台线程产出的非 Sendable 结果安全地搬回主线程。
struct EntriesBox: @unchecked Sendable {
    let entries: [StatusBarEntry]
}

enum StatusBarManager {

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestPermission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// 在主线程抓取运行中 App 的元数据快照（icon / localizedName 只能在主线程读）。
    @MainActor
    static func snapshotApps() -> [AppSnapshot] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy != .prohibited }
            .map {
                AppSnapshot(
                    pid: $0.processIdentifier,
                    name: $0.localizedName ?? "",
                    bundleID: $0.bundleIdentifier,
                    stableID: $0.bundleURL?.lastPathComponent ?? $0.executableURL?.lastPathComponent,
                    icon: $0.icon
                )
            }
    }

    /// 后台线程：遍历快照、读取每个 App 的 AXExtrasMenuBar 图标项。
    /// 过滤掉苹果自带项（com.apple.*：控制中心/时钟/聚焦/Siri/输入法等）。
    static func scan(snapshots: [AppSnapshot]) -> [StatusBarEntry] {
        guard isTrusted else { return [] }
        var entries: [StatusBarEntry] = []

        for snap in snapshots {
            if snap.bundleID?.hasPrefix("com.apple.") == true { continue }

            let appElement = AXUIElementCreateApplication(snap.pid)
            // 限制单个 App 的 AX 应答时间，避免某个无响应 App 拖慢整次扫描。
            AXUIElementSetMessagingTimeout(appElement, 0.25)

            guard let extras = copyElement(appElement, "AXExtrasMenuBar"),
                  let items = copyChildren(extras) else { continue }

            for (index, item) in items.enumerated() {
                let label = bestLabel(of: item) ?? snap.name
                entries.append(
                    StatusBarEntry(
                        id: "\(snap.pid)-\(index)",
                        title: label,
                        appName: snap.name,
                        bundleID: snap.bundleID,
                        stableID: snap.stableID,
                        appIcon: snap.icon,
                        element: item
                    )
                )
            }
        }

        return entries.sorted {
            $0.appName.localizedCaseInsensitiveCompare($1.appName) == .orderedAscending
        }
    }

    @discardableResult
    static func trigger(_ entry: StatusBarEntry) -> Bool {
        AXUIElementPerformAction(entry.element, kAXPressAction as CFString) == .success
    }

    // MARK: - AX helpers

    private static func copyElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func copyChildren(_ element: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
              let array = value as? [AXUIElement] else { return nil }
        return array
    }

    private static func copyString(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let string = value as? String,
              !string.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return string
    }

    private static func bestLabel(of item: AXUIElement) -> String? {
        copyString(item, kAXTitleAttribute as String)
            ?? copyString(item, kAXDescriptionAttribute as String)
            ?? copyString(item, kAXHelpAttribute as String)
            ?? copyString(item, kAXIdentifierAttribute as String)
    }
}
