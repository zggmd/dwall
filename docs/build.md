# 编译、安装与测试

[首页](../README.md) · [CLI 接口](cli.md) · [使用指南](usage.md)

## 免编译安装

只使用 dwall 时，直接[下载 macOS 通用版 ZIP](https://github.com/zggmd/dwall/releases/download/v0.3.0/dwall-macos-universal.zip)，按 [README 的快速开始](../README.md#快速开始) 运行即可。下文的 Swift 工具链要求仅针对源码构建和测试。

如需手动核对下载包，在存放 ZIP 的目录运行 `shasum -a 256 dwall-macos-universal.zip`，对照同一版本的 [SHA256SUMS](https://github.com/zggmd/dwall/releases/download/v0.3.0/SHA256SUMS) 中对应文件名的值。解压后也可以校验 `dwall`。两个文件的校验值不同。

临时运行时可直接从解压目录调用 `./dwall`。若需常驻、开机自启或使用 Codex 技能，建议先把程序安装到固定位置。更新时先用旧版本执行 `dwall stop`，再用新版本替换。使用独立程序也可以先执行 `./dwall autostart off` 和 `./dwall stop`，然后移除该文件。

## 环境

- macOS 14 或以上，运行壁纸需要已登录图形桌面。实测平台为 Apple Silicon，未在 Intel Mac 上验证。
- SwiftPM 清单为 tools 5.10，推荐 Swift 6 及匹配的 macOS SDK。测试使用 Swift Testing。应用没有第三方 Swift 包或系统外媒体库。
- 本次构建使用 Swift 6.4.2 和 macOS 27.2 SDK。性能采样脚本另外使用 clang 和 Python 3，不影响 CLI 的运行。

```sh
xcode-select -p
swift --version
xcrun --show-sdk-version
```

没有开发工具时，可运行 `xcode-select --install` 并按系统提示安装。

## 从源码构建

```sh
git clone https://github.com/zggmd/dwall.git
cd dwall
swift build --build-system native -c release -Xswiftc -Osize
.build/release/dwall --help
wc -c < .build/release/dwall
```

`-Osize` 偏向减小体积。生成的可执行文件可单独复制到固定位置，运行时不需要源码、测试数据或 `.build` 中的其他文件。安装脚本采用上述构建方式。本机独立 Command Line Tools 环境中，默认构建器出现过属性列表解析错误，因此脚本显式选用了 native。若新工具链不再接受该选项，可使用 `swift build -c release -Xswiftc -Osize` 并手动安装构建产物。

## 安装与更新

```sh
./scripts/install.sh
export PATH="$HOME/.local/bin:$PATH"
dwall --help
```

如需每次打开终端都能直接调用，可把上面的 PATH 设置加入自己的 shell 配置。安装脚本只写入当前用户的 `~/.local/bin/dwall`，不修改 PATH，不打开自启，也不安装 Codex 技能。若存在同名文件，先确认它是本项目的旧版本。

```sh
dwall stop
./scripts/install.sh --update
```

登录项记录可执行文件绝对路径。如果移动程序，应使用新路径再次执行 `autostart on`。从源码目录直接运行时，先把程序复制出去再清理构建目录。

若已开启[进程保活](usage.md#进程保活)，`stop` 会卸载当前任务。更新后再次执行 `set` 时，任务自动使用新程序路径。手动卸载前还应执行 `dwall keepalive off`。

## 测试

```sh
./scripts/test.sh
```

测试覆盖命令行解析、非法选项、目录筛选与排序、随机轮次、动图结束回调、静态图片保护、节能策略、多个暂停条件、配置往返、缓存路径和输出尺寸。独立开发工具环境中的脚本会显式定位 Testing.framework。单元测试不会更改桌面。

在已登录的图形会话中完成 Release 构建后，可用 `./scripts/test-keepalive.sh "$HOME/Movies/test.mp4"` 做保活集成测试。请传入本地视频的绝对路径。脚本会短暂显示第二个动态壁纸，使用独立配置、控制通道和任务名，强制结束测试进程并检查恢复、手动停止、开关切换及取消待重启任务。结束时清理测试实例。

需要验证桌面显示时，请使用自己的视频。先检查当前是否已有壁纸在播放，再依次检查桌面图标、虚拟桌面、全屏遮挡和解除遮挡。测试结束运行 `dwall stop`。手动测试会修改持久配置。性能复测方法见[测试报告](../benchmarks/README.md)。

## 卸载

```sh
./scripts/uninstall.sh
```

该脚本停止已安装的 dwall、关闭保活与登录自启并删除 `~/.local/bin/dwall`。保留播放配置、缓存、原素材及另行安装的 Codex 技能。仅对本项目的安装使用此脚本。
