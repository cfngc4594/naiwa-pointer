# Naiwa Pointer

把 macOS 光标换成奶蛙。共 16 组日常光标（含 24 帧动态彩虹加载），内置 12 种配色，支持全局换色与单个光标混搭。

<p align="center">
  <table>
    <tr>
      <td align="center" width="150">
        <img src="docs/grid_arrow.png" width="104" alt="Arrow" /><br />
        <sub>默认箭头 · 奶黄</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_ibeam.png" width="104" alt="I-Beam" /><br />
        <sub>文本输入 · 冰蓝</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_pointing.png" width="104" alt="Pointing Hand" /><br />
        <sub>链接手指 · 蜜桃</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_notallowed.png" width="104" alt="Not Allowed" /><br />
        <sub>禁止操作 · 黑曜</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="150">
        <img src="docs/grid_openhand.png" width="104" alt="Open Hand" /><br />
        <sub>张手抓移 · 抹茶</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_closedhand.png" width="104" alt="Closed Hand" /><br />
        <sub>按住拖拽 · 芋泥</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_copy.png" width="104" alt="Drag Copy" /><br />
        <sub>拖拽复制 · 西柚</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_alias.png" width="104" alt="Make Alias" /><br />
        <sub>创建替身 · 薄荷</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="150">
        <img src="docs/grid_crosshair.png" width="104" alt="Crosshair" /><br />
        <sub>十字准星 · 薄荷</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_wait.png" width="104" alt="Wait" /><br />
        <sub>彩虹加载（动态）· 奶白</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_zoomin.png" width="104" alt="Zoom In" /><br />
        <sub>放大镜 · 莓紫</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_zoomout.png" width="104" alt="Zoom Out" /><br />
        <sub>缩小镜 · 冰蓝</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="150">
        <img src="docs/grid_resize_lr.png" width="104" alt="Resize Left-Right" /><br />
        <sub>左右缩放 · 樱桃</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_resize_ud.png" width="104" alt="Resize Up-Down" /><br />
        <sub>上下缩放 · 焦糖</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_resize_nwse.png" width="104" alt="Resize NW-SE" /><br />
        <sub>斜向缩放 ↘ · 西柚</sub>
      </td>
      <td align="center" width="150">
        <img src="docs/grid_resize_nesw.png" width="104" alt="Resize NE-SW" /><br />
        <sub>斜向缩放 ↙ · 抹茶</sub>
      </td>
    </tr>
  </table>
</p>

## 运行

需要 macOS 14+（已适配 macOS 26 Tahoe）。

```bash
./scripts/build_app.sh
open build/NaiwaPointer.app
```

> 如果之前改过系统指针颜色，先在「系统设置 → 辅助功能 → 显示 → 指针」点一下「还原颜色」再开启。
