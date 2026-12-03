# Naiwa Pointer

把 macOS 光标换成奶蛙。

[![Latest Release](https://img.shields.io/github/v/release/massbug/naiwa-pointer?label=Download&color=F5C242&style=flat-square)](https://github.com/massbug/naiwa-pointer/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B%20(Apple%20Silicon)-black?style=flat-square)
![Notarized](https://img.shields.io/badge/Apple-Signed%20%26%20Notarized-34C759?style=flat-square)

<div align="center">
  <table align="center">
    <tr>
      <td align="center" width="150">
        <img src="docs/grid_arrow.png" width="104" alt="Arrow" /><br />
        <sub>默认箭头 · 奶黄</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_ibeam.png" width="104" alt="I-Beam" /><br />
        <sub>文本输入 · 海盐</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_pointing.png" width="104" alt="Pointing Hand" /><br />
        <sub>链接手指 · 樱粉</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_notallowed.png" width="104" alt="Not Allowed" /><br />
        <sub>禁止操作 · 炭灰</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="150">
        <img src="docs/grid_openhand.png" width="104" alt="Open Hand" /><br />
        <sub>张手抓移 · 抹茶</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_closedhand.png" width="104" alt="Closed Hand" /><br />
        <sub>按住拖拽 · 香芋</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_copy.png" width="104" alt="Drag Copy" /><br />
        <sub>拖拽复制 · 橘子</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_alias.png" width="104" alt="Make Alias" /><br />
        <sub>创建替身 · 薄荷</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="150">
        <img src="docs/grid_crosshair.png" width="104" alt="Crosshair" /><br />
        <sub>十字准星 · 丹宁</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_wait.gif" width="104" alt="Wait" /><br />
        <sub>彩虹加载 · 柠檬</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_zoomin.png" width="104" alt="Zoom In" /><br />
        <sub>放大镜 · 树莓</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_zoomout.png" width="104" alt="Zoom Out" /><br />
        <sub>缩小镜 · 松绿</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="150">
        <img src="docs/grid_resize_lr.png" width="104" alt="Resize Left-Right" /><br />
        <sub>左右缩放 · 草莓</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_resize_ud.png" width="104" alt="Resize Up-Down" /><br />
        <sub>上下缩放 · 可可</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_resize_nwse.png" width="104" alt="Resize NW-SE" /><br />
        <sub>斜向缩放 ↘ · 葡萄</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_resize_nesw.png" width="104" alt="Resize NE-SW" /><br />
        <sub>斜向缩放 ↙ · 靛蓝</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="150">
        <img src="docs/flow_sunset_arrow.gif" width="104" alt="Sunset Flow Arrow" /><br />
        <sub>默认箭头 · 落日流光</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/flow_aurora_ibeam.gif" width="104" alt="Aurora Flow I-Beam" /><br />
        <sub>文本输入 · 极光流光</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/flow_candy_pointing.gif" width="104" alt="Candy Flow Pointing" /><br />
        <sub>链接手指 · 糖果流光</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/flow_rainbow_wait.gif" width="104" alt="Rainbow Flow Wait" /><br />
        <sub>彩虹加载 · 彩虹流光</sub>
      </td>
    </tr>
  </table>
</div>

## 界面

<p align="center">
  <img src="docs/app_preview.png" width="720" alt="Naiwa Pointer App UI" />
</p>

## 点击热区

<p align="center">
  <img src="docs/hotspots.png" width="720" alt="Cursor Hotspots Calibration" />
</p>

## 下载安装

支持 **macOS 14+（Apple Silicon，已适配 macOS 26 Tahoe）**，安装包已通过 **Apple Developer ID 签名与公证**，可直接双击安装：

1. 前往 [**GitHub Releases**](https://github.com/massbug/naiwa-pointer/releases/latest) 下载最新版 `NaiwaPointer-*-arm64.dmg`。
2. 双击打开 DMG，将 `NaiwaPointer` 拖入 `Applications` 文件夹。
3. 打开 **NaiwaPointer** 即可自动切换为奶蛙光标；随时可在主窗口右上角或顶部菜单栏一键切回「系统默认」。

> 若已自定义系统指针颜色，请先在「系统设置 → 辅助功能 → 显示 → 指针」中选择「还原颜色」，再启用应用。

## 从源码构建

```bash
./scripts/build_app.sh
open build/NaiwaPointer.app
```

如需本地打包 DMG，可运行 `./scripts/build_dmg.sh`。完整的 Developer ID 签名、公证和 GitHub Releases 发布流程见[构建与发布](docs/releasing.md)。
