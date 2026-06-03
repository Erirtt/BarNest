import Foundation
import SwiftUI

@MainActor
final class ServiceStore: ObservableObject {
    @Published private(set) var services: [Service] = []
    @Published var showAll: Bool = false         // 默认只看开发服务
    @Published private(set) var isScanning: Bool = false

    private var timer: Timer?

    var visibleServices: [Service] {
        showAll ? services : services.filter { $0.isDevService }
    }

    var devCount: Int {
        services.filter { $0.isDevService }.count
    }

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        guard !isScanning else { return }
        isScanning = true
        Task.detached(priority: .userInitiated) {
            var scanned = ServiceScanner.scan()
            let metrics = MetricsProvider.fetch(pids: scanned.map { $0.pid })
            for i in scanned.indices {
                if let m = metrics[scanned[i].pid] {
                    scanned[i].cpu = m.cpu
                    scanned[i].memMB = m.memMB
                    scanned[i].uptime = m.uptime
                }
            }
            let result = scanned
            await MainActor.run {
                self.services = result
                self.isScanning = false
            }
        }
    }

    /// 终止某个服务，先 SIGTERM；短暂等待后若仍在则 SIGKILL，然后刷新。
    func terminate(_ service: Service) {
        ServiceScanner.stop(service.pid, force: false)
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            // 直接探测进程是否还活着，而不是看缓存的 services（600ms 内不会刷新）。
            if ServiceScanner.isAlive(service.pid) {
                ServiceScanner.stop(service.pid, force: true)
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
            refresh()
        }
    }

    func reveal(_ service: Service) {
        guard let cwd = service.cwd else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: cwd)])
    }
}

@MainActor
final class StatusBarStore: ObservableObject {
    @Published private(set) var entries: [StatusBarEntry] = []   // 重扫期间保留旧值，避免闪空
    @Published private(set) var trusted: Bool = StatusBarManager.isTrusted
    @Published private(set) var isScanning = false
    @Published private(set) var pinned: Set<String> = []

    private var inFlight = false
    private var needsRescan = false
    private let pinKey = "pinnedStatusBarApps"

    init() {
        pinned = Set(UserDefaults.standard.stringArray(forKey: pinKey) ?? [])
    }

    var pinnedEntries: [StatusBarEntry] { entries.filter { pinned.contains($0.pinKey) } }
    var otherEntries: [StatusBarEntry] { entries.filter { !pinned.contains($0.pinKey) } }
    var hasPins: Bool { !pinnedEntries.isEmpty }

    /// Task.detached 无法协作取消，scan() 也没有取消点，所以改为「合并」：
    /// 同一时刻只跑一次扫描，期间到来的 refresh 折叠成一次后续重扫。
    func refresh() {
        trusted = StatusBarManager.isTrusted
        guard trusted else { entries = []; return }
        if inFlight { needsRescan = true; return }

        inFlight = true
        let snapshots = StatusBarManager.snapshotApps()   // 主线程抓快照
        isScanning = true
        Task {
            let box = await Task.detached(priority: .userInitiated) {
                EntriesBox(entries: StatusBarManager.scan(snapshots: snapshots))
            }.value
            self.entries = box.entries
            self.isScanning = false
            self.inFlight = false
            if self.needsRescan { self.needsRescan = false; self.refresh() }
        }
    }

    func togglePin(_ entry: StatusBarEntry) {
        if pinned.contains(entry.pinKey) {
            pinned.remove(entry.pinKey)
        } else {
            pinned.insert(entry.pinKey)
        }
        UserDefaults.standard.set(Array(pinned), forKey: pinKey)
    }

    func requestPermission() {
        StatusBarManager.requestPermission()
    }

    func trigger(_ entry: StatusBarEntry) {
        trusted = StatusBarManager.isTrusted
        guard trusted else { entries = []; return }
        // 元素可能已失效（来源 App 已退出/重启/重建图标）→ 触发失败就重扫，移除死行。
        if !StatusBarManager.trigger(entry) {
            refresh()
        }
    }
}
