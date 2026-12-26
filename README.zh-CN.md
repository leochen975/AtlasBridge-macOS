# 🧭 AtlasBridge · 寰图

**仅聚焦 Apple 地图国际版地区切换的 macOS 本地开源实验。**

[English](README.md) · [安全边界与恢复](SECURITY.md)

寰图从 MacOverseas 的国家码处理代码中提取最小功能，不安装原应用，不使用其 Siri 桥接、证书、内核扩展或自动更新功能。它将地区检测、预演、备份、应用、恢复分开，方便审查和验证。

## 已验证

一台 Apple Silicon Mac / macOS 27.3（26C62）上，在美国网络出口下，首次国家码试验没有锁定文件，成功将综合地区记录从 CN 改为 US；地图重新加载后，用户确认可以看到地图。新资源清单中不再出现高德或中国区专用接口，SIP 和 Gatekeeper 均保持开启。这是**单设备一次验证**，并非跨版本兼容保证。

公开版在此基础上进一步删除文件加锁逻辑、隔离备份目录、增加 macOS 构建版本保护。已实际编译，检查当前国家码、完成内存预演和模拟文件写入恢复测试；未另行对真实系统执行公开版的管理员写入。

## 怎么用

需要 Mac 的 Xcode 或命令行工具。源码本地编译，无额外依赖或付费 API。

```bash
git clone https://github.com/leochen975/AtlasBridge-macOS.git
cd AtlasBridge-macOS
./build.sh
./atlasbridge inspect
./atlasbridge test
./atlasbridge preview
```

- `inspect`：只读显示综合、Wi-Fi、网络及定位的国家代码。
- `test`：使用模拟数据测试完整写入和字节级恢复，不访问真实国家码缓存。
- `preview`：在内存中预演转换为 US，不写系统。
- `apply`：用户明确同意后弹出 macOS 管理员授权，先备份原始数据，再修改国家码缓存；**不加锁**。
- `restore`：仅在相同 macOS 构建版本还原原始备份。不会删除原始备份。
- `refresh-cache`：先正常退出地图，再将当前用户的 GeoServices 缓存移动到带时间的备份文件夹，不删除。
- `demo`：原生 Apple 地图打开纽约示例视角。

确认理解风险后：

```bash
./atlasbridge apply
```

输入 YES，在系统弹窗亲自授权。保持可用的地图网络连接，退出并重新打开地图；若仍是国内配置，退出地图后可运行 `./atlasbridge refresh-cache`，再运行 `./atlasbridge demo`。请等待新的地图数据加载。

恢复：

```bash
./atlasbridge restore
```

再退出并重开地图。v0.1.0 是有意限制为一次应用/恢复的实验版本，若已有备份，拒绝覆盖。**不要删除备份强行重复尝试。**

## 安全性

- ✅ 不关 SIP、AMFI、Gatekeeper，不降低启动安全策略。
- ✅ 不安装内核扩展、根证书、后台服务，不修改 hosts、代理、DNS。
- ✅ 不做 GPS 坐标模拟，不读账号密码，不自动联网、无埋点。
- ✅ 只发布源码，由用户本地编译；授权进程执行前校验临时副本的 SHA-256。
- ✅ 备份先落盘并核验，再原子替换，并核验修改结果。文件不加锁；若权限不足或格式异常，停止操作。

⚠️ **不等于零风险。** 国家码是 macOS 私有的、系统级的定位缓存。操作可能影响国内导航、天气、News、聚焦搜索及其他地区服务，系统更新或真实定位也可能使其重新变化。请先备份系统、在升级 macOS 前恢复；如果系统拒绝写入，不要关闭安全机制。本项目未经过独立安全审计，非 Apple 官方工具。不保证任何地区、设备或 macOS 版本均可使用国际版地图，也不会让未覆盖的城市凭空拥有 3D 数据。

## 开源许可与致谢

GPL-3.0-only。国家码解析及安全文件操作来自 [MacOverseas v1.4.7](https://github.com/yushu-ing/MacOverseas/tree/v1.4.7)，其他功能已移除，感谢原项目贡献者。详见 [NOTICE.md](NOTICE.md)。寰图是独立实验工具，与 Apple 或原项目不存在官方关系。
