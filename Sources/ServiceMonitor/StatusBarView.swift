import SwiftUI

struct StatusBarView: View {
    @ObservedObject var store: StatusBarStore
    @ObservedObject private var hide = HideController.shared
    @State private var showOthers = false

    var body: some View {
        VStack(spacing: 0) {
            collapseControl
            Divider().opacity(0.25)
            Group {
                if !store.trusted {
                    permissionGate
                } else if store.entries.isEmpty {
                    store.isScanning ? AnyView(scanning) : AnyView(emptyState)
                } else {
                    list
                }
            }
        }
        .onAppear { hide.refreshHiddenCount() }
    }

    /// 折叠菜单栏控制（Hidden Bar / iBar 式，零权限）。
    private var collapseControl: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: hide.collapsed ? "eye.slash.fill" : "eye.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(hide.collapsed ? AnyShapeStyle(.orange) : AnyShapeStyle(.tint))
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text("折叠菜单栏")
                        .font(.system(size: 13, weight: .semibold))
                    Text(hide.collapsed ? "已折叠（‹ 左侧图标已隐藏）" : "图标全部显示")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(hide.collapsed ? "展开" : "折叠") {
                    hide.setCollapsed(!hide.collapsed)
                }
                .buttonStyle(.glassProminent)
            }

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "hand.draw").font(.system(size: 10)).foregroundStyle(.tertiary)
                Text("边界由菜单栏里的「‹」决定——点「折叠」会把 ‹ 左边的图标收起。想隐藏全部第三方：按住 ⌘ 把 ‹ 拖到 WiFi 图标左边（系统项左侧）一次即可。折叠后菜单栏会出现「›」，点它即可展开。")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - List

    private var list: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(store.entries.count) 个状态栏图标")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(store.hasPins ? "点击触发 · ☆ 固定" : "点 ☆ 固定常用")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            ScrollView {
                LazyVStack(spacing: 4) {
                    if store.hasPins {
                        ForEach(store.pinnedEntries) { entry in
                            StatusRow(entry: entry, isPinned: true,
                                      onTrigger: { store.trigger(entry) },
                                      onPin: { store.togglePin(entry) })
                        }
                        if !store.otherEntries.isEmpty {
                            disclosure
                            if showOthers {
                                ForEach(store.otherEntries) { entry in
                                    StatusRow(entry: entry, isPinned: false,
                                              onTrigger: { store.trigger(entry) },
                                              onPin: { store.togglePin(entry) })
                                }
                            }
                        }
                    } else {
                        ForEach(store.entries) { entry in
                            StatusRow(entry: entry, isPinned: false,
                                      onTrigger: { store.trigger(entry) },
                                      onPin: { store.togglePin(entry) })
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
        }
    }

    private var disclosure: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) { showOthers.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .rotationEffect(.degrees(showOthers ? 90 : 0))
                Text("其他 \(store.otherEntries.count) 个")
                    .font(.system(size: 11, weight: .medium))
                Spacer()
            }
            .foregroundStyle(.secondary)
            .padding(.vertical, 5)
            .padding(.horizontal, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - States

    private var permissionGate: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.shield")
                .font(.system(size: 34))
                .foregroundStyle(.tint)
            Text("需要辅助功能权限")
                .font(.headline)
            Text("读取并触发其他 App 的状态栏图标，需要在系统设置里授权「服务监视器」。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Button("开启权限并打开设置") { store.requestPermission() }
                .buttonStyle(.borderedProminent)
            Button("我已授权，重新检测") { store.refresh() }
                .buttonStyle(.link)
                .font(.caption)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var scanning: some View {
        VStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text("正在扫描状态栏…")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "menubar.rectangle")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text("没有第三方状态栏图标")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("重新扫描") { store.refresh() }
                .buttonStyle(.link)
                .font(.caption)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct StatusRow: View {
    let entry: StatusBarEntry
    let isPinned: Bool
    let onTrigger: () -> Void
    let onPin: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onPin) {
                Image(systemName: isPinned ? "star.fill" : "star")
                    .font(.system(size: 11))
                    .foregroundStyle(isPinned ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary))
            }
            .buttonStyle(.plain)
            .help(isPinned ? "取消固定" : "固定")

            Button(action: onTrigger) {
                HStack(spacing: 10) {
                    if let icon = entry.appIcon {
                        Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                    } else {
                        Image(systemName: "app.dashed")
                            .frame(width: 20, height: 20)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.appName.isEmpty ? entry.title : entry.appName)
                            .font(.system(size: 12.5, weight: .medium))
                            .lineLimit(1)
                        if !entry.title.isEmpty, entry.title != entry.appName {
                            Text(entry.title)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "cursorarrow.click")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(hovering ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(hovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Color.clear))
        )
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.1), value: hovering)
    }
}
