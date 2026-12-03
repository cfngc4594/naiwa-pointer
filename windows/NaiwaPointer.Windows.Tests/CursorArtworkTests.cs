using System.Security.Cryptography;
using NaiwaPointer.Windows.Core;
using SixLabors.ImageSharp;
using SixLabors.ImageSharp.PixelFormats;

namespace NaiwaPointer.Windows.Tests;

public sealed class CursorArtworkTests
{
    public static TheoryData<NaiwaColorPreset> Presets => new(NaiwaColorPresets.All);
    public static TheoryData<NaiwaColorPreset> FlowPresets =>
        new(NaiwaColorPresets.All.Where(preset => preset.Describe().IsAnimated));

    [Fact]
    public void AllFifteenSlotsUseTheOriginalSharedAssets()
    {
        string[] names = ["Arrow", "Help", "AppStarting", "Wait", "Crosshair", "IBeam", "NWPen", "No",
            "SizeNS", "SizeWE", "SizeNWSE", "SizeNESW", "SizeAll", "UpArrow", "Hand"];
        Assert.Equal(names, WindowsCursorSlots.All.Select(slot => slot.Slot.ToString()));
        Assert.All(WindowsCursorSlots.All, slot =>
        {
            Assert.False(string.IsNullOrWhiteSpace(slot.Title));
            Assert.InRange(slot.HotX, 0, 1);
            Assert.InRange(slot.HotY, 0, 1);
        });
        Assert.Equal((6, 4), WindowsCursorSlot.Arrow.Describe().GetHotspot(32, 32));
        Assert.Equal((37, 46), WindowsCursorSlot.IBeam.Describe().GetHotspot(96, 96));

        DirectoryInfo? directory = new(AppContext.BaseDirectory);
        while (directory is not null && !Directory.Exists(CursorAssets(directory)))
            directory = directory.Parent;
        Assert.NotNull(directory);
        IEnumerable<string> sprites = WindowsCursorSlots.All.Select(slot => slot.Sprite)
            .Concat(["naiwa_wait_back.png", "naiwa_wait_wheel.png", "naiwa_wait_hands.png"])
            .Distinct();
        foreach (string sprite in sprites)
        {
            using var original = File.OpenRead(Path.Combine(CursorAssets(directory), sprite));
            using var embedded = CursorSpriteRenderer.OpenSprite(sprite);
            Assert.Equal(SHA256.HashData(original), SHA256.HashData(embedded));
            embedded.Position = 0;
            Assert.NotNull(Image.Identify(embedded));
        }
    }

    [Fact]
    public void PaletteHasSixteenSolidsAndFourNamedFlows()
    {
        Assert.Equal(20, NaiwaColorPresets.All.Count);
        Assert.Equal(16, NaiwaColorPresets.All.Count(preset => !preset.Describe().IsAnimated));
        Assert.Equal(new[] { NaiwaColorPreset.SunsetFlow, NaiwaColorPreset.AuroraFlow,
            NaiwaColorPreset.CandyFlow, NaiwaColorPreset.RainbowFlow },
            NaiwaColorPresets.All.Where(preset => preset.Describe().IsAnimated));

        using var body = new Image<Rgba32>(1, 1, new Rgba32(245, 193, 52, 253));
        var samples = new HashSet<Rgba32>();
        foreach (var preset in NaiwaColorPresets.All)
        {
            using var tinted = body.Clone();
            NaiwaColorizer.Recolor(tinted, preset, 0.31);
            Assert.True(samples.Add(tinted[0, 0]), $"{preset} should produce its own body color.");
        }
    }

    [Theory]
    [MemberData(nameof(Presets))]
    public void RecolorPreservesAlphaEmeraldEyeAndPaleBelly(NaiwaColorPreset preset)
    {
        using var source = CursorSpriteRenderer.OpenSprite("naiwa_arrow.png");
        using var original = Image.Load<Rgba32>(source);
        using var tinted = original.Clone();
        NaiwaColorizer.Recolor(tinted, preset, 0.31);

        Assert.Equal(original[0, 0], tinted[0, 0]);
        Assert.Equal(original[552, 175], tinted[552, 175]);
        Assert.True(tinted[552, 175].G > tinted[552, 175].R);
        Assert.True(AlphaMatches(original, tinted));

        Rgba32 body = tinted[700, 225];
        Rgba32 belly = tinted[625, 560];
        Assert.True(Math.Min(belly.R, Math.Min(belly.G, belly.B)) > 200);
        Assert.True(Saturation(belly) < Saturation(body));
        if (preset == NaiwaColorPreset.ClassicYellow)
            Assert.Equal(original[700, 225], body);
        else
            Assert.NotEqual(original[700, 225], body);
    }

