---
name: dwall
description: 在 macOS 上用 dwall 把本地视频、GIF、APNG 或动态 WebP 设为桌面壁纸，按顺序或随机轮播多个文件或目录、切换主屏或副屏壁纸、暂停、恢复、停止或优化播放。Use for changing or controlling Mac desktop wallpapers, not the lock screen.
---

# dwall 动态壁纸

在 Mac 当前图形会话直接执行已请求的操作。优先用 `$HOME/.local/bin/dwall`，否则用 PATH 中的 dwall。以下用 `dwall` 代称该程序。找不到时参照 [项目安装说明](https://github.com/zggmd/dwall#快速开始)，不要执行陌生目录里的同名文件。

## 换壁纸

- 采用用户指定的本地文件，展开路径并作为独立参数引用。用户只要求从目录挑选单个文件时，按规则定位文件。没有可用素材或存在多个无法区分的候选时，先询问具体文件。
- 默认为主屏和等比铺满。指定其他屏幕时先运行 `dwall displays` 核对编号。只有明确要求所有屏幕时用 `all`，它会替换各屏幕的独立设置。
- 视频直接运行 `dwall set "$file" --display 1 --fit cover`。完整显示用 `contain`，拉伸用 `stretch`。
- 轮播使用 v0.2.0 起的原生命令 `dwall set "$file1" "$file2" --order sequential` 或 `dwall set "$directory" --order random`，按要求追加屏幕和缩放参数。默认按参数顺序或目录文件名自然排序，随机播放每轮洗牌。目录不递归，轮播自动跳过单帧图片。用 `dwall status` 核对 Playlist 模式和序号。若 `--help` 无 `--order`，请提示升级。
- 对单文件 GIF、PNG、APNG、WebP 等要求动态播放的图片，先运行本技能目录内的 `swift scripts/check-animation.swift "$file"`。仅在返回 0 后设置。单帧图片会永久更改系统壁纸，只有明确要求设置静态壁纸时才直接调用 `set`。动态壁纸的 `stop` 无法撤销静态更改。
- 用户要求节能转码时，用 `movie="$(dwall optimize "$file" --resolution 1080p --fps 24)" && dwall set "$movie"`，按需保留其屏幕和缩放参数。转码有损、静音、透明部分变黑。
- 执行后用 `dwall status` 核对目标屏幕、素材、暂停原因或播放进度。仅汇报相关文件名、目标屏幕和状态。自动暂停时说明原因，避免反复启动。静态设置后没有活动播放器属于正常情况。

## 控制

`pause`、`resume`、`stop` 作用于所有动态屏幕。`stop` 后需重新 `set` 才能启动。用户只想暂停时保留画面。按明确要求切换 `power balanced|eco|performance`、`autostart on|off` 或 `cache clear`，换壁纸本身不需要改这些设置。
