import SwiftUI
import AppKit

struct RootView: View {
    enum Tab: Hashable { case services, statusBar }

    @StateObject private var store = ServiceStore()
    @StateObject private var statusStore = StatusBarStore()
    @StateObject private var systemStats = SystemStatsStore()
    @State private var tab: Tab = .services

    var body: some View {
        GlassEffectContainer(spacing: 14) {
            VStack(spacing: 0) {
                header
                tabPicker
                Divider().opacity(0.25)

                Group {
                    switch tab {
                    case .services:  ServicesView(store: store)
                    case .statusBar: StatusBarView(store: statusStore)
                    }
                }

                Divider().opacity(0.25)
                SystemStatsBar(stats: systemStats)
            }
            .frame(width: 360, height: 480)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
        }
        .background(WindowConfigurator())
        .onAppear {
            HideController.shared.install()   // 兜底：若 AppDelegate 没触发，打开面板时也装一次
            store.start()
            systemStats.start()
            statusStore.refresh()
        }
        .onDisappear {
            store.stop()
            systemStats.stop()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.3.group")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tint)
            Text("BarNest")
                .font(.system(size: 14, weight: .semibold))

            Spacer()

            Button {
                store.refresh()
                statusStore.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(store.isScanning ? 360 : 0))
                    .animation(store.isScanning ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default,
                               value: store.isScanning)
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.glass)
            .help("刷新")

            Menu {
                Button("退出 BarNest") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 26, height: 26)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .buttonStyle(.glass)
            .frame(width: 26)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var tabPicker: some View {
        Picker("", selection: $tab) {
            Text("服务 \(store.services.count)").tag(Tab.services)
            Text("状态栏 \(statusStore.entries.count)").tag(Tab.statusBar)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .onChange(of: tab) { _, newValue in
            if newValue == .statusBar { statusStore.refresh() }
        }
    }
}

// MARK: - 整机 CPU / 内存 底栏

private struct SystemStatsBar: View {
    @ObservedObject var stats: SystemStatsStore

    var body: some View {
        HStack(spacing: 14) {
            gauge(
                symbol: "cpu",
                label: "CPU",
                value: stats.cpuReady ? String(format: "%.0f%%", stats.cpu) : "—",
                fraction: stats.cpu / 100,
                tint: color(for: stats.cpu / 100)
            )
            gauge(
                symbol: "memorychip",
                label: "内存",
                value: stats.memTotal > 0
                    ? "\(gb(stats.memUsed)) / \(gb(stats.memTotal)) GB"
                    : "—",
                fraction: stats.memFraction,
                tint: color(for: stats.memFraction)
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func gauge(symbol: String, label: String, value: String, fraction: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 9))
                Text(label).font(.system(size: 9, weight: .semibold))
                Spacer(minLength: 0)
                Text(value)
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
            }
            .foregroundStyle(.secondary)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule().fill(tint)
                        .frame(width: max(2, geo.size.width * min(1, max(0, fraction))))
                }
            }
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity)
    }

    private func gb(_ bytes: UInt64) -> String {
        String(format: "%.1f", Double(bytes) / 1_073_741_824)
    }

    private func color(for fraction: Double) -> Color {
        switch fraction {
        case ..<0.6:  return .green
        case ..<0.85: return .orange
        default:      return .red
        }
    }
}

/// 让 MenuBarExtra 弹窗宿主窗口非不透明，玻璃才能采样到桌面（否则是白底）。
struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = true
        }
    }
}
