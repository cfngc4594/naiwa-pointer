using System.Runtime.Versioning;
using Microsoft.Win32;
using NaiwaPointer.Windows.Core;

namespace NaiwaPointer.Windows.Tests;

public sealed class CursorRegistryTests
{
    [Theory]
    [InlineData(31, 32)]
    [InlineData(54, 54)]
    [InlineData(96, 96)]
    [InlineData(97, 96)]
    public void NaiwaPayloadIncludesEveryCursorAndClampsLogicalSize(int requested, int expected)
    {
        var paths = CursorPaths();
        var values = CursorRegistrySettings.ForNaiwa(paths, requested).ToDictionary(value => value.Name, value => value.Value);

        Assert.Equal(18, values.Count);
        Assert.Equal(expected, Assert.IsType<int>(values["CursorBaseSize"]));
        Assert.Equal("Naiwa Pointer", values[""]);
        Assert.Equal(1, values["Scheme Source"]);
        Assert.All(paths, cursor => Assert.Equal(cursor.Value, values[cursor.Key.ToString()]));
    }

    [Fact]
    public void SystemDefaultPayloadClearsTheSchemeAndResetsTheBaseSize()
    {
        var values = CursorRegistrySettings.ForSystemDefaults().ToDictionary(value => value.Name, value => value.Value);

        Assert.Equal(18, values.Count);
        Assert.Equal(32, Assert.IsType<int>(values["CursorBaseSize"]));
        Assert.Equal("", values[""]);
        Assert.Equal(0, values["Scheme Source"]);
        Assert.All(WindowsCursorSlots.All, cursor => Assert.Equal("", values[cursor.Slot.ToString()]));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("Arrow.cur")]
    public void NaiwaPayloadRejectsMissingOrRelativePaths(string? arrow)
    {
        var paths = CursorPaths();
        if (arrow is null)
            paths.Remove(WindowsCursorSlot.Arrow);
        else
            paths[WindowsCursorSlot.Arrow] = arrow;

        Assert.Throws<ArgumentException>(() => CursorRegistrySettings.ForNaiwa(paths, 64));
    }

    [Theory]
    [InlineData(null)]
    [InlineData(80)]
    public void WritesDwordBeforeReloadAndRestoresPreviousValuesOnFailure(int? previousSize)
    {
        if (OperatingSystem.IsWindows())
            VerifyRegistryRollback(previousSize);
    }

    [SupportedOSPlatform("windows")]
    private static void VerifyRegistryRollback(int? previousSize)
    {
        string subKey = $@"Software\NaiwaPointer.Tests-{Guid.NewGuid():N}";
        try
        {
            using var key = Registry.CurrentUser.CreateSubKey(subKey);
            const string oldArrow = @"%SystemRoot%\cursors\aero_arrow.cur";
            key.SetValue("Arrow", oldArrow, RegistryValueKind.ExpandString);
            if (previousSize is int size)
                key.SetValue("CursorBaseSize", size, RegistryValueKind.DWord);

            var paths = CursorPaths();
            var settings = CursorRegistrySettings.ForNaiwa(paths, 96);
            var sizes = new List<int>();
            Assert.Throws<InvalidOperationException>(() => CursorRegistrySettings.WriteAndReload(key, settings, size =>
            {
                sizes.Add(size);
                if (sizes.Count == 1)
                {
                    Assert.Equal(96, key.GetValue("CursorBaseSize"));
                    Assert.Equal(RegistryValueKind.DWord, key.GetValueKind("CursorBaseSize"));
                    Assert.Equal(paths[WindowsCursorSlot.Arrow], key.GetValue("Arrow"));
                    throw new InvalidOperationException("Simulate a failed Windows reload.");
                }
            }));
            Assert.Equal([96, previousSize ?? 32], sizes);
            Assert.Equal(previousSize, key.GetValue("CursorBaseSize"));
            Assert.Equal(oldArrow, key.GetValue("Arrow", null, RegistryValueOptions.DoNotExpandEnvironmentNames));
            Assert.Equal(RegistryValueKind.ExpandString, key.GetValueKind("Arrow"));

            CursorRegistrySettings.WriteAndReload(key, settings, sizes.Add);
            CursorRegistrySettings.WriteAndReload(key, CursorRegistrySettings.ForSystemDefaults(), sizes.Add);
            Assert.Equal([96, previousSize ?? 32, 96, 32], sizes);
            Assert.Equal(32, key.GetValue("CursorBaseSize"));
            Assert.Equal(RegistryValueKind.DWord, key.GetValueKind("CursorBaseSize"));
            Assert.Equal("", key.GetValue("Arrow"));
        }
        finally
        {
            Registry.CurrentUser.DeleteSubKeyTree(subKey, throwOnMissingSubKey: false);
        }
    }

    private static Dictionary<WindowsCursorSlot, string> CursorPaths() => WindowsCursorSlots.All.ToDictionary(
        cursor => cursor.Slot, cursor => Path.Combine(Path.GetTempPath(), $"{cursor.Slot}.cur"));
}
