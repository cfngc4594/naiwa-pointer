using System.Collections.ObjectModel;

namespace NaiwaPointer.Windows.Core;

public sealed class CursorGenerationService
{
    public const int MinimumSize = 32;
    public const int MaximumSize = 96;
    public const int DefaultSize = 54;

    private const int JiffiesPerSecond = 60;
    private const int WaitDefaultRate = 3;
    // Alternating 2 and 3 jiffies gives the wheel its original 24 fps average.
    private static readonly int[] WaitFrameRates = Enumerable.Range(0, CursorSpriteRenderer.AnimationFrameCount)
        .Select(i => (i + 1) * JiffiesPerSecond / CursorSpriteRenderer.WaitFramesPerSecond
            - i * JiffiesPerSecond / CursorSpriteRenderer.WaitFramesPerSecond)
        .ToArray();

    /// <summary>
    /// Publishes a complete immutable set under a new path for Windows to reload. Size is the
    /// logical size at 96 DPI, and displayScale sets the bitmap resolution. The caller must keep
    /// the published directory for as long as any cursor points to it.
    /// </summary>
    public IReadOnlyDictionary<WindowsCursorSlot, string> Generate(int size, NaiwaColorPreset globalPreset,
        string targetDirectory, IReadOnlyDictionary<WindowsCursorSlot, NaiwaColorPreset>? overrides = null,
        CancellationToken cancellationToken = default, double displayScale = 1)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(size, MinimumSize);
        ArgumentOutOfRangeException.ThrowIfGreaterThan(size, MaximumSize);
        if (!double.IsFinite(displayScale) || displayScale < 1)
            throw new ArgumentOutOfRangeException(nameof(displayScale));
        int bitmapSize = (int)Math.Min(Math.Ceiling(size * displayScale), CursorBinaryEncoder.MaximumDimension);
        ArgumentException.ThrowIfNullOrWhiteSpace(targetDirectory);
        _ = globalPreset.Describe();

        var snapshot = overrides is null
            ? new Dictionary<WindowsCursorSlot, NaiwaColorPreset>()
            : new Dictionary<WindowsCursorSlot, NaiwaColorPreset>(overrides);
        foreach (var entry in snapshot)
        {
            _ = entry.Key.Describe();
            _ = entry.Value.Describe();
        }

        cancellationToken.ThrowIfCancellationRequested();
        string root = Path.GetFullPath(targetDirectory);
        string generation = Guid.NewGuid().ToString("N");
        string staging = Path.Combine(root, $".pending-{generation}");
        string published = Path.Combine(root, generation);
        var paths = new Dictionary<WindowsCursorSlot, string>(WindowsCursorSlots.All.Count);

        Directory.CreateDirectory(staging);
        try
        {
            foreach (var definition in WindowsCursorSlots.All)
            {
                cancellationToken.ThrowIfCancellationRequested();
                var slot = definition.Slot;
                NaiwaColorPreset preset = snapshot.GetValueOrDefault(slot, globalPreset);
                var (x, y) = definition.GetHotspot(bitmapSize, bitmapSize);
                byte[][] frames = CursorSpriteRenderer.RenderFrames(slot, preset, bitmapSize, cancellationToken)
                    .Select(frame => CursorBinaryEncoder.EncodeCur(frame, x, y))
                    .ToArray();

                string fileName = frames.Length == 1 ? $"{slot}.cur" : $"{slot}.ani";
                byte[] bytes = frames[0];
                if (frames.Length > 1)
                {
                    bytes = definition.Spins
                        ? CursorBinaryEncoder.EncodeAni(frames, WaitDefaultRate, WaitFrameRates)
                        : CursorBinaryEncoder.EncodeAni(frames, JiffiesPerSecond / CursorSpriteRenderer.FlowFramesPerSecond);
                }

                File.WriteAllBytes(Path.Combine(staging, fileName), bytes);
                paths.Add(slot, Path.Combine(published, fileName));
            }

            cancellationToken.ThrowIfCancellationRequested();
            Directory.Move(staging, published);
            return new ReadOnlyDictionary<WindowsCursorSlot, string>(paths);
        }
        catch
        {
            try { Directory.Delete(staging, recursive: true); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            throw;
        }
    }
}
