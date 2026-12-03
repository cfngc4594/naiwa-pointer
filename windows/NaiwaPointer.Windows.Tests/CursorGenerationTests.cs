using System.ComponentModel;
using System.Runtime.InteropServices;
using NaiwaPointer.Windows.Core;

namespace NaiwaPointer.Windows.Tests;

public sealed class CursorGenerationTests
{
    [Theory]
    [InlineData(32, 1, 32, NaiwaColorPreset.ClassicYellow, false)]
    [InlineData(48, 1, 48, NaiwaColorPreset.AuroraFlow, false)]
    [InlineData(64, 1, 64, NaiwaColorPreset.CharcoalGray, true)]
    [InlineData(96, 1, 96, NaiwaColorPreset.RainbowFlow, true)]
    [InlineData(54, 1.25, 68, NaiwaColorPreset.ClassicYellow, false)]
    [InlineData(96, 3, 256, NaiwaColorPreset.ClassicYellow, false)]
    public void GeneratesLoadableSchemesWithExpectedPresets(int logicalSize, double scale, int bitmapSize,
        NaiwaColorPreset global, bool useOverrides)
    {
        using var directory = new TestDirectory();
        var overrides = useOverrides ? new Dictionary<WindowsCursorSlot, NaiwaColorPreset>
        {
            [WindowsCursorSlot.Arrow] = NaiwaColorPreset.SunsetFlow,
            [WindowsCursorSlot.Hand] = NaiwaColorPreset.ClassicYellow,
            [WindowsCursorSlot.Wait] = NaiwaColorPreset.CandyFlow
        } : null;

        var files = new CursorGenerationService().Generate(logicalSize, global, directory.Path, overrides, displayScale: scale);
        string output = Assert.Single(Directory.GetDirectories(directory.Path));
        Assert.Equal(15, files.Count);
        Assert.Equal(15, Directory.GetFiles(output).Length);
        var settings = CursorRegistrySettings.ForNaiwa(files, logicalSize);
        Assert.Contains(("CursorBaseSize", (object)logicalSize), settings);

        foreach (var definition in WindowsCursorSlots.All)
        {
            var slot = definition.Slot;
            var preset = overrides?.GetValueOrDefault(slot, global) ?? global;
            string path = files[slot];
            Assert.Equal(output, Path.GetDirectoryName(path));
            bool flow = preset.Describe().IsAnimated;
            Assert.Equal($"{slot}.{(definition.Spins || flow ? "ani" : "cur")}", Path.GetFileName(path));

            byte[] file = File.ReadAllBytes(path);
            byte[] actualFirst = file;
            var (x, y) = definition.GetHotspot(bitmapSize, bitmapSize);
            if (definition.Spins || flow)
            {
                int[]? rates = definition.Spins ? Enumerable.Range(0, 24).Select(i => 2 + i % 2).ToArray() : null;
                byte[][] frames = CursorBinaryTests.VerifyAni(file, 24, definition.Spins ? 3 : 5, rates);
                foreach (byte[] frame in frames)
                {
                    using var image = CursorBinaryTests.VerifyCur(frame, bitmapSize, x, y);
                    Assert.Equal(0, image[0, 0].A);
                }
                actualFirst = frames[0];
                Assert.False(actualFirst.AsSpan().SequenceEqual(frames[8]));
            }
            else
            {
                using var image = CursorBinaryTests.VerifyCur(file, bitmapSize, x, y);
                Assert.Equal(0, image[0, 0].A);
            }
            // Validate the default or override preset in the file as well as its animation flag.
            using var expected = CursorSpriteRenderer.RenderFrames(slot, preset, bitmapSize).GetEnumerator();
            Assert.True(expected.MoveNext());
            byte[] first = CursorBinaryEncoder.EncodeCur(expected.Current, x, y);
            Assert.Equal(first, actualFirst);

            if (OperatingSystem.IsWindows())
                VerifyWin32Load(path);
        }
    }

    [Fact]
    public void RejectsInvalidSizeAndDoesNotPublishACancelledSet()
    {
        using var directory = new TestDirectory();
        var service = new CursorGenerationService();
        Assert.Throws<ArgumentOutOfRangeException>(() => service.Generate(31, NaiwaColorPreset.ClassicYellow, directory.Path));
        Assert.Throws<ArgumentOutOfRangeException>(() => service.Generate(97, NaiwaColorPreset.ClassicYellow, directory.Path));
        Assert.Throws<OperationCanceledException>(() => service.Generate(54, NaiwaColorPreset.ClassicYellow, directory.Path,
            cancellationToken: new CancellationToken(true)));
        Assert.Empty(Directory.GetFileSystemEntries(directory.Path));
    }

    [Fact]
    public void SizeChangesAndReappliesGetNewPathsAndKeepPreviousFilesReadable()
    {
        using var directory = new TestDirectory();
        var service = new CursorGenerationService();
        var first = service.Generate(32, NaiwaColorPreset.ClassicYellow, directory.Path);
        var resized = service.Generate(96, NaiwaColorPreset.ClassicYellow, directory.Path);
        var reapplied = service.Generate(96, NaiwaColorPreset.ClassicYellow, directory.Path);
        Assert.Equal(3, Directory.GetDirectories(directory.Path).Length);
        foreach (var definition in WindowsCursorSlots.All)
        {
            var slot = definition.Slot;
            string[] paths = [first[slot], resized[slot], reapplied[slot]];
            Assert.Equal(3, paths.Distinct(StringComparer.OrdinalIgnoreCase).Count());
            Assert.Single(paths.Select(Path.GetFileName).Distinct());
            Assert.All(paths, path => Assert.True(File.Exists(path)));
        }

        byte[] small = File.ReadAllBytes(first[WindowsCursorSlot.Arrow]);
        byte[] large = File.ReadAllBytes(resized[WindowsCursorSlot.Arrow]);
        Assert.Equal((byte)32, small[6]);
        Assert.Equal((byte)96, large[6]);
        Assert.Equal(large, File.ReadAllBytes(reapplied[WindowsCursorSlot.Arrow]));
    }

    private static void VerifyWin32Load(string path)
    {
        // Decode a file handle only. This neither displays a window nor applies a cursor scheme.
        IntPtr handle = LoadImage(IntPtr.Zero, path, 2, 0, 0, 0x0010);
        Assert.True(handle != IntPtr.Zero, $"Win32 could not load {Path.GetFileName(path)}: " +
            new Win32Exception(Marshal.GetLastWin32Error()).Message);
        _ = DestroyCursor(handle);
    }

    [DllImport("user32.dll", EntryPoint = "LoadImageW", ExactSpelling = true, CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr LoadImage(IntPtr instance, string name, uint type, int width, int height, uint flags);

    [DllImport("user32.dll", ExactSpelling = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool DestroyCursor(IntPtr cursor);

    private sealed class TestDirectory : IDisposable
    {
        public string Path { get; } = Directory.CreateTempSubdirectory("naiwa-test-").FullName;
        public void Dispose() => Directory.Delete(Path, recursive: true);
    }
}
