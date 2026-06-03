import AppKit
import CoreGraphics

// MARK: - 私有 SkyLight/CGS 桥接（用 @_silgen_name 解析系统符号，仅用于读取菜单栏图标位置）

typealias CGSConnectionID = Int32

@_silgen_name("CGSMainConnectionID")
func CGSMainConnectionID() -> CGSConnectionID

@_silgen_name("CGSGetScreenRectForWindow")
func CGSGetScreenRectForWindow(_ cid: CGSConnectionID, _ wid: CGWindowID, _ outRect: UnsafeMutablePointer<CGRect>) -> CGError

@_silgen_name("CGSGetProcessMenuBarWindowList")
func CGSGetProcessMenuBarWindowList(_ cid: CGSConnectionID, _ tcid: CGSConnectionID, _ count: Int32,
                                    _ list: UnsafeMutablePointer<CGWindowID>, _ outCount: UnsafeMutablePointer<Int32>) -> CGError

@_silgen_name("CGSGetWindowCount")
func CGSGetWindowCount(_ cid: CGSConnectionID, _ tcid: CGSConnectionID, _ outCount: UnsafeMutablePointer<Int32>) -> CGError

/// 只读地枚举菜单栏图标窗口及其屏幕坐标（用来统计哪些图标已被折叠条挤出屏幕）。
enum MenuBarMover {

    struct Item {
        let windowID: CGWindowID
        let frame: CGRect
        let ownerPID: pid_t
        let ownerName: String
        let bundleID: String?

        /// 苹果自带项（控制中心/时钟/聚焦/Siri 等）。
        var isSystem: Bool { bundleID?.hasPrefix("com.apple.") ?? false }
    }

    /// 读取某个菜单栏窗口的 frame（左上角原点的全局坐标）。
    static func frame(of wid: CGWindowID) -> CGRect? {
        var r = CGRect.zero
        return CGSGetScreenRectForWindow(CGSMainConnectionID(), wid, &r) == .success ? r : nil
    }

    /// 枚举所有菜单栏图标窗口及其元数据。
    static func items() -> [Item] {
        let cid = CGSMainConnectionID()
        var count: Int32 = 0
        guard CGSGetWindowCount(cid, 0, &count) == .success, count > 0 else { return [] }
        var list = [CGWindowID](repeating: 0, count: Int(count))
        var real: Int32 = 0
        guard CGSGetProcessMenuBarWindowList(cid, 0, count, &list, &real) == .success, real > 0 else { return [] }

        var result: [Item] = []
        for wid in list[..<Int(real)] {
            guard let f = frame(of: wid), f.width > 0, f.height > 0 else { continue }
            let info = ownerInfo(wid)
            let bundleID = NSRunningApplication(processIdentifier: info.pid)?.bundleIdentifier
            result.append(Item(windowID: wid, frame: f, ownerPID: info.pid, ownerName: info.name, bundleID: bundleID))
        }
        return result.sorted { $0.frame.minX < $1.frame.minX }
    }

    /// 进程归属（ownerPID / ownerName 不需要屏幕录制权限）。
    private static func ownerInfo(_ wid: CGWindowID) -> (pid: pid_t, name: String) {
        guard let arr = CGWindowListCopyWindowInfo([.optionIncludingWindow], wid) as? [[String: Any]] else {
            return (0, "?")
        }
        for info in arr where (info[kCGWindowNumber as String] as? CGWindowID) == wid {
            let pid = (info[kCGWindowOwnerPID as String] as? pid_t) ?? 0
            let name = (info[kCGWindowOwnerName as String] as? String) ?? "?"
            return (pid, name)
        }
        return (0, "?")
    }
}
