# 远行商人 · Atoll

在 Mac 的 [Atoll](https://github.com/Ebullioscopic/Atoll) 里查看《洛克王国：世界》远行商人的炫彩精灵蛋。开售时，刘海处短暂显示价格和下架时间，展开「远行商人」可以再看。

<img src="docs/preview.png" width="610" alt="在售时的远行商人面板，显示价格、限购数量、下架时间和买了按钮">

上图是一次查询结果。当前货架以插件标注的查询时间和游戏内显示为准。

**买到后点「买了！」**，当轮提醒立即关闭。重启、重新安装或同一轮再次检查都不会重复提醒。按钮只记录你已买到，不执行购买。下架后按钮和提醒会自动消失，下一轮有货会重新提醒。

## 交给 Codex 或 agy 安装

把这句话发给 Mac 上的 Agent 就可以。

> 请从 https://github.com/ZhengtongDu/atoll-roco-egg 下载并安装 Atoll 的「远行商人」插件，按 README 设置登录后启动，运行 status.sh 核对 Atoll 连接、标签页和下次检查时间。保留其他插件，不要替我点「买了！」。

### 安装步骤

需要 macOS 14.6 或更新版本及 [Atoll](https://github.com/Ebullioscopic/Atoll/releases)。已在 Atoll 3.1.0 上测试。请用当前 Mac 登录用户执行，不需要 sudo、游戏账号或 API 密钥。

1. 确认 Atoll 已安装，首次使用时完成 Atoll 自己的设置。在「设置 → 扩展」确认开启「启用第三方扩展」「允许扩展刘海体验」「显示扩展标签页」「允许交互式网页内容」和「允许扩展实时活动」。
2. 下载仓库，在仓库目录执行安装。已有仓库时可以直接在最新版本的目录内运行最后两条命令。

```bash
git clone --depth 1 https://github.com/ZhengtongDu/atoll-roco-egg.git
cd atoll-roco-egg
bash install.sh
bash status.sh
```

3. 确认输出包含 `state = running` 和 `Atoll 连接 true · 标签页 true`，再核对下次例行检查时间。展开 Atoll 可以看到「远行商人」。检查时段外出现「暂无本轮有效货架」是正常情况。请保留购买确认给用户本人操作。

**没有 Git 或开发工具时**，可以用 macOS 自带工具下载源码包和通用版。在运行脚本前可先检查内容。

```bash
folder=$(mktemp -d)
curl -fL --retry 2 https://codeload.github.com/ZhengtongDu/atoll-roco-egg/zip/refs/heads/main -o "$folder/source.zip"
ditto -x -k "$folder/source.zip" "$folder"
cd "$folder/atoll-roco-egg-main"
bash install.sh --release
bash status.sh
```

默认安装优先使用本机 Swift 编译。没有编译器时，安装器会从 [GitHub Releases](https://github.com/ZhengtongDu/atoll-roco-egg/releases) 下载支持 Apple 芯片和 Intel 的应用，核对仓库中 `release.sha256` 和本地代码签名。发布包使用临时签名，未经 Apple 公证。如果 macOS 阻止运行，请保留系统安全设置，用 Xcode Command Line Tools 从源码编译。

## 检查时间和提醒

- 按北京时间每天 **10:00、12:00、14:00、16:00、18:00、20:00** 查询。插件不会唤醒 Mac。检查时段内首次启动或唤醒只补查最近一个尚未检查的时间点。最后一轮在 20:00 这一分钟发起。
- 查询[好游快爆](https://www.onebiji.com/hykb_tools/comm/lkwgmerchant/preview.php?id=1&immgj=0)的当前货架。查询失败或货架尚未更新时，记录原因并核对[洛克王国世界 Wiki](https://rocomwiki.com/merchant)。两个来源都无法确认时会提示异常，在检查时段内最多复查三次。未确认的货架不会触发在售提醒。
- 只接受下架时间与当前轮次一致的商品，识别「炫彩蛋」和「炫彩精灵蛋」。同一轮最多提醒一次。网页更新可能有延迟，插件无法得知游戏账号的剩余购买次数。
- 按钮仅通过本机回环地址连接到插件。插件使用本机 Atoll 的 WebSocket 接口显示面板和实时活动。Atoll 退出时，已过期的货架不会在重连时补发。建议在 Atoll 内开启登录时启动。

## 更新、检查与移除

更新时在新版仓库目录重新运行 `bash install.sh`。状态与本轮确认会保留。独立应用及查询记录保存在 `~/Library/Application Support/AtollRocoEgg/`，启动项为 `~/Library/LaunchAgents/io.github.zhengtongdu.AtollRocoEgg.plist`。

| 命令 | 用途 |
| --- | --- |
| `bash status.sh` | 核对后台进程、Atoll 授权、当前货架和下次检查 |
| `bash test.sh` | 用 Swift 检查北京时间安排，在营业时查询两个真实来源，验证过期与重复提醒判断 |
| `bash build.sh --universal` | 编译两种架构，生成 `.build/AtollRocoEgg.zip` |
| `bash uninstall.sh` | 关闭本插件的提醒和标签页，移除自启动和应用，保留状态与日志 |

如果标签页没有出现，请检查 Atoll 扩展权限和标签页数量上限，然后查看 `~/Library/Application Support/AtollRocoEgg/agent.log`。如果曾移除授权，请在 Atoll 中恢复。卸载时让 Atoll 保持运行，卸载后可在扩展设置中移除 `io.github.zhengtongdu.AtollRocoEgg` 的授权。其他扩展无需改动。

这个社区工具与游戏及数据来源没有隶属关系。代码采用 [MIT 许可证](LICENSE)。
