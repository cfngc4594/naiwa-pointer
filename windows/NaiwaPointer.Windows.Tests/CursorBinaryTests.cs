using System.Buffers.Binary;
using NaiwaPointer.Windows.Core;
using SixLabors.ImageSharp;
using SixLabors.ImageSharp.PixelFormats;

namespace NaiwaPointer.Windows.Tests;

public sealed class CursorBinaryTests
{
    [Theory]
    [InlineData(32, 0, 31, -5, 94)]
    [InlineData(48, 9, 6, 9, 6)]
    [InlineData(64, 24, 31, 24, 31)]
    [InlineData(96, 95, 0, 96, -8)]
    [InlineData(256, 255, 255, 1024, 1024)]
    public void CurContainsExactClampedHotspotAndRgbaPng(int size, int expectedX, int expectedY, int hotX, int hotY)
    {
        using var image = new Image<Rgba32>(size, size);
        image[2, 4] = new Rgba32(70, 140, 180, 110);
        byte[] encoded = CursorBinaryEncoder.EncodeCur(image, hotX, hotY);

        using var decoded = VerifyCur(encoded, size, expectedX, expectedY);
        Assert.Equal(image[0, 0], decoded[0, 0]);
        Assert.Equal(image[2, 4], decoded[2, 4]);
    }

    [Fact]
    public void AniWritesRiffHeaderOptionalRateChunkAndPaddedFrames()
    {
        using var image = new Image<Rgba32>(32, 32, new Rgba32(200, 20, 90, 160));
        byte[] first = WithOddLength(CursorBinaryEncoder.EncodeCur(image, 6, 4));
        image[5, 5] = new Rgba32(20, 200, 90);
        byte[] second = CursorBinaryEncoder.EncodeCur(image, 6, 4);
        byte[] ani = CursorBinaryEncoder.EncodeAni([first, second], 3, [2, 3]);

        var chunks = VerifyAni(ani, 2, 3, [2, 3]);
        Assert.Equal(first, chunks[0]);
        Assert.Equal(second, chunks[1]);
        using var decoded1 = VerifyCur(chunks[0], 32, 6, 4);
        using var decoded2 = VerifyCur(chunks[1], 32, 6, 4);
        Assert.NotEqual(decoded1[5, 5], decoded2[5, 5]);
    }

    internal static Image<Rgba32> VerifyCur(byte[] file, int size, int expectedX, int expectedY)
    {
        Assert.Equal(0, U16(file, 0));
        Assert.Equal(2, U16(file, 2));
        Assert.Equal(1, U16(file, 4));
        Assert.Equal(size % 256, file[6]);
        Assert.Equal(size % 256, file[7]);
        Assert.Equal(0, file[8]);
        Assert.Equal(0, file[9]);
        Assert.Equal(expectedX, U16(file, 10));
        Assert.Equal(expectedY, U16(file, 12));
        Assert.Equal(file.Length - 22, U32(file, 14));
        Assert.Equal(22, U32(file, 18));

        var png = file.AsSpan(22);
        Assert.True(png[..8].SequenceEqual(new byte[] { 137, 80, 78, 71, 13, 10, 26, 10 }));
        Assert.True(png.Slice(12, 4).SequenceEqual("IHDR"u8));
        Assert.Equal(size, BinaryPrimitives.ReadInt32BigEndian(png[16..]));
        Assert.Equal(size, BinaryPrimitives.ReadInt32BigEndian(png[20..]));
        Assert.Equal(8, png[24]);
        Assert.Equal(6, png[25]); // PNG truecolor with alpha.
        return Image.Load<Rgba32>(png);
    }

    internal static byte[][] VerifyAni(byte[] file, int frameCount, int jiffies, int[]? rates = null)
    {
        Assert.True(file.AsSpan(0, 4).SequenceEqual("RIFF"u8));
        Assert.Equal(file.Length - 8, U32(file, 4));
        Assert.True(file.AsSpan(8, 4).SequenceEqual("ACON"u8));

        var header = ReadChunk(file, 12, "anih"u8);
        Assert.Equal(36, header.Length);
        Assert.Equal(36, U32(header, 0));
        Assert.Equal(frameCount, U32(header, 4));
        Assert.Equal(frameCount, U32(header, 8));
        Assert.Equal(0, U32(header, 12));
        Assert.Equal(0, U32(header, 16));
        Assert.Equal(0, U32(header, 20));
        Assert.Equal(0, U32(header, 24));
        Assert.Equal(jiffies, U32(header, 28));
        Assert.Equal(1, U32(header, 32));

        int listOffset = 20 + header.Length;
        if (rates is not null)
        {
            var rate = ReadChunk(file, listOffset, "rate"u8);
            Assert.Equal(frameCount * 4, rate.Length);
            for (int i = 0; i < frameCount; i++)
                Assert.Equal(rates[i], U32(rate, i * 4));
            listOffset += 8 + rate.Length;
        }

        var list = ReadChunk(file, listOffset, "LIST"u8);
        Assert.Equal(file.Length, listOffset + 8 + list.Length);
        Assert.True(list[..4].SequenceEqual("fram"u8));
        var frames = new byte[frameCount][];
        int index = 4;
        for (int i = 0; i < frameCount; i++)
        {
            var frame = ReadChunk(list, index, "icon"u8);
            frames[i] = frame.ToArray();
            index += 8 + frame.Length + (frame.Length & 1);
        }
        Assert.Equal(list.Length, index);
        return frames;
    }

    private static ReadOnlySpan<byte> ReadChunk(ReadOnlySpan<byte> bytes, int offset, ReadOnlySpan<byte> id)
    {
        Assert.Equal(0, offset & 1);
        Assert.True(bytes.Slice(offset, 4).SequenceEqual(id));
        int length = U32(bytes, offset + 4);
        int start = offset + 8;
        Assert.InRange(length, 0, bytes.Length - start);
        if ((length & 1) != 0)
            Assert.Equal(0, bytes[start + length]);
        return bytes.Slice(start, length);
    }

    private static int U16(ReadOnlySpan<byte> bytes, int offset) =>
        BinaryPrimitives.ReadUInt16LittleEndian(bytes[offset..]);

    private static int U32(ReadOnlySpan<byte> bytes, int offset) =>
        checked((int)BinaryPrimitives.ReadUInt32LittleEndian(bytes[offset..]));

    private static byte[] WithOddLength(byte[] cur)
    {
        if ((cur.Length & 1) != 0)
            return cur;

        // A valid 15-byte PNG tEXt chunk with keyword x and value y, before IEND.
        byte[] chunk = Convert.FromHexString("000000037445587478007945DBF328");
        const int iendSize = 12;
        byte[] odd = [.. cur.AsSpan(0, cur.Length - iendSize), .. chunk, .. cur.AsSpan(cur.Length - iendSize)];
        BinaryPrimitives.WriteInt32LittleEndian(odd.AsSpan(14), odd.Length - 22);
        return odd;
    }
}
