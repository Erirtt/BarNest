import AppKit
import SwiftUI

/// 菜单栏“折叠”控制器（Hidden Bar / iBar 式，零权限）。
///
/// 两个自有状态项：
///  - `expander`（分隔条 ‹）：折叠时把 length 撑到 10000，把它**左侧**的图标挤出屏幕。
///  - `control`（小箭头 ›）：只在折叠时显示，点它即可展开（折叠后 ‹ 本身也在屏幕外了，
///    需要一个始终可见的展开入口）。放在分隔条右侧，避免折叠时被一起挤出去。
///
/// 边界由用户一次性 ⌘-拖动 ‹ 决定（想隐藏全部第三方就把 ‹ 拖到 WiFi 左边）。
@MainActor
final class HideController: ObservableObject {
    static let shared = HideController()

    @Published private(set) var collapsed = false
    @Published private(set) var installed = false
    @Published private(set) var hiddenCount = 0

    private var expander: NSStatusItem?
    private var control: NSStatusItem?
    private let expandedLength: CGFloat = 26
    private let collapsedLength: CGFloat = 10_000
    private let key = "barnestCollapsed"

    func install() {
        guard expander == nil else { return }

        let e = NSStatusBar.system.statusItem(withLength: expandedLength)
        e.autosaveName = "BarNestExpander"
        e.button?.target = self
        e.button?.action = #selector(collapseClicked)
        e.button?.toolTip = "BarNest 分隔条 · 点我折叠左侧图标 · 按住 ⌘ 可拖动调整边界"
        expander = e

        // 让 › 控制项落在分隔条「右侧」（低值=更靠右），折叠时它不会被一起挤出屏幕。
        UserDefaults.standard.set(250, forKey: "NSStatusItem Preferred Position BarNestControl")
        let c = NSStatusBar.system.statusItem(withLength: 24)
        c.autosaveName = "BarNestControl"
        c.button?.target = self
        c.button?.action = #selector(expandClicked)
        c.button?.toolTip = "点我展开菜单栏"
        control = c

        installed = true
        collapsed = UserDefaults.standard.bool(forKey: key)
        apply()
    }

    @objc private func collapseClicked() { setCollapsed(true) }
    @objc private func expandClicked() { setCollapsed(false) }

    func setCollapsed(_ value: Bool) {
        collapsed = value
        UserDefaults.standard.set(value, forKey: key)
        apply()
        Task { try? await Task.sleep(nanoseconds: 350_000_000); self.refreshHiddenCount() }
    }

    private func apply() {
        expander?.length = collapsed ? collapsedLength : expandedLength
        control?.isVisible = collapsed        // 只在折叠时显示 › 小箭头
        expander?.button?.image = chevron("chevron.compact.left")
        control?.button?.image = chevron("chevron.compact.right")
    }

    private func chevron(_ name: String) -> NSImage? {
        let img = NSImage(systemSymbolName: name, accessibilityDescription: "BarNest")
        img?.isTemplate = true
        return img
    }

    func refreshHiddenCount() {
        hiddenCount = MenuBarMover.items().filter { !$0.isSystem && $0.frame.minX < 0 }.count
    }
}
