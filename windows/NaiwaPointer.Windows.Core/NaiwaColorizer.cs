using SixLabors.ImageSharp;
using SixLabors.ImageSharp.PixelFormats;

namespace NaiwaPointer.Windows.Core;

public static class NaiwaColorizer
{
    private const double BaseHue = 42.0;

    /// <summary>Recolors the golden pixels in place. Phase is measured in turns.</summary>
    public static void Recolor(Image<Rgba32> image, NaiwaColorPreset preset, double phase = 0,
        CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(image);
        if (!double.IsFinite(phase))
            throw new ArgumentOutOfRangeException(nameof(phase));
        cancellationToken.ThrowIfCancellationRequested();
        if (preset == NaiwaColorPreset.ClassicYellow)
            return;

        var definition = preset.Describe();
        var flow = definition.Flow;
        var (bellySaturation, bellyValue, bellyHueShift) = definition.Belly;
        double saturationScale = definition.SaturationScale;
        double valueScale = definition.ValueScale;
        double hueRetention = 0.40;
        if (flow is not null)
        {
            bellySaturation = flow.BellySaturationScale;
            bellyValue = flow.BellyValueScale;
            bellyHueShift = 0.20;
            saturationScale = flow.SaturationScale;
            valueScale = flow.ValueScale;
            hueRetention = 0.35;
        }

        double fixedHueDelta = HueDelta(BaseHue, definition.Hue);
        double invWidth = 1.0 / Math.Max(1, image.Width - 1);
        double invHeight = 1.0 / Math.Max(1, image.Height - 1);

        image.ProcessPixelRows(rows =>
        {
            for (int y = 0; y < rows.Height; y++)
            {
                cancellationToken.ThrowIfCancellationRequested();
                double yn = y * invHeight;
                var row = rows.GetRowSpan(y);
                for (int x = 0; x < row.Length; x++)
                {
                    ref Rgba32 pixel = ref row[x];
                    if (pixel.A == 0)
                        continue;

                    // ImageSharp stores straight RGBA, so the alpha channel can stay byte-exact.
                    double red = pixel.R / 255.0;
                    double green = pixel.G / 255.0;
                    double blue = pixel.B / 255.0;
                    double value = Math.Max(red, Math.Max(green, blue));
                    double delta = value - Math.Min(red, Math.Min(green, blue));
                    double saturation = value > 0 ? delta / value : 0;
                    if (saturation < 0.06)
                        continue;

                    double hue = value == red ? (green - blue) / delta
                        : value == green ? (blue - red) / delta + 2
                        : (red - green) / delta + 4;
                    hue = Wrap(hue * 60, 360);

                    // Feather the golden hue range and leave the emerald eyes and non-gold artwork intact.
                    double hueWeight = Smoothstep(14, 24, hue) * (1 - Smoothstep(54, 66, hue));
                    double weight = hueWeight * Smoothstep(0.06, 0.14, saturation);
                    if (weight <= 0.001)
                        continue;

                    double hueDelta = fixedHueDelta;
                    if (flow is not null)
                    {
                        double spatial = (yn * 0.72 + x * invWidth * 0.28) * flow.SpatialSpread;
                        hueDelta = HueDelta(BaseHue, SampleFlowHue(flow, phase + spatial));
                    }

                    double bodyMask = Smoothstep(0.28, 0.46, saturation);
                    double newHue = Wrap(BaseHue + hueDelta * Lerp(bellyHueShift, 1, bodyMask)
                        + (hue - BaseHue) * hueRetention, 360);
                    double newSaturation = Math.Clamp(saturation * Lerp(bellySaturation, saturationScale, bodyMask), 0, 1);
                    double newValue = Math.Clamp(value * Lerp(bellyValue, valueScale, bodyMask), 0, 1);
                    var (r, g, b) = ToRgb(newHue, newSaturation, newValue);

                    pixel.R = ToByte(Lerp(red, r, weight));
                    pixel.G = ToByte(Lerp(green, g, weight));
                    pixel.B = ToByte(Lerp(blue, b, weight));
                }
            }
        });
    }

    private static double SampleFlowHue(AnimatedGradientSpec flow, double progress)
    {
        double p = Wrap(progress, 1);
        if (flow.IsCyclic360)
            return p * 360;

        double triangle = p < 0.5 ? p * 2 : (1 - p) * 2;
        double scaled = Smoothstep(0, 1, triangle) * (flow.HueStops.Length - 1);
        int i = Math.Min((int)scaled, flow.HueStops.Length - 2);
        return Wrap(flow.HueStops[i] + HueDelta(flow.HueStops[i], flow.HueStops[i + 1]) * (scaled - i), 360);
    }

    private static (double R, double G, double B) ToRgb(double hue, double saturation, double value)
    {
        double chroma = value * saturation;
        double secondary = chroma * (1 - Math.Abs(hue / 60 % 2 - 1));
        double offset = value - chroma;
        (double red, double green, double blue) = hue switch
        {
            < 60 => (chroma, secondary, 0.0),
            < 120 => (secondary, chroma, 0.0),
            < 180 => (0.0, chroma, secondary),
            < 240 => (0.0, secondary, chroma),
            < 300 => (secondary, 0.0, chroma),
            _ => (chroma, 0.0, secondary)
        };
        return (red + offset, green + offset, blue + offset);
    }

    private static double Smoothstep(double start, double end, double value)
    {
        double t = Math.Clamp((value - start) / (end - start), 0, 1);
        return t * t * (3 - 2 * t);
    }

    private static double Lerp(double from, double to, double weight) => from * (1 - weight) + to * weight;
    private static double HueDelta(double from, double to) => Wrap(to - from + 180, 360) - 180;

    private static double Wrap(double value, double period)
    {
        double remainder = value % period;
        return remainder < 0 ? remainder + period : remainder;
    }

    private static byte ToByte(double value) => (byte)Math.Clamp((int)(value * 255 + 0.5), 0, 255);
}
