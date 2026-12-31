# 用 Codex 换壁纸

[首页](../README.md) · [技能指令](../skills/dwall/SKILL.md) · [命令行接口](cli.md)

## 安装

使用 [Release 预编译版](../README.md#快速开始)时，先将 CLI 安装到 `~/.local/bin/dwall`。技能文件需要从仓库获取，Release 的二进制包只含程序和许可证。动图检查脚本需要 Swift，单独运行 CLI 不需要。

在仓库根目录执行以下命令。已装好 CLI 时跳过第一条。

```sh
./scripts/install.sh
./scripts/install-skill.sh
```

技能安装到 `$CODEX_HOME/skills/dwall`。未设置 CODEX_HOME 时使用 `~/.codex/skills/dwall`。脚本遇到同名技能会退出，避免覆盖本地定制。技能调用当前用户安装的 CLI，不需要在仓库中启动 Codex。

## 示例

新会话中可直接用自然语言描述需求，或显式输入 `$dwall`。

- 用 $dwall 把 ~/Movies/ocean.mp4 换成主屏壁纸，等比铺满。
- 用 $dwall 将 ~/Pictures/rain.webp 作为副屏动态壁纸，完整显示。
- 用 $dwall 将 ~/Pictures/clouds.gif 优化为 24 fps 的视频再设成壁纸。
- 用 $dwall 把 ~/Movies/壁纸 目录里的动态壁纸随机循环播放，两个屏幕都设置。
- 用 $dwall 将 ~/Movies/sea.mp4 和 ~/Movies/sky.mov 按顺序轮播。
- 用 $dwall 暂停动态壁纸，保留当前画面。
- 用 $dwall 停止播放，露出原桌面。

视频默认只设置主屏。技能在设置动态图片前用 Swift 和 ImageIO 检查是否包含多帧。仅在明确需要静态壁纸时设置单帧图片。所有动态屏幕共享暂停、停止和节能策略。

## 检查与移除

```sh
skill="${CODEX_HOME:-$HOME/.codex}/skills/dwall"
test -f "$skill/SKILL.md"
"$HOME/.local/bin/dwall" status
swift "$skill/scripts/check-animation.swift" "$HOME/Pictures/rain.webp"
```

最后一条只读取图片，返回 0 表示有多个可识别帧。移除技能时，仅移走上面 `skill` 指向的目录。更新前可将旧目录备份到技能目录以外，再次运行安装脚本。
