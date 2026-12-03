using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;
using NaiwaPointer.Windows.Core;

namespace NaiwaPointer.Windows;

internal sealed record CursorPreferences
{
    public int Size { get; init; } = CursorGenerationService.DefaultSize;
    public NaiwaColorPreset GlobalPreset { get; init; } = NaiwaColorPreset.ClassicYellow;
    public Dictionary<WindowsCursorSlot, NaiwaColorPreset> Overrides { get; init; } = [];

    public NaiwaColorPreset EffectivePreset(WindowsCursorSlot slot) => Overrides.GetValueOrDefault(slot, GlobalPreset);
}

internal static class PreferencesStore
{
    private static readonly string DataDirectory = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "NaiwaPointer");

    public static string CursorDirectory { get; } = Path.Combine(DataDirectory, "Cursors");
    private static string SettingsPath { get; } = Path.Combine(DataDirectory, "settings.json");

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        Converters =
        {
            new JsonStringEnumConverter<NaiwaColorPreset>(allowIntegerValues: false),
            new JsonStringEnumConverter<WindowsCursorSlot>(allowIntegerValues: false)
        }
    };

    public static CursorPreferences Load()
    {
        try
        {
            using var file = File.OpenRead(SettingsPath);
            if (JsonSerializer.Deserialize<CursorPreferences>(file, JsonOptions) is { } loaded)
            {
                return loaded with
                {
                    Size = Math.Clamp(loaded.Size, CursorGenerationService.MinimumSize, CursorGenerationService.MaximumSize),
                    Overrides = loaded.Overrides?.Where(entry => Enum.IsDefined(entry.Key) && Enum.IsDefined(entry.Value))
                        .ToDictionary(entry => entry.Key, entry => entry.Value) ?? []
                };
            }
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        catch (JsonException) { }
        return new CursorPreferences();
    }

    public static void Save(CursorPreferences preferences)
    {
        Directory.CreateDirectory(DataDirectory);
        string pending = SettingsPath + ".tmp";
        using (var file = File.Create(pending))
            JsonSerializer.Serialize(file, preferences, JsonOptions);
        File.Move(pending, SettingsPath, overwrite: true);
    }
}
