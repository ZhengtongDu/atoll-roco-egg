# Atoll 额度显示

展开 Atoll，电量旁从上到下是 Codex 和 Antigravity（agy）。白色条表示剩余比例。鼠标移到图标上即可查看具体百分比、重置时间和最近一次查询时间。显示服务实际返回的额度窗口，5 小时在前，7 天在后。

## 安装

使用 Apple 芯片 Mac 和 macOS 14.6 或更新版本。启动 Atoll，在「设置 → 扩展」中启用第三方扩展。请先安装并登录自己使用的命令行工具。安装器会查找 codex 和 agy，记录命令路径。迁移或增装命令行工具后，请再次运行安装脚本。

以下命令都在仓库根目录运行。

| 命令 | 用途 |
| --- | --- |
| `bash install-all.sh` | 与远行商人一起安装并检查 |
| `bash quota/install.sh` | 只安装或更新额度插件 |
| `bash quota/status.sh` | 检查运行进程、Atoll 授权与最近的查询状态 |
| `bash quota/test.sh` | 从安装包执行一次本机查询，显示额度，适合排查登录或网络问题 |
| `bash quota/install.sh --source` | 使用 Xcode Command Line Tools 和 librsvg 的 rsvg-convert 从源码构建并安装 |
| `bash quota/uninstall.sh` | 移除额度程序与登录启动项，保留日志 |

只有一个工具时，相应额度仍可正常使用，状态检查会指出另一个工具缺失。若要求登录，请在本机相应工具中完成登录。请勿把登录信息发给安装助手。

## 查询与隐私

- Codex 使用本机 app-server 的 account/rateLimits/read，agy 执行内置的 /usage 命令。各工具使用自己的登录状态连接服务。插件不需要另装后台服务，也不读取账号凭据文件。
- 启动时查询一次，随后每 30 分钟更新。悬停只读内存，休眠时不唤醒 Mac。agy 临时失败后约 75 秒补查，仍失败时再等 5 分钟补查一次。保留有效的旧读数并标出时间，重置后隐藏旧百分比。
- 插件通过本机回环连接向 Atoll 请求授权，使用窗口位置和鼠标位置显示图标。无需读取屏幕图像、键盘输入或剪贴板。
- 应用、状态及日志位于 ~/Library/Application Support/AtollQuota/。登录项标识为 io.github.zhengtongdu.AtollQuota。状态只保存进程号、可用来源数、更新时间及查询结果说明。移除应用后可以在 Atoll 设置中移除该标识的授权。

代码采用 [MIT 许可证](../LICENSE)。单色图标来自 [LobeHub Icons](https://github.com/lobehub/lobe-icons) 1.107.0，保留[图标许可证](Icons/LICENSE)。
