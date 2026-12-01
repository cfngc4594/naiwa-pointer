# Naiwa Pointer

把 macOS 光标换成奶蛙。

<p align="center">
  <table>
    <tr>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_arrow.png" width="110" alt="Arrow" /><br />
        <sub>默认箭头</sub>
      </td>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_ibeam.png" width="110" alt="I-Beam" /><br />
        <sub>文本输入</sub>
      </td>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_pointing.png" width="110" alt="Pointing Hand" /><br />
        <sub>链接手指</sub>
      </td>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_notallowed.png" width="110" alt="Not Allowed" /><br />
        <sub>禁止操作</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_openhand.png" width="110" alt="Open Hand" /><br />
        <sub>张手抓移</sub>
      </td>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_closedhand.png" width="110" alt="Closed Hand" /><br />
        <sub>按住拖拽</sub>
      </td>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_copy.png" width="110" alt="Drag Copy" /><br />
        <sub>拖拽复制</sub>
      </td>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_crosshair.png" width="110" alt="Crosshair" /><br />
        <sub>十字准星</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_wait.png" width="110" alt="Wait" /><br />
        <sub>彩虹加载（动态）</sub>
      </td>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_resize_lr.png" width="110" alt="Resize Left-Right" /><br />
        <sub>左右缩放</sub>
      </td>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_resize_ud.png" width="110" alt="Resize Up-Down" /><br />
        <sub>上下缩放</sub>
      </td>
      <td align="center" width="150">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_zoomin.png" width="110" alt="Zoom In" /><br />
        <sub>放大镜</sub>
      </td>
    </tr>
  </table>
</p>

## 运行

需要 macOS 14+（已适配 macOS 26 Tahoe，内置 1024px 超清母版与 4 档 Retina 倍率注册）。

```bash
./scripts/build_app.sh
open build/NaiwaPointer.app
```

> 如果之前改过系统指针颜色，先在「系统设置 → 辅助功能 → 显示 → 指针」点一下「还原颜色」再开启。
