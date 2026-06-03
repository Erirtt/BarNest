import SwiftUI

struct ServicesView: View {
    @ObservedObject var store: ServiceStore
    @State private var pendingKill: Service?

    var body: some View {
        VStack(spacing: 0) {
            subHeader
            if store.visibleServices.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(store.visibleServices) { service in
                            ServiceRow(
                                service: service,
                                onReveal: { store.reveal(service) },
                                onStop: { withAnimation(.easeOut(duration: 0.15)) { pendingKill = service } }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                }
            }
        }
        // 面板内联确认条 —— 不能用 .confirmationDialog/.alert：MenuBarExtra(.window)
        // 弹窗失去 key 焦点会立刻关闭，导致系统确认框「点不中、一点就收回」。
        .overlay(alignment: .bottom) {
            if let service = pendingKill {
                killConfirmBar(service)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private func killConfirmBar(_ service: Service) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 1) {
                    Text("停止 “\(service.displayName)”？")
                        .font(.system(size: 13, weight: .semibold))
                    Text("向 \(service.command) (PID \(service.pid)) 发送终止信号。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                Button("取消") {
                    withAnimation(.easeOut(duration: 0.15)) { pendingKill = nil }
                }
                .buttonStyle(.glass)
                .frame(maxWidth: .infinity)

                Button("停止服务") {
                    store.terminate(service)
                    withAnimation(.easeOut(duration: 0.15)) { pendingKill = nil }
                }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .padding(12)
    }

    private var subHeader: some View {
        HStack {
            Text("\(store.visibleServices.count) 个监听服务")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Picker("", selection: $store.showAll) {
                Text("开发 \(store.devCount)").tag(false)
                Text("全部").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.mini)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text(store.showAll ? "没有监听中的服务" : "没有运行中的开发服务")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Row

private struct ServiceRow: View {
    let service: Service
    let onReveal: () -> Void
    let onStop: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(accent)
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(service.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    portBadge
                }

                Button(action: onReveal) {
                    HStack(spacing: 4) {
                        Image(systemName: "folder.fill").font(.system(size: 9))
                        Text(service.prettyPath ?? "—")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .disabled(service.cwd == nil)
                .help(service.cwd ?? "无工作目录")

                metricsLine
            }

            Spacer(minLength: 4)
            stopButton
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(hovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Color.primary.opacity(0.04)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5)
        )
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }

    @ViewBuilder
    private var metricsLine: some View {
        if service.cpu != nil || service.memMB != nil || service.uptime != nil {
            HStack(spacing: 8) {
                if let cpu = service.cpu {
                    stat("cpu", String(format: "%.0f%%", cpu))
                }
                if let mem = service.memMB {
                    stat("memorychip", mem >= 1024
                         ? String(format: "%.1fG", mem / 1024)
                         : String(format: "%.0fM", mem))
                }
                if let uptime = service.uptime {
                    stat("clock", uptime)
                }
            }
            .font(.system(size: 10))
            .foregroundStyle(.tertiary)
            .monospacedDigit()
        }
    }

    private func stat(_ symbol: String, _ value: String) -> some View {
        HStack(spacing: 2.5) {
            Image(systemName: symbol).font(.system(size: 8))
            Text(value)
        }
    }

    private var portBadge: some View {
        Text(service.portLabel)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(accent.opacity(0.14), in: Capsule())
    }

    private var stopButton: some View {
        Button(action: onStop) {
            Image(systemName: "stop.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(hovering ? .white : .red.opacity(0.55))
                .frame(width: 24, height: 24)
                .background(Color.red.opacity(hovering ? 0.95 : 0.0), in: Circle())
        }
        .buttonStyle(.plain)
        .help("停止服务")
    }

    private var accent: Color {
        let palette: [Color] = [.blue, .indigo, .purple, .teal, .green, .orange, .pink, .cyan]
        return palette[Int(abs(service.pid)) % palette.count]
    }
}
