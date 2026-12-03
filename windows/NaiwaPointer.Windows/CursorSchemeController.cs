using System.IO;
using NaiwaPointer.Windows.Core;

namespace NaiwaPointer.Windows;

internal sealed class CursorSchemeController
{
    private readonly CursorGenerationService generator = new();

    public void Update(bool enabled, CursorPreferences preferences, CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        if (!enabled)
        {
            WindowsCursorApplier.RestoreSystemDefaults(cancellationToken);
            PruneInactiveSets(activeDirectory: null);
            return;
        }

        var files = generator.Generate(preferences.Size, preferences.GlobalPreset, PreferencesStore.CursorDirectory,
            preferences.Overrides, cancellationToken, displayScale: WindowsCursorApplier.GetDisplayScale());
        string published = Path.GetDirectoryName(files[WindowsCursorSlot.Arrow])!;
        try
        {
            // Keep files in place through application and rollback. Cleanup follows a successful reload.
            WindowsCursorApplier.Apply(files, preferences.Size, cancellationToken);
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            TryDelete(published);
            throw;
        }
        PruneInactiveSets(published);
    }

    private static void PruneInactiveSets(string? activeDirectory)
    {
        try
        {
            if (!Directory.Exists(PreferencesStore.CursorDirectory))
                return;

            foreach (string directory in Directory.EnumerateDirectories(PreferencesStore.CursorDirectory))
            {
                string name = Path.GetFileName(directory);
                string id = name.StartsWith(".pending-", StringComparison.Ordinal) ? name[9..] : name;
                if (Guid.TryParseExact(id, "N", out _) &&
                    !string.Equals(directory, activeDirectory, StringComparison.OrdinalIgnoreCase))
                    TryDelete(directory);
            }
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }

    private static void TryDelete(string directory)
    {
        try
        {
            if ((File.GetAttributes(directory) & FileAttributes.ReparsePoint) == 0)
                Directory.Delete(directory, recursive: true);
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
}
