using System.Numerics;
using SixLabors.ImageSharp;
using SixLabors.ImageSharp.PixelFormats;
using SixLabors.ImageSharp.Processing;

namespace NaiwaPointer.Windows.Core;

public static class CursorSpriteRenderer
{
    public const int AnimationFrameCount = 24;
    public const int WaitFramesPerSecond = 24;
    public const int FlowFramesPerSecond = 12;

    private const double WheelLeft = 0.2734;
    private const double WheelTop = 0.2471;
    private const double WheelWidth = 0.4336;

    public static Stream OpenSprite(string fileName) =>
        typeof(CursorSpriteRenderer).Assembly.GetManifestResourceStream($"NaiwaPointer.Cursors.{fileName}")
        ?? throw new FileNotFoundException("The shared cursor sprite could not be found.", fileName);

    /// <summary>Yields frames in playback order. Each frame is valid until the next iteration.</summary>
    public static IEnumerable<Image<Rgba32>> RenderFrames(WindowsCursorSlot slot, NaiwaColorPreset preset, int size,
        CancellationToken cancellationToken = default)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(size, 1);
        ArgumentOutOfRangeException.ThrowIfGreaterThan(size, 256);
        var definition = slot.Describe();
        bool flow = preset.Describe().IsAnimated;
        cancellationToken.ThrowIfCancellationRequested();

        if (definition.Spins)
        {
            foreach (var frame in RenderWait(preset, size, flow, cancellationToken))
                yield return frame;
            yield break;
        }

        using var sprite = Load(definition.Sprite);
        PrepareLayer(sprite, size, preset, flow, cancellationToken);
        if (!flow)
        {
            yield return sprite;
            yield break;
        }

        for (int i = 0; i < AnimationFrameCount; i++)
        {
            cancellationToken.ThrowIfCancellationRequested();
            using var frame = sprite.Clone();
            NaiwaColorizer.Recolor(frame, preset, (double)i / AnimationFrameCount, cancellationToken);
            yield return frame;
        }
    }

    private static IEnumerable<Image<Rgba32>> RenderWait(NaiwaColorPreset preset, int size, bool flow,
        CancellationToken cancellationToken)
    {
        using var back = Load("naiwa_wait_back.png");
        using var wheel = Load("naiwa_wait_wheel.png");
        using var hands = Load("naiwa_wait_hands.png");
        PrepareLayer(back, size, preset, flow, cancellationToken);
        PrepareLayer(hands, size, preset, flow, cancellationToken);

        // Prefilter the wheel before sampling it at a fractional center. The extra resolution keeps
        // the rim sharp through rotation without shifting the wheel by rounding its bounds.
        int wheelPixels = (int)Math.Ceiling(size * WheelWidth * 2);
        Resize(wheel, wheelPixels);
        var sampler = new WheelSampler(wheel);

        for (int i = 0; i < AnimationFrameCount; i++)
        {
            cancellationToken.ThrowIfCancellationRequested();
            double phase = (double)i / AnimationFrameCount;
            using var frame = back.Clone();
            if (flow)
                NaiwaColorizer.Recolor(frame, preset, phase, cancellationToken);

            sampler.Draw(frame, phase);
            if (flow)
            {
                using var foreground = hands.Clone();
                NaiwaColorizer.Recolor(foreground, preset, phase, cancellationToken);
                frame.Mutate(context => context.DrawImage(foreground, 1));
            }
            else
            {
                frame.Mutate(context => context.DrawImage(hands, 1));
            }
            yield return frame;
        }
    }

    private static Image<Rgba32> Load(string name)
    {
        using var stream = OpenSprite(name);
        return Image.Load<Rgba32>(stream);
    }

    private static void PrepareLayer(Image<Rgba32> layer, int size, NaiwaColorPreset preset, bool flow,
        CancellationToken cancellationToken)
    {
        // Match Swift: static colors are applied to the source, flowing colors to the scaled frame.
        if (!flow)
            NaiwaColorizer.Recolor(layer, preset, cancellationToken: cancellationToken);
        cancellationToken.ThrowIfCancellationRequested();
        Resize(layer, size);
    }

    private static void Resize(Image<Rgba32> image, int size) =>
        image.Mutate(context => context.Resize(size, size, KnownResamplers.Lanczos3));

    private sealed class WheelSampler
    {
        private readonly int width;
        private readonly Vector4[] pixels;

        public WheelSampler(Image<Rgba32> wheel)
        {
            width = wheel.Width;
            pixels = new Vector4[width * width];
            wheel.ProcessPixelRows(rows =>
            {
                for (int y = 0; y < rows.Height; y++)
                {
                    var row = rows.GetRowSpan(y);
                    for (int x = 0; x < row.Length; x++)
                        pixels[y * width + x] = Premultiply(row[x]);
                }
            });
        }

        public void Draw(Image<Rgba32> frame, double phase)
        {
            double size = frame.Width;
            double centerX = (WheelLeft + WheelWidth / 2) * size;
            double centerY = (WheelTop + WheelWidth / 2) * size;
            double scale = width / (size * WheelWidth);
            double pivot = (width - 1) / 2.0;
            var (sin, cos) = Math.SinCos(phase * Math.Tau);

            frame.ProcessPixelRows(rows =>
            {
                for (int y = 0; y < rows.Height; y++)
                {
                    double dy = (y + 0.5 - centerY) * scale;
                    var row = rows.GetRowSpan(y);
                    for (int x = 0; x < row.Length; x++)
                    {
                        double dx = (x + 0.5 - centerX) * scale;
                        double u = cos * dx + sin * dy + pivot;
                        double v = -sin * dx + cos * dy + pivot;
                        if (u <= -1 || v <= -1 || u >= width || v >= width)
                            continue;

                        int left = (int)Math.Floor(u);
                        int top = (int)Math.Floor(v);
                        float sx = (float)(u - left);
                        float sy = (float)(v - top);
                        Vector4 upper = Vector4.Lerp(GetPixel(left, top), GetPixel(left + 1, top), sx);
                        Vector4 lower = Vector4.Lerp(GetPixel(left, top + 1), GetPixel(left + 1, top + 1), sx);
                        Vector4 foreground = Vector4.Lerp(upper, lower, sy);
                        if (foreground.W > 0)
                        {
                            Vector4 result = foreground + Premultiply(row[x]) * (1 - foreground.W);
                            row[x] = new Rgba32(result.X / result.W, result.Y / result.W, result.Z / result.W, result.W);
                        }
                    }
                }
            });
        }

        private Vector4 GetPixel(int x, int y) =>
            (uint)x < (uint)width && (uint)y < (uint)width ? pixels[y * width + x] : Vector4.Zero;

        private static Vector4 Premultiply(Rgba32 pixel)
        {
            Vector4 v = pixel.ToVector4();
            return new(v.X * v.W, v.Y * v.W, v.Z * v.W, v.W);
        }
    }
}
