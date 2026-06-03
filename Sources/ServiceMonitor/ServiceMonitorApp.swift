import SwiftUI
import AppKit

@main
struct ServiceMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        // MenuBarExtra 应用里 applicationDidFinishLaunching 不一定触发，
        // 改为在 App 启动后用主线程任务可靠地装上折叠分隔条。
        Task { @MainActor in HideController.shared.install() }
    }

    var body: some Scene {
        MenuBarExtra {
            RootView()
        } label: {
            Image(systemName: "rectangle.3.group")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 兜底：若该回调触发，也尝试安装（install 自带幂等保护）。
        HideController.shared.install()
    }
}
