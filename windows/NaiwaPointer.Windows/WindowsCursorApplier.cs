using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32;
using NaiwaPointer.Windows.Core;

namespace NaiwaPointer.Windows;

internal static class WindowsCursorApplier
{
    private const string CursorKey = @"Control Panel\Cursors";
    private const string SchemeSource = "Scheme Source";
    private const uint SpiSetCursors = 0x0057;
    private const uint SpifSendChange = 0x0002;
    private const uint ImageCursor = 2;
    private const uint LoadFromFile = 0x0010;

    public static void Apply(IReadOnlyDictionary<WindowsCursorSlot, string> files)
    {
        foreach (var definition in WindowsCursorSlots.All)
        {
            if (!files.TryGetValue(definition.Slot, out string? path) || !Path.IsPathFullyQualified(path))
                throw new ArgumentException($"Missing absolute cursor path for {definition.Slot}.", nameof(files));

            // Validate with the same Windows decoder before updating any registry value.
            IntPtr cursor = LoadImage(IntPtr.Zero, path, ImageCursor, 0, 0, LoadFromFile);
            if (cursor == IntPtr.Zero)
                throw new Win32Exception(Marshal.GetLastWin32Error(), $"Windows could not load {Path.GetFileName(path)}.");
            _ = DestroyCursor(cursor);
        }

        using var key = OpenCursorKey();
        var names = WindowsCursorSlots.All.Select(slot => slot.Slot.ToString()).Append("").Append(SchemeSource);
        var previous = names.Select(name =>
        {
            object? value = key.GetValue(name, null, RegistryValueOptions.DoNotExpandEnvironmentNames);
            return (Name: name, Value: value, Kind: value is null ? RegistryValueKind.None : key.GetValueKind(name));
        }).ToArray();

        try
        {
            foreach (var definition in WindowsCursorSlots.All)
                key.SetValue(definition.Slot.ToString(), files[definition.Slot], RegistryValueKind.String);
            key.SetValue("", "Naiwa Pointer", RegistryValueKind.String);
            key.SetValue(SchemeSource, 1, RegistryValueKind.DWord);
            Reload();
        }
        catch (Exception applyError)
        {
            // Roll back only this failed write. The default mode never uses prior scheme data.
            try
            {
                foreach (var entry in previous)
                {
                    if (entry.Value is null)
                        key.DeleteValue(entry.Name, throwOnMissingValue: false);
                    else
                        key.SetValue(entry.Name, entry.Value, entry.Kind);
                }
                Reload();
            }
            catch (Exception rollbackError)
            {
                throw new AggregateException("The cursor scheme update and rollback both failed.", applyError, rollbackError);
            }
            throw;
        }
    }

    public static void RestoreSystemDefaults()
    {
        using var key = OpenCursorKey();
        foreach (var definition in WindowsCursorSlots.All)
            key.SetValue(definition.Slot.ToString(), "", RegistryValueKind.String);
        key.SetValue("", "", RegistryValueKind.String);
        key.SetValue(SchemeSource, 0, RegistryValueKind.DWord);
        Reload();
    }

    private static RegistryKey OpenCursorKey() => Registry.CurrentUser.CreateSubKey(CursorKey, writable: true)
        ?? throw new IOException($"Unable to open HKCU\\{CursorKey}.");

    private static void Reload()
    {
        if (!SystemParametersInfo(SpiSetCursors, 0, IntPtr.Zero, SpifSendChange))
            throw new Win32Exception(Marshal.GetLastWin32Error());
    }

    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", ExactSpelling = true, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SystemParametersInfo(uint action, uint parameter, IntPtr value, uint flags);

    [DllImport("user32.dll", EntryPoint = "LoadImageW", ExactSpelling = true, CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr LoadImage(IntPtr instance, string name, uint type, int width, int height, uint flags);

    [DllImport("user32.dll", ExactSpelling = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool DestroyCursor(IntPtr cursor);
}
