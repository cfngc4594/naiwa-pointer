# Naiwa Pointer

把 macOS 光标换成奶蛙。

<p align="center">
  <table>
    <tr>
      <td align="center" width="160">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_arrow.png" width="120" alt="Arrow" /><br />
        <sub>默认箭头</sub>
      </td>
      <td align="center" width="160">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_ibeam.png" width="120" alt="I-Beam" /><br />
        <sub>文本输入</sub>
      </td>
      <td align="center" width="160">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_pointing.png" width="120" alt="Pointing Hand" /><br />
        <sub>链接手指</sub>
      </td>
      <td align="center" width="160">
        <img src="Sources/NaiwaPointer/Resources/Cursors/naiwa_notallowed.png" width="120" alt="Not Allowed" /><br />
        <sub>禁止操作</sub>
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
