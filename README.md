# dwall

**轻量、原生的 macOS 动态壁纸命令行工具。** 将本地视频、GIF、APNG 或动态 WebP 放在桌面图标下方静音循环播放。关闭终端后仍可播放，运行 `dwall stop` 即可退出。

A native Swift CLI for animated macOS wallpapers. Per-display playback, automatic pause when hidden, and no third-party runtime dependencies.

[快速开始](#快速开始) · [使用指南](docs/usage.md) · [CLI 接口](docs/cli.md) · [编译与测试](docs/build.md) · [性能数据](benchmarks/README.md) · [Codex 技能](docs/skill.md)

## 快速开始

需要 macOS 14 或更高版本及 Swift 工具链。使用已登录的 macOS 图形桌面会话。仓库只分发源码，以下命令将程序安装到当前用户的 `~/.local/bin`。

```sh
git clone https://github.com/zggmd/dwall.git
cd dwall
./scripts/install.sh
export PATH="$HOME/.local/bin:$PATH"

# 换成自己的本地视频路径
dwall set "$HOME/Movies/ocean.mp4"
dwall status
dwall stop
```

动态壁纸通过桌面层窗口显示，原系统壁纸保留。**单帧图片会直接更换系统静态壁纸，`stop` 无法撤销。** 如果只想测试动态效果，建议从 MP4 开始。

## 常用操作

```sh
dwall displays
dwall set "$HOME/Movies/forest.mov" --display 2 --fit contain
dwall pause
dwall resume
dwall power eco
```

- 主屏默认等比铺满。可以为每块屏幕指定不同内容，或用 `--display all` 统一设置。
- 使用 AVFoundation 播放视频，使用 ImageIO 按需解码动图。兼容性由 macOS 和文件编码决定。
- 每块屏幕独立响应遮挡。持续不可见约 30 秒时释放播放器，重新可见时从头播放。电池供电时可用 `eco` 自动暂停。
- 无 Dock 图标、菜单栏或网络服务。登录自启默认关闭。

## 实测体积与能耗

M1 Max、macOS 27.2.1、arm64 Release 构建的独立可执行文件为 **551,768 字节，约 539 KiB**。实测在双屏环境中仅主屏播放，CPU 以单个核心为 100%。

| 素材 | 平均进程内存 | 平均 CPU | 进程归属功率 |
| --- | ---: | ---: | ---: |
| 1080p H.264 | 14.69 MiB | 1.73% | 9.95 mW |
| 1080p HEVC | 15.62 MiB | 1.89% | 9.74 mW |
| 4K HEVC | 16.13 MiB | 2.19% | 9.54 mW |
| 960 × 540 GIF | 24.44 MiB | 9.83% | 109.77 mW |
| 同一 GIF 转 HEVC | 22.45 MiB | 2.03% | 6.69 mW |

一小时测试包含自动暂停，进程内存峰值为 14.95 MiB。表中功率来自系统对应用进程的能耗记账，未覆盖全部解码与显示开销。整机对照测试无法单独确定壁纸增加的瓦数。详见[采样方法、测试条件与原始 CSV](benchmarks/README.md)。

对于经常循环的动图，可选择一次性转成静音 HEVC。转换有损，透明区域会变成黑色，源文件不变。

```sh
movie="$(dwall optimize "$HOME/Pictures/clouds.gif")" && dwall set "$movie"
```

## 在 Codex 中使用

安装 CLI 后运行 `./scripts/install-skill.sh`，然后在 Codex 新会话中输入下面的请求。

> 用 $dwall 把 ~/Movies/ocean.mp4 设为主屏动态壁纸，完整显示画面。

[技能安装和示例](docs/skill.md) · [技能源文件](skills/dwall/SKILL.md)

## 许可证

[MIT](LICENSE)
