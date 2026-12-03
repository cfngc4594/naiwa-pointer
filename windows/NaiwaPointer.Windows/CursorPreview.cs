using System.Windows.Media;
using System.Windows.Media.Imaging;
using NaiwaPointer.Windows.Core;
using SixLabors.ImageSharp.PixelFormats;

namespace NaiwaPointer.Windows;

internal sealed record CursorPreview(NaiwaColorPreset Preset, BitmapSource[] Frames)
{
    private const int PixelSize = 128;

    public static CursorPreview Render(WindowsCursorSlot slot, NaiwaColorPreset preset,
        CancellationToken cancellationToken)
    {
        var frames = CursorSpriteRenderer.RenderFrames(slot, preset, PixelSize, cancellationToken)
            .Select(ToBitmap)
            .ToArray();
        return new(preset, frames);
    }

    private static BitmapSource ToBitmap(SixLabors.ImageSharp.Image<Rgba32> image)
    {
        byte[] pixels = new byte[image.Width * image.Height * 4];
        image.CopyPixelDataTo(pixels);
        for (int i = 0; i < pixels.Length; i += 4)
            (pixels[i], pixels[i + 2]) = (pixels[i + 2], pixels[i]);

        var source = BitmapSource.Create(image.Width, image.Height, 96, 96, PixelFormats.Bgra32, null, pixels, image.Width * 4);
        source.Freeze();
        return source;
    }
}
