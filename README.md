# 荒野大镖客 2 · 画质管理器

[下载 Windows 便携版](https://github.com/Hanestl/rdr2-graphics-manager/releases/latest) · [AI 与命令行指南](AGENT-CLI.md) · [反馈问题](https://github.com/Hanestl/rdr2-graphics-manager/issues)

把日常游玩和拍照用的画质分别存成方案。切换时先看清哪些选项会变，再应用到游戏。应用前会自动备份当前配置。

**Windows 11 x64** · 适配版本 37 的 UTF-8 游戏配置。将发布页的程序放进可写目录，完全退出游戏后双击打开。无需安装 Rust。

## 第一次使用

1. 完全退出游戏，双击管理器。如需手动选择安装目录，请指向包含 RDR2.exe 的文件夹。游戏运行或进程检测失败时，管理器暂停操作。
2. 用键盘方向键或行内箭头循环调档；滑轨停在两端。小圆点表示尚未保存的修改。Ctrl+F 搜索，Ctrl+Z 撤销，Ctrl+Y 重做。
3. Ctrl+S 查看本次所有修改（含自动联动），确认后保存。首次保存可在确认框中填写方案名。Esc 返回编辑，保留修改。Ctrl+Shift+S 另存为新方案。再从「方案与工具」选择应用到游戏。
4. 应用前会保留原文件的完整备份，保留当前只读状态。若预览后来源发生变化，重新读取并核对差异。恢复备份会还原该份完整 XML，并先备份当前内容。
5. 只读保护会阻止游戏保存画质变更。要在游戏里修改，先在管理器中解除保护。不要在游戏运行中操作。

## 版本与帮助

按 `F1` 打开帮助。仅在点击检查更新后查询 GitHub 最新正式版，无需提供玩家配置。关闭旧版，把新版程序放在同一目录即可沿用原有方案。移动程序时一起复制旁边的 `rdr2gm-data` 文件夹。

## 与 AI 协作

按 `F1` →「与 AI 协作」，选择均衡、流畅优先或画质优先，将提示词发给能在本机运行命令的 AI 助手。提示词含本机程序路径，管理器不会连接 AI 服务。

PowerShell：`& .\RDR2GM-0.9.0.exe agent help | Out-String` 读取内嵌指南，`help` 返回命令表。请先预览并核对差异，详见[分步示例](AGENT-CLI.md)。

## 适用范围与开发

应用方案只转移支持的画质设置。显卡描述、显示设备、分辨率和图形 API 等机器相关信息保留本机值。未识别项默认保留。原版菜单可见性与实际渲染能力可能不同；显示偏好只影响界面。程序不检测或修改第三方工具。

在 Windows 的 Rust MSVC 工具链中运行 `cargo test --locked`、`cargo clippy --locked --all-targets -- -D warnings`、`cargo build --locked --release`。发布程序由 Rust 核心和内嵌 Windows PowerShell/WPF 界面组成。

玩家制作的独立工具，与 Rockstar Games 无隶属关系。
