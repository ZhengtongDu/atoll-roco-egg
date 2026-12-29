# Atoll 插件 · 远行商人和 AI 额度

适用于装有 Atoll 的 Apple 芯片 Mac，包括 M2 MacBook。需要 macOS 14.6 或更新版本。两个应用均为纯 arm64，已在 Atoll 3.1.0 上测试。

| 插件 | 展开 Atoll 后的位置 | 更新时间 |
| --- | --- | --- |
| 远行商人 | 「远行商人」标签页，炫彩蛋开售时提醒 | 每天北京时间 10:00 至 20:00，每两小时一次 |
| [额度显示](quota/README.md) | 电量旁的 Codex 和 Antigravity 两个图标，悬停查看剩余比例及重置时间 | 每 30 分钟，唤醒后补查 |

## 同时安装两个插件

可以把这句话交给 Mac 上的 Codex 或 agy。

> 请从 https://github.com/ZhengtongDu/atoll-roco-egg 下载仓库，在我的 M2 MacBook 上运行 bash install-all.sh 安装远行商人和 Codex、agy 额度插件，检查登录启动、Atoll 标签页、下次检查时间和两个额度来源。保留已有设置和购买记录，不要点击「买了！」。

确认 Atoll 已启动，在「设置 → 扩展」中允许第三方扩展、刘海体验、扩展标签页、交互式网页内容和扩展实时活动。额度插件使用当前用户已安装并登录的 Codex CLI 和 agy。下载仓库后在根目录执行以下命令，无需管理员权限或编译器。

~~~bash
bash install-all.sh
~~~

安装器会校验仓库内的两个安装包、注册独立登录启动项并检查运行状态。再次执行即可更新。只检查安装包可以运行 `bash verify.sh`。安装包使用临时签名，未经 Apple 公证。如遇系统拦截，请保留系统安全设置，并按各插件说明从源码构建。

单独安装远行商人用 `bash install.sh --release`，单独安装额度插件用 `bash quota/install.sh`。两者可以独立更新和移除。

## 远行商人

在 Mac 的 [Atoll](https://github.com/Ebullioscopic/Atoll) 里查看《洛克王国：世界》远行商人的炫彩精灵蛋。开售时，刘海处短暂显示价格和下架时间，展开「远行商人」可以再看。

<img src="docs/preview.png" width="610" alt="在售时的远行商人面板，显示价格、限购数量、下架时间和买了按钮">

上图是一次查询结果。当前货架以插件标注的查询时间和游戏内显示为准。

**买到后点「买了！」**，当轮提醒立即关闭。重启、重新安装或同一轮再次检查都不会重复提醒。按钮只记录你已买到，不执行购买。下架后按钮和提醒会自动消失，下一轮有货会重新提醒。

### 单独安装远行商人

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

**没有 Git 或开发工具时**，可以用 macOS 自带工具下载仓库及 arm64 安装包。

```bash
folder=$(mktemp -d)
curl -fL --retry 2 https://codeload.github.com/ZhengtongDu/atoll-roco-egg/zip/refs/heads/main -o "$folder/source.zip"
ditto -x -k "$folder/source.zip" "$folder"
cd "$folder/atoll-roco-egg-main"
bash install.sh --release
bash status.sh
```

单独运行安装脚本时优先使用本机 Swift 编译。没有编译器时，安装器使用仓库内已校验的 arm64 包。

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
| `bash build.sh --arm64` | 从源码构建 Apple 芯片版安装包 |
| `bash uninstall.sh` | 关闭本插件的提醒和标签页，移除自启动和应用，保留状态与日志 |

如果标签页没有出现，请检查 Atoll 扩展权限和标签页数量上限，然后查看 `~/Library/Application Support/AtollRocoEgg/agent.log`。如果曾移除授权，请在 Atoll 中恢复。卸载时让 Atoll 保持运行，卸载后可在扩展设置中移除 `io.github.zhengtongdu.AtollRocoEgg` 的授权。其他扩展无需改动。

这个社区工具与游戏及数据来源没有隶属关系。代码采用 [MIT 许可证](LICENSE)。
