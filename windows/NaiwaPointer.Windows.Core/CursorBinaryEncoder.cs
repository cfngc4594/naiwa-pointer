using System.Text;
using SixLabors.ImageSharp;
using SixLabors.ImageSharp.Formats.Png;
using SixLabors.ImageSharp.PixelFormats;

namespace NaiwaPointer.Windows.Core;

public static class CursorBinaryEncoder
{
    internal const int MaximumDimension = 256;

    private const int CurPayloadOffset = 22;
    private const uint AF_ICON = 1;

    public static byte[] EncodeCur(Image<Rgba32> image, int hotX, int hotY)
    {
        ArgumentNullException.ThrowIfNull(image);
        ArgumentOutOfRangeException.ThrowIfGreaterThan(image.Width, MaximumDimension);
        ArgumentOutOfRangeException.ThrowIfGreaterThan(image.Height, MaximumDimension);

        using var buffer = new MemoryStream();
        using var writer = new BinaryWriter(buffer, Encoding.ASCII, leaveOpen: true);
        writer.Write((ushort)0);
        writer.Write((ushort)2);
        writer.Write((ushort)1);

        writer.Write((byte)(image.Width % MaximumDimension)); // A zero dimension encodes 256 pixels.
        writer.Write((byte)(image.Height % MaximumDimension));
        writer.Write((byte)0); // No palette.
        writer.Write((byte)0);
        writer.Write((ushort)Math.Clamp(hotX, 0, image.Width - 1));
        writer.Write((ushort)Math.Clamp(hotY, 0, image.Height - 1));
        writer.Write(0u); // Patched after PNG encoding.
        writer.Write((uint)CurPayloadOffset);

        image.Save(buffer, new PngEncoder
        {
            BitDepth = PngBitDepth.Bit8,
            ColorType = PngColorType.RgbWithAlpha,
            CompressionLevel = PngCompressionLevel.Level1,
            SkipMetadata = true
        });

        buffer.Position = 14;
        writer.Write(checked((uint)(buffer.Length - CurPayloadOffset)));
        return buffer.ToArray();
    }

    /// <summary>Encodes an ANI where each sequential step shows one complete CUR frame.</summary>
    public static byte[] EncodeAni(IReadOnlyList<byte[]> frames, int displayRateJiffies,
        IReadOnlyList<int>? frameRates = null)
    {
        ArgumentNullException.ThrowIfNull(frames);
        ArgumentOutOfRangeException.ThrowIfLessThan(frames.Count, 1, nameof(frames));
        ArgumentOutOfRangeException.ThrowIfLessThan(displayRateJiffies, 1);
        if (frames.Any(frame => frame is null || frame.Length <= CurPayloadOffset ||
            frame[0] != 0 || frame[1] != 0 || frame[2] != 2 || frame[3] != 0 ||
            (frame[4] == 0 && frame[5] == 0)))
            throw new ArgumentException("Every frame must be a complete CUR file.", nameof(frames));
        if (frameRates is not null && (frameRates.Count != frames.Count || frameRates.Any(rate => rate < 1)))
            throw new ArgumentException("Each frame needs a positive duration in jiffies.", nameof(frameRates));

        using var buffer = new MemoryStream();
        using var writer = new BinaryWriter(buffer, Encoding.ASCII, leaveOpen: true);

        long riff = StartChunk(writer, "RIFF"u8);
        writer.Write("ACON"u8);
        long header = StartChunk(writer, "anih"u8);
        writer.Write(36u); // cbSizeOf
        writer.Write((uint)frames.Count); // cFrames
        writer.Write((uint)frames.Count); // cSteps
        writer.Write(0u); // cx, cy, cBitCount and cPlanes are specified by the embedded CUR.
        writer.Write(0u);
        writer.Write(0u);
        writer.Write(0u);
        writer.Write((uint)displayRateJiffies);
        writer.Write(AF_ICON);
        EndChunk(writer, header);

        if (frameRates is not null)
        {
            long rate = StartChunk(writer, "rate"u8);
            foreach (int duration in frameRates)
                writer.Write((uint)duration);
            EndChunk(writer, rate);
        }

        long list = StartChunk(writer, "LIST"u8);
        writer.Write("fram"u8);
        foreach (byte[] frame in frames)
        {
            long icon = StartChunk(writer, "icon"u8);
            writer.Write(frame);
            EndChunk(writer, icon);
        }
        EndChunk(writer, list);
        EndChunk(writer, riff);

        return buffer.ToArray();
    }

    private static long StartChunk(BinaryWriter writer, ReadOnlySpan<byte> id)
    {
        writer.Write(id);
        long lengthOffset = writer.BaseStream.Position;
        writer.Write(0u);
        return lengthOffset;
    }

    private static void EndChunk(BinaryWriter writer, long lengthOffset)
    {
        Stream stream = writer.BaseStream;
        long end = stream.Position;
        uint length = checked((uint)(end - lengthOffset - sizeof(uint)));
        stream.Position = lengthOffset;
        writer.Write(length);
        stream.Position = end;
        if ((length & 1) != 0)
            writer.Write((byte)0);
    }
}
