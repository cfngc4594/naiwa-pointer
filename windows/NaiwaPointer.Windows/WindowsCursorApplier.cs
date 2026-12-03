using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32;
using NaiwaPointer.Windows.Core;

namespace NaiwaPointer.Windows;

internal static class WindowsCursorApplier
{
    private const string CursorKey = @"Control Panel\Cursors";
    private const uint SpiSetCursors = 0x0057;
    private const uint SpiSetCursorBaseSize = 0x2029;
    private const uint SpifSendChange = 0x0002;
    private const int ErrorInvalidSpiValue = 1439;
    private const uint ImageCursor = 2;
    private const uint LoadFromFile = 0x0010;

    public static void Apply(IReadOnlyDictionary<WindowsCursorSlot, string> files, int logicalSize,
        CancellationToken cancellationToken)
    {
        var settings = CursorRegistrySettings.ForNaiwa(files, logicalSize);
        foreach (var definition in WindowsCursorSlots.All)
        {
            cancellationToken.ThrowIfCancellationRequested();
            string path = files[definition.Slot];
            // Validate with the same Windows decoder before updating any registry value.
            IntPtr cursor = LoadImage(IntPtr.Zero, path, ImageCursor, 0, 0, LoadFromFile);
            if (cursor == IntPtr.Zero)
                throw new Win32Exception(Marshal.GetLastWin32Error(), $"Windows could not load {Path.GetFileName(path)}.");
            _ = DestroyCursor(cursor);
        }

        ApplySettings(settings, cancellationToken);
    }

    public static void RestoreSystemDefaults(CancellationToken cancellationToken = default) =>
        ApplySettings(CursorRegistrySettings.ForSystemDefaults(), cancellationToken);

    private static void ApplySettings(IReadOnlyList<(string Name, object Value)> settings,
        CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        using var key = OpenCursorKey();
        CursorRegistrySettings.WriteAndReload(key, settings, Reload, cancellationToken);
    }

    public static double GetDisplayScale()
    {
        const double defaultDpi = 96;
        double scale = OperatingSystem.IsWindowsVersionAtLeast(10, 0, 14393)
            ? Math.Max(1, GetDpiForSystem() / defaultDpi)
            : 1;
        // The scheme applies across displays. Render for the highest scale currently in use.
        _ = EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (monitor, _, _, _) =>
        {
            if (GetScaleFactorForMonitor(monitor, out int percent) == 0)
                scale = Math.Max(scale, percent / 100.0);
            return true;
        }, IntPtr.Zero);
        return scale;
    }

    private static RegistryKey OpenCursorKey() => Registry.CurrentUser.CreateSubKey(CursorKey, writable: true)
        ?? throw new IOException($"Unable to open HKCU\\{CursorKey}.");

    private static void Reload(int baseSize)
    {
        // SPI_SETCURSORS alone can reuse the old in-memory size. Update the session first.
        // The size action is undocumented. Older builds can fall back to the normal scheme reload.
        if (!SystemParametersInfo(SpiSetCursorBaseSize, 0, (IntPtr)baseSize, 0))
        {
            int error = Marshal.GetLastWin32Error();
            if (error is not (0 or ErrorInvalidSpiValue))
                throw new Win32Exception(error, "Windows could not update the system cursor size.");
        }
        if (!SystemParametersInfo(SpiSetCursors, 0, IntPtr.Zero, SpifSendChange))
            throw new Win32Exception(Marshal.GetLastWin32Error());
    }

    [return: MarshalAs(UnmanagedType.Bool)]
    private delegate bool MonitorEnumProc(IntPtr monitor, IntPtr deviceContext, IntPtr rectangle, IntPtr data);

    [DllImport("user32.dll", ExactSpelling = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool EnumDisplayMonitors(IntPtr deviceContext, IntPtr bounds, MonitorEnumProc callback, IntPtr data);

    [DllImport("shcore.dll", ExactSpelling = true)]
    private static extern int GetScaleFactorForMonitor(IntPtr monitor, out int scale);

    [DllImport("user32.dll", ExactSpelling = true)]
    private static extern uint GetDpiForSystem();

    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", ExactSpelling = true, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SystemParametersInfo(uint action, uint parameter, IntPtr value, uint flags);

    [DllImport("user32.dll", EntryPoint = "LoadImageW", ExactSpelling = true, CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr LoadImage(IntPtr instance, string name, uint type, int width, int height, uint flags);

    [DllImport("user32.dll", ExactSpelling = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool DestroyCursor(IntPtr cursor);
}
