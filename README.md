# dwall

**轻量、原生的 macOS 动态壁纸命令行工具。** 将本地视频、GIF、APNG 或动态 WebP 放在桌面图标下方静音循环播放。关闭终端后仍可播放，运行 `dwall stop` 即可退出。

A native Swift CLI for animated macOS wallpapers. Sequential and shuffled playlists, per-display playback, automatic pause when hidden, and no third-party runtime dependencies.

[快速开始](#快速开始) · [使用指南](docs/usage.md) · [CLI 接口](docs/cli.md) · [编译与测试](docs/build.md) · [性能数据](benchmarks/README.md) · [Codex 技能](docs/skill.md)

## 快速开始

**[下载 dwall v0.3.0 通用版 ZIP](https://github.com/zggmd/dwall/releases/download/v0.3.0/dwall-macos-universal.zip)** · [直接下载可执行文件](https://github.com/zggmd/dwall/releases/download/v0.3.0/dwall) · [SHA-256 校验值](https://github.com/zggmd/dwall/releases/download/v0.3.0/SHA256SUMS) · [所有版本](https://github.com/zggmd/dwall/releases)

支持 macOS 14 及以上版本，包含 Apple Silicon 和 Intel 两种架构。运行 CLI 无需 Xcode、Swift 工具链或第三方播放器。请在已登录的 Mac 桌面中使用终端。

### 下载后直接用

解压 ZIP，在终端输入 `cd `（末尾保留空格），将解压后的文件夹拖进终端，按回车。然后运行以下命令，把示例路径换成自己的视频。

```sh
./dwall --help
./dwall set "$HOME/Movies/ocean.mp4"
./dwall status
./dwall stop
```

如果直接下载单个 `dwall` 文件，请在文件所在目录先运行 `chmod +x ./dwall`。ZIP 已保留执行权限。GitHub 自动生成的 **Source code** 压缩包只包含源码。

**首次打开** · v0.3.0 使用本地临时签名（ad hoc），未经 Apple 公证。macOS 可能提示无法验证开发者。请先核对下载来源和 SHA-256，再参阅 [Apple 安全打开 App 的说明](https://support.apple.com/zh-cn/102445)。如果提示文件已损坏、存在恶意软件或校验不符，请停止使用。

### 通过终端安装到当前用户

以下命令下载固定版本，在校验通过后安装到 `~/.local/bin/dwall`。已有旧版本时请先执行 `dwall stop`，确认可以替换同名文件。安装不需要 sudo。

```sh
(
  tmp="$(mktemp -d)" || exit 1
  trap 'rm -f "$tmp/dwall"; rmdir "$tmp"' EXIT
  cd "$tmp" &&
  curl -fL https://github.com/zggmd/dwall/releases/download/v0.3.0/dwall -o dwall &&
  echo 'cb98879a7604f342fc1290ee834e210d122ad2233b392475db1e3f0bf1f33f89  dwall' | shasum -a 256 -c - &&
  mkdir -p "$HOME/.local/bin" &&
  install -m 755 dwall "$HOME/.local/bin/dwall"
) &&
export PATH="$HOME/.local/bin:$PATH" &&
dwall --help
```

如需在新终端里直接调用 `dwall`，把上面的 PATH 设置加入 shell 配置。也可以[从源码编译、更新或卸载](docs/build.md)。

动态壁纸通过桌面层窗口显示，原系统壁纸保留。**单帧图片会直接更换系统静态壁纸，`stop` 无法撤销。** 如果只想测试动态效果，建议从 MP4 开始。

## 常用操作

```sh
dwall displays
dwall set "$HOME/Movies/forest.mov" --display 2 --fit contain
dwall set ~/Movies/ocean.mp4 ~/Movies/forest.mov --order sequential
dwall set "$HOME/Movies/壁纸" --order random --display all
dwall pause
dwall resume
dwall power eco
```

- 主屏默认等比铺满。可以为每块屏幕指定不同内容，或用 `--display all` 统一设置。
- 多文件按参数顺序循环，目录按文件名自然排序。加 `--order random` 可每轮重新洗牌。视频播完或动图播放一轮后切换，轮播跳过单帧图片。[查看轮播示例](docs/usage.md#顺序和随机轮播)
- 使用 AVFoundation 播放视频，使用 ImageIO 按需解码动图。兼容性由 macOS 和文件编码决定。
- 每块屏幕独立响应遮挡。持续不可见约 30 秒时释放播放器，重新可见时从头播放。电池供电时可用 `eco` 自动暂停。
- 无 Dock 图标、菜单栏或网络服务。登录自启默认关闭。

壁纸不动时，先用 `dwall status` 查看原因。若显示 `Paused (low power mode)`，可以接入电源并确认系统已退出低电量模式，或执行 `dwall power performance` 允许低电量模式下播放，代价是增加电池消耗。播放本地文件无需联网。

**可选保活**。使用 `dwall keepalive on` 启用，播放进程异常退出后，macOS 会按上次配置恢复壁纸。运行 `dwall keepalive status` 查看状态，运行 `dwall keepalive off` 关闭。手动 `dwall stop` 仍然有效。保活和登录自启均默认关闭。[保活与排查](docs/usage.md#进程保活)

## 实测体积与能耗

v0.3.0 通用版 ZIP 为 **276,123 字节（约 270 KiB）**，解压后的双架构可执行文件为 **681,552 字节（约 666 KiB）**。

下表为 v0.1.0 单文件测试结果，使用 M1 Max、macOS 27.2.1 上的 arm64 单架构 Release 测试版（约 539 KiB）。实测在双屏环境中仅主屏播放，CPU 以单个核心为 100%。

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

安装 CLI 后，在源码仓库根目录运行 `./scripts/install-skill.sh`，然后在 Codex 新会话中输入下面的请求。

> 用 $dwall 把 ~/Movies/ocean.mp4 设为主屏动态壁纸，完整显示画面。

[技能安装和示例](docs/skill.md) · [技能源文件](skills/dwall/SKILL.md)

## 许可证

[MIT](LICENSE)
