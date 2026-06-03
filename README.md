# BarNest

> 一个小巧的 macOS 26 菜单栏工具：折叠菜单栏图标 · 查看本地服务 · 整机 CPU/内存 —— 原生 SwiftUI + Liquid Glass。

A tiny native macOS menu-bar utility: collapse menu-bar icons, see your running local services, and glance at overall CPU/RAM — built with SwiftUI and the macOS 26 Liquid Glass APIs.

<p align="center">
  <img src="assets/menubar-expanded.png" width="720" alt="展开"><br>
  <em>展开：所有图标 + BarNest 分隔条「‹」</em>
</p>
<p align="center">
  <img src="assets/menubar-collapsed.png" width="720" alt="折叠"><br>
  <em>折叠：分隔条左侧的图标被收起，菜单栏清爽</em>
</p>

---

## ✨ 功能 Features

- **折叠菜单栏** — 用「分隔条 + 撑宽」机制把不常用的第三方图标收起（Hidden Bar / iBar 同款，零权限、纯公开 API）。
- **运行中的服务** — 用 `lsof` 列出本机监听 TCP 端口的进程，显示项目目录（点击在访达定位）、端口、每进程 CPU/内存/运行时长，可一键停止（`SIGTERM`→`SIGKILL`）。
- **状态栏图标查看/触发** — 通过辅助功能 API 列出所有第三方状态栏图标，可固定常用项、点击触发（可选功能，需辅助功能权限）。
- **整机 CPU / 内存** — 底部用 mach API 实时显示整机占用。
- **Liquid Glass** — 使用 macOS 26 原生 `glassEffect` 玻璃材质，菜单栏常驻、不占 Dock。

## 🖥 环境要求 Requirements

- **macOS 26 (Tahoe) 或更高** —— 使用了 Liquid Glass（`glassEffect` / `GlassEffectContainer`），最低部署目标为 macOS 26.0。
- Apple Silicon（在 arm64 上开发与验证）。
- Xcode 命令行工具 / Swift 6.3+。

## 🚀 构建与运行 Build & Run

```bash
git clone https://github.com/Erirtt/BarNest.git
cd BarNest
bash build-app.sh        # swift build -c release，并打包成 BarNest.app
open BarNest.app
```

启动后图标在**菜单栏右侧**（不占 Dock）。`build-app.sh` 会把 `Resources/AppIcon.icns` 打进包里并做本地 ad-hoc 签名。

## 🧩 折叠用法 Usage

1. 菜单栏会出现一个 **`‹`** 分隔条。
2. **一次性设置**：按住 **⌘** 把你想隐藏的图标拖到 `‹` 的**左边**（想隐藏「全部第三方」就把 `‹` 拖到 **WiFi 图标左边**，即系统项左侧）。
3. 打开 BarNest 面板 →「状态栏」标签 → 点 **「折叠」**：`‹` 左侧的图标被收起；菜单栏出现 **`›`**，点它即可展开。状态会被记住。

折叠本身**不需要任何权限**。

---

## ⚠️ 已知缺陷与局限 Known Limitations

这些大多是 macOS 的系统级限制，并非可以简单修掉的 bug，开源前如实写明：

1. **无法「全自动」隐藏全部第三方图标。**
   折叠用的是「把自己的分隔条撑到 10000pt、从而把它左侧的图标挤出屏幕」这一公开机制。但：
   - 该机制**也会把系统图标（WiFi/电池/聚焦等）一起推出去**，所以边界位置必须精确；
   - 边界落点取决于系统项自身的内部排序值，App **无法可靠地读取或精确设置**。
   因此需要你**一次性 ⌘-拖动** `‹` 到系统项左侧（iBar / Hidden Bar 也是同样的一次性设置）。

2. **不能在面板里「勾选保留某个图标显示」。**
   要让某个图标在折叠后仍可见，必须把它移到分隔条右侧 —— 即**移动其它 App 的状态栏图标**。这只能靠合成 ⌘-拖拽（CGEvent）实现，而该手法在 **macOS 26 (Tahoe) 上已失效/极不稳定**（本项目实测 `moved=false`），故未采用。

3. **刘海屏风险。** 被推到左侧的图标可能落到刘海后面或活动 App 的菜单标题下方而**不可点击**；`NSStatusItem.isVisible` 在这种情况下仍返回 `true`，无法检测。

4. **「已隐藏 N 个」计数可能不准。** 用于读取菜单栏图标位置的私有 CGS 接口（`CGSGetProcessMenuBarWindowList`）在不同状态下返回结果不稳定，计数仅供参考。

5. **私有 API 依赖。** 读取菜单栏图标位置用到了私有 SkyLight/CGS 符号（`@_silgen_name` 绑定），**随 macOS 升级可能失效**；也因此本应用**无法上架 App Store**。

6. **状态栏「查看/触发」需要辅助功能权限**，且由于本地 **ad-hoc 签名每次重新构建都会变**，可能需要在「系统设置 ▸ 隐私与安全性 ▸ 辅助功能」里**重新授权**。折叠功能不受此影响。

7. **仅在 macOS 26.x (Tahoe) / Apple Silicon 上验证。** 低于 macOS 26 无法运行（Liquid Glass）。

8. 启动安装依赖在 `App.init()` 里触发（`MenuBarExtra` 应用的 `applicationDidFinishLaunching` 不一定触发）。

> 一句话：BarNest 的折叠是**可靠**的，但「全自动 / 面板逐个勾选」这类体验受限于 macOS，目前做不到——这也是所有沙盒菜单栏工具的共同边界。

---

## 🏗 实现概览 How it works

- **菜单栏常驻**：SwiftUI `MenuBarExtra(.window)` + `LSUIElement`。
- **折叠**：`HideController` 拥有两个 `NSStatusItem` —— `‹` 分隔条（撑宽到 10000pt 实现隐藏）与 `›` 展开按钮（折叠时显示，靠 preferred-position 固定在分隔条右侧）。
- **服务**：`lsof` 扫描 LISTEN 端口 + 第二次 `lsof` 取 cwd；`ps` 取每进程 CPU/RSS/etime。
- **整机指标**：mach `host_statistics(HOST_CPU_LOAD_INFO)` / `host_statistics64(HOST_VM_INFO64)`。
- **状态栏查看/触发**：辅助功能 API 枚举各 App 的 `AXExtrasMenuBar`，`AXPress` 触发。
- **玻璃**：`GlassEffectContainer` + `.glassEffect(.regular, in:)`，宿主窗口设为非不透明以采样桌面。

## 🙏 致谢 Acknowledgements

折叠机制参考了开源项目 [Ice](https://github.com/jordanbaird/Ice)、[Hidden Bar](https://github.com/dwarvesf/hidden)、[Dozer](https://github.com/Mortennn/Dozer) 的思路。

## 📄 许可 License

[MIT](LICENSE)