    [Theory]
    [MemberData(nameof(FlowPresets))]
    public void FlowHasTwentyFourDistinctFramesWithFixedTransparency(NaiwaColorPreset preset)
    {
        using var frames = CursorSpriteRenderer.RenderFrames(WindowsCursorSlot.Arrow, preset, 64).GetEnumerator();
        Assert.True(frames.MoveNext());
        using var first = frames.Current.Clone();
        var hashes = new HashSet<string> { Fingerprint(first) };
        while (frames.MoveNext())
        {
            Assert.True(AlphaMatches(first, frames.Current));
            Assert.True(hashes.Add(Fingerprint(frames.Current)));
        }
        Assert.Equal(24, hashes.Count);
    }

    [Fact]
    public void FlowUsesBothPhaseAndDiagonalPosition()
    {
        using var image = new Image<Rgba32>(16, 16, new Rgba32(245, 193, 52));
        using var wrapped = image.Clone();
        NaiwaColorizer.Recolor(image, NaiwaColorPreset.AuroraFlow, 0.25);
        NaiwaColorizer.Recolor(wrapped, NaiwaColorPreset.AuroraFlow, 1.25);
        Assert.NotEqual(image[0, 0], image[0, 15]);
        Assert.NotEqual(image[0, 0], image[15, 0]);
        Assert.Equal(Fingerprint(image), Fingerprint(wrapped));
    }

    [Theory]
    [InlineData(NaiwaColorPreset.ClassicYellow)]
    [InlineData(NaiwaColorPreset.GrapeViolet)]
    [InlineData(NaiwaColorPreset.AuroraFlow)]
    [InlineData(NaiwaColorPreset.RainbowFlow)]
    public void WaitSpinsTheWheelOverSolidAndFlowingBodies(NaiwaColorPreset preset)
    {
        const int size = 96;
        var hashes = new HashSet<string>();
        var wheelColors = new HashSet<Rgba32>();
        var bodyColors = new HashSet<Rgba32>();
        foreach (var frame in CursorSpriteRenderer.RenderFrames(WindowsCursorSlot.Wait, preset, size))
        {
            Assert.Equal(0, frame[0, 0].A);
            Assert.True(hashes.Add(Fingerprint(frame)));
            wheelColors.Add(frame[48, 34]);
            bodyColors.Add(frame[62, 19]);
        }
        Assert.Equal(24, hashes.Count);
        Assert.True(wheelColors.Count > 12);
        if (preset.Describe().IsAnimated)
            Assert.True(bodyColors.Count > 1);
        else
            Assert.Single(bodyColors);
    }

    [Fact]
    public void WaitWheelPaletteDoesNotFollowTheBodyPreset()
    {
        const int size = 96;
        using var classic = CursorSpriteRenderer.RenderFrames(WindowsCursorSlot.Wait, NaiwaColorPreset.ClassicYellow, size)
            .GetEnumerator();
        using var flow = CursorSpriteRenderer.RenderFrames(WindowsCursorSlot.Wait, NaiwaColorPreset.RainbowFlow, size)
            .GetEnumerator();
        Assert.True(classic.MoveNext());
        Assert.True(flow.MoveNext());

        Assert.NotEqual(classic.Current[62, 19], flow.Current[62, 19]);
        for (int y = 38; y < 48; y++)
            for (int x = 43; x < 53; x++)
            {
                Rgba32 solidPixel = classic.Current[x, y];
                Rgba32 flowPixel = flow.Current[x, y];
                Assert.InRange(Math.Abs(solidPixel.R - flowPixel.R), 0, 2);
                Assert.InRange(Math.Abs(solidPixel.G - flowPixel.G), 0, 2);
                Assert.InRange(Math.Abs(solidPixel.B - flowPixel.B), 0, 2);
            }
    }

    private static string CursorAssets(DirectoryInfo parent) =>
        Path.Combine(parent.FullName, "Sources", "NaiwaPointer", "Resources", "Cursors");

    private static double Saturation(Rgba32 pixel)
    {
        int max = Math.Max(pixel.R, Math.Max(pixel.G, pixel.B));
        int min = Math.Min(pixel.R, Math.Min(pixel.G, pixel.B));
        return (double)(max - min) / max;
    }

    private static bool AlphaMatches(Image<Rgba32> original, Image<Rgba32> tinted)
    {
        bool equal = true;
        original.ProcessPixelRows(tinted, (source, target) =>
        {
            for (int y = 0; equal && y < source.Height; y++)
            {
                var first = source.GetRowSpan(y);
                var second = target.GetRowSpan(y);
                for (int x = 0; equal && x < first.Length; x++)
                    equal = first[x].A == second[x].A;
            }
        });
        return equal;
    }

    private static string Fingerprint(Image<Rgba32> image)
    {
        byte[] data = new byte[image.Width * image.Height * 4];
        image.CopyPixelDataTo(data);
        return Convert.ToHexString(SHA256.HashData(data));
    }
}
