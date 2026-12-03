using System.Runtime.Versioning;
using Microsoft.Win32;

namespace NaiwaPointer.Windows.Core;

public static class CursorRegistrySettings
{
    public const string BaseSizeName = "CursorBaseSize";
    public const int SystemDefaultSize = 32;

    public static IReadOnlyList<(string Name, object Value)> ForNaiwa(
        IReadOnlyDictionary<WindowsCursorSlot, string> files, int logicalSize)
    {
        ArgumentNullException.ThrowIfNull(files);
        return Create(files, Math.Clamp(logicalSize, CursorGenerationService.MinimumSize, CursorGenerationService.MaximumSize));
    }

    public static IReadOnlyList<(string Name, object Value)> ForSystemDefaults() =>
        Create(null, SystemDefaultSize);

    [SupportedOSPlatform("windows")]
    public static void WriteAndReload(RegistryKey key, IReadOnlyList<(string Name, object Value)> settings,
        Action<int> reload, CancellationToken cancellationToken = default)
    {
        var previous = settings.Select(setting =>
        {
            string name = setting.Name;
            object? value = key.GetValue(name, null, RegistryValueOptions.DoNotExpandEnvironmentNames);
            return (Name: name, Value: value, Kind: value is null ? RegistryValueKind.None : key.GetValueKind(name));
        }).ToArray();

        // A newer slider value can cancel validation. Once writes begin, finish or roll them back.
        cancellationToken.ThrowIfCancellationRequested();
        try
        {
            foreach (var (name, value) in settings)
                key.SetValue(name, value, value is int ? RegistryValueKind.DWord : RegistryValueKind.String);
            reload(ReadBaseSize());
        }
        catch (Exception applyError)
        {
            try
            {
                foreach (var entry in previous)
                {
                    if (entry.Value is null)
                        key.DeleteValue(entry.Name, throwOnMissingValue: false);
                    else
                        key.SetValue(entry.Name, entry.Value, entry.Kind);
                }
                reload(ReadBaseSize());
            }
            catch (Exception rollbackError)
            {
                throw new AggregateException("The cursor scheme update and rollback both failed.", applyError, rollbackError);
            }
            throw;
        }

        int ReadBaseSize() => key.GetValue(BaseSizeName) is int size && size > 0 ? size : SystemDefaultSize;
    }

    private static IReadOnlyList<(string Name, object Value)> Create(
        IReadOnlyDictionary<WindowsCursorSlot, string>? files, int logicalSize)
    {
        var values = new List<(string, object)>(WindowsCursorSlots.All.Count + 3);
        foreach (var definition in WindowsCursorSlots.All)
        {
            string? path = "";
            if (files is not null &&
                (!files.TryGetValue(definition.Slot, out path) || path is null || !Path.IsPathFullyQualified(path)))
                throw new ArgumentException($"Missing absolute cursor path for {definition.Slot}.", nameof(files));

            values.Add((definition.Slot.ToString(), path));
        }

        values.Add(("", files is null ? "" : "Naiwa Pointer"));
        values.Add(("Scheme Source", files is null ? 0 : 1));
        values.Add((BaseSizeName, logicalSize));
        return values.AsReadOnly();
    }
}
