namespace NaiwaPointer.Windows.Core;

public enum NaiwaColorPreset
{
    ClassicYellow,
    TangerineOrange,
    CoralRed,
    SakuraPink,
    BerryRose,
    GrapeViolet,
    TaroPurple,
    IndigoBlue,
    DenimBlue,
    SkyBlue,
    MintTeal,
    PineGreen,
    MatchaGreen,
    YuzuLemon,
    CocoaBrown,
    CharcoalGray,
    SunsetFlow,
    AuroraFlow,
    CandyFlow,
    RainbowFlow,
}

public readonly record struct SwatchRgb(double Red, double Green, double Blue);

internal sealed record AnimatedGradientSpec(
    double[] HueStops,
    double SaturationScale,
    double ValueScale,
    double BellySaturationScale,
    double BellyValueScale,
    double SpatialSpread,
    bool IsCyclic360);

public sealed class NaiwaColorDefinition
{
    internal NaiwaColorDefinition(string title, SwatchRgb swatch, double hue, double saturationScale,
        double valueScale, (double Saturation, double Value, double HueShift) belly,
        AnimatedGradientSpec? flow = null, SwatchRgb[]? gradientSwatch = null)
    {
        Title = title;
        Swatch = swatch;
        Hue = hue;
        SaturationScale = saturationScale;
        ValueScale = valueScale;
        Belly = belly;
        Flow = flow;
        GradientSwatch = Array.AsReadOnly(gradientSwatch ?? []);
    }

    public string Title { get; }
    public SwatchRgb Swatch { get; }
    public IReadOnlyList<SwatchRgb> GradientSwatch { get; }
    public bool IsAnimated => Flow is not null;

    internal double Hue { get; }
    internal double SaturationScale { get; }
    internal double ValueScale { get; }
    internal (double Saturation, double Value, double HueShift) Belly { get; }
    internal AnimatedGradientSpec? Flow { get; }
}

public static class NaiwaColorPresets
{
    public static IReadOnlyList<NaiwaColorPreset> All { get; } = Array.AsReadOnly(Enum.GetValues<NaiwaColorPreset>());

    // The Solid and Flow parameters match the Swift palette, including its separate belly tuning.
    private static readonly NaiwaColorDefinition[] Definitions =
    [
        new("奶黄", new(0.96, 0.76, 0.16), 42.0, 1.00, 1.00, (1.00, 1.00, 0.00)),
        new("橘子", new(0.95, 0.50, 0.20), 20.0, 0.88, 0.99, (0.45, 1.01, 0.25)),
        new("草莓", new(0.90, 0.30, 0.32), 358.0, 0.76, 0.94, (0.35, 1.02, 0.25)),
        new("樱粉", new(0.96, 0.58, 0.70), 340.0, 0.48, 1.02, (0.28, 1.03, 0.30)),
        new("树莓", new(0.82, 0.42, 0.68), 320.0, 0.52, 0.88, (0.28, 1.02, 0.25)),
        new("葡萄", new(0.62, 0.36, 0.78), 286.0, 0.58, 0.78, (0.22, 1.00, 0.20)),
        new("香芋", new(0.68, 0.56, 0.92), 266.0, 0.46, 0.95, (0.25, 1.02, 0.30)),
        new("靛蓝", new(0.44, 0.50, 0.86), 240.0, 0.54, 0.86, (0.22, 1.01, 0.18)),
        new("丹宁", new(0.30, 0.44, 0.74), 218.0, 0.62, 0.72, (0.22, 1.00, 0.15)),
        new("海盐", new(0.40, 0.72, 0.96), 202.0, 0.64, 0.98, (0.25, 1.02, 0.20)),
        new("薄荷", new(0.36, 0.82, 0.74), 168.0, 0.56, 0.92, (0.25, 1.02, 0.20)),
        new("松绿", new(0.28, 0.62, 0.46), 146.0, 0.58, 0.68, (0.25, 1.00, 0.15)),
        new("抹茶", new(0.52, 0.78, 0.40), 102.0, 0.48, 0.86, (0.32, 1.02, 0.20)),
        new("柠檬", new(0.84, 0.86, 0.28), 62.0, 0.76, 0.96, (0.38, 1.02, 0.15)),
        new("可可", new(0.60, 0.42, 0.27), 27.0, 0.58, 0.64, (0.48, 0.98, 0.10)),
        new("炭灰", new(0.34, 0.36, 0.40), 220.0, 0.10, 0.42, (0.20, 0.98, 0.05)),
        new("落日流光", new(0.97, 0.56, 0.34), 24.0, 0.76, 1.00, (0.32, 1.02, 0.22),
            new([44.0, 22.0, 358.0, 336.0], 0.76, 1.00, 0.32, 1.02, 0.35, false),
            [new(0.98, 0.78, 0.24), new(0.96, 0.48, 0.26), new(0.96, 0.56, 0.72)]),
        new("极光流光", new(0.42, 0.78, 0.86), 198.0, 0.60, 0.96, (0.24, 1.02, 0.18),
            new([162.0, 198.0, 232.0, 268.0], 0.60, 0.96, 0.24, 1.02, 0.35, false),
            [new(0.34, 0.86, 0.76), new(0.38, 0.72, 0.96), new(0.68, 0.54, 0.94)]),
        new("糖果流光", new(0.88, 0.52, 0.82), 316.0, 0.56, 0.98, (0.24, 1.02, 0.22),
            new([340.0, 312.0, 272.0, 214.0], 0.56, 0.98, 0.24, 1.02, 0.36, false),
            [new(0.98, 0.60, 0.74), new(0.80, 0.46, 0.86), new(0.44, 0.62, 0.96)]),
        new("彩虹流光", new(0.95, 0.52, 0.58), 350.0, 0.64, 0.98, (0.24, 1.02, 0.18),
            new([], 0.64, 0.98, 0.24, 1.02, 0.28, true),
            [new(0.96, 0.42, 0.46), new(0.98, 0.74, 0.26), new(0.46, 0.84, 0.52), new(0.38, 0.72, 0.96), new(0.70, 0.52, 0.94), new(0.96, 0.42, 0.46)]),
    ];

    public static NaiwaColorDefinition Describe(this NaiwaColorPreset preset)
    {
        if ((uint)preset >= (uint)Definitions.Length)
            throw new ArgumentOutOfRangeException(nameof(preset));
        return Definitions[(int)preset];
    }
}
