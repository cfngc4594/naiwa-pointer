namespace NaiwaPointer.Windows.Core;

// Enum names match the value names under HKCU\Control Panel\Cursors.
public enum WindowsCursorSlot
{
    Arrow,
    Help,
    AppStarting,
    Wait,
    Crosshair,
    IBeam,
    NWPen,
    No,
    SizeNS,
    SizeWE,
    SizeNWSE,
    SizeNESW,
    SizeAll,
    UpArrow,
    Hand
}

public sealed record CursorSlotDefinition(
    WindowsCursorSlot Slot, string Sprite, string Title, string Subtitle, double HotX, double HotY)
{
    public bool Spins => Slot == WindowsCursorSlot.Wait;

    public (int X, int Y) GetHotspot(int width, int height) =>
        (ScaleHotspot(HotX, width), ScaleHotspot(HotY, height));

    private static int ScaleHotspot(double part, int dimension)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(dimension, 1);
        int pixel = (int)Math.Round(part * dimension, MidpointRounding.AwayFromZero);
        return Math.Clamp(pixel, 0, dimension - 1);
    }
}

public static class WindowsCursorSlots
{
    public static IReadOnlyList<CursorSlotDefinition> All { get; } = Array.AsReadOnly<CursorSlotDefinition>(
    [
        new(WindowsCursorSlot.Arrow, "naiwa_arrow.png", "默认箭头", "Arrow · 日常指向", .180, .120),
        new(WindowsCursorSlot.Help, "naiwa_alias.png", "帮助选择", "Help · 获取帮助", .180, .120),
        new(WindowsCursorSlot.AppStarting, "naiwa_copy.png", "后台运行", "AppStarting · 应用启动中", .180, .120),
        new(WindowsCursorSlot.Wait, "naiwa_wait.png", "彩虹加载", "Wait · 24 帧动态转圈", .485, .485),
        new(WindowsCursorSlot.Crosshair, "naiwa_crosshair.png", "十字准星", "Crosshair · 精准选区", .365, .402),
        new(WindowsCursorSlot.IBeam, "naiwa_ibeam.png", "文本输入", "I-Beam · 编辑文字", .382, .480),
        new(WindowsCursorSlot.NWPen, "naiwa_arrow.png", "手写笔", "Pen · 手写输入", .180, .120),
        new(WindowsCursorSlot.No, "naiwa_notallowed.png", "禁止操作", "No · 不可用", .338, .482),
        new(WindowsCursorSlot.SizeNS, "naiwa_resize_ud.png", "上下缩放", "Resize ↕ · 垂直调节", .370, .422),
        new(WindowsCursorSlot.SizeWE, "naiwa_resize_lr.png", "左右缩放", "Resize ↔ · 水平调节", .435, .402),
        new(WindowsCursorSlot.SizeNWSE, "naiwa_resize_nwse.png", "斜向缩放 ↘", "Resize ⤡ · 左上右下", .420, .425),
        new(WindowsCursorSlot.SizeNESW, "naiwa_resize_nesw.png", "斜向缩放 ↙", "Resize ⤢ · 右上左下", .470, .460),
        new(WindowsCursorSlot.SizeAll, "naiwa_openhand.png", "全向移动", "Move · 移动对象", .320, .460),
        new(WindowsCursorSlot.UpArrow, "naiwa_resize_ud.png", "向上箭头", "UpArrow · 备用选择", .383, .129),
        new(WindowsCursorSlot.Hand, "naiwa_pointing.png", "链接手指", "Hand · 点击链接", .188, .188)
    ]);

    public static CursorSlotDefinition Describe(this WindowsCursorSlot slot)
    {
        if ((uint)slot >= (uint)All.Count)
            throw new ArgumentOutOfRangeException(nameof(slot));
        return All[(int)slot];
    }
}
