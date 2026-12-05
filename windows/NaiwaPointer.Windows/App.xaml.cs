using System.ComponentModel;
using System.Security.Principal;
using System.Windows;
using System.Windows.Media;
using Microsoft.Win32;

namespace NaiwaPointer.Windows;

public partial class App : Application
{
    private Mutex? instanceMutex;
    private bool ownsMutex;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        using var identity = WindowsIdentity.GetCurrent();
        instanceMutex = new Mutex(false, $@"Global\NaiwaPointer-{identity.User?.Value}");
        try { ownsMutex = instanceMutex.WaitOne(0); }
        catch (AbandonedMutexException) { ownsMutex = true; }
        if (!ownsMutex)
        {
            Shutdown();
            return;
        }

        RefreshPalette();
        SystemParameters.StaticPropertyChanged += SystemThemeChanged;
        MainWindow = new MainWindow();
        MainWindow.Show();
    }

    protected override void OnExit(ExitEventArgs e)
    {
        SystemParameters.StaticPropertyChanged -= SystemThemeChanged;
        if (ownsMutex)
            instanceMutex?.ReleaseMutex();
        instanceMutex?.Dispose();
        base.OnExit(e);
    }

    private void SystemThemeChanged(object? sender, PropertyChangedEventArgs e) =>
        Dispatcher.InvokeAsync(RefreshPalette);

    private void RefreshPalette()
    {
        bool dark = Registry.GetValue(
            @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
            "AppsUseLightTheme", 1) is 0;

        SetBrush("WindowBrush", "#F3F5F8", "#1B1F23", SystemColors.WindowColor);
        SetBrush("CardBrush", "#FBFCFD", "#242A30", SystemColors.WindowColor);
        SetBrush("TrackBrush", "#E9EDF2", "#30373E", SystemColors.ControlColor);
        SetBrush("StrokeBrush", "#DDE3EA", "#3B444D", SystemColors.WindowTextColor);
        SetBrush("TextBrush", "#20272F", "#F1F4F7", SystemColors.WindowTextColor);
        SetBrush("MutedBrush", "#52606F", "#ACB9C5", SystemColors.WindowTextColor);
        SetBrush("HoverBrush", "#E8EDF4", "#303842", SystemColors.ControlColor);
        SetBrush("SelectedBrush", "#FFFFFF", "#353F48", SystemColors.WindowColor);
        SetBrush("SelectionStrokeBrush", "#D0D5DD", "#454C54", SystemColors.HighlightColor);
        SetBrush("SwatchRingBrush", "#333333", "#E0E4E8", SystemColors.WindowTextColor);
        SetBrush("SwatchInnerStrokeBrush", "#59FFFFFF", "#3DFFFFFF", SystemColors.WindowTextColor);
        SetBrush("SliderThumbBrush", "#FFFFFF", "#EAECEF", SystemColors.ControlColor);
        SetBrush("SliderThumbStrokeBrush", "#C5CCD6", "#565E68", SystemColors.WindowTextColor);
        SetBrush("AccentBrush", "#24616C", "#92D6DD", SystemColors.HotTrackColor);
        SetBrush("ErrorBrush", "#962D30", "#FFAAAA", SystemColors.WindowTextColor);

        void SetBrush(string key, string lightHex, string darkHex, Color highContrastColor)
        {
            var color = SystemParameters.HighContrast
                ? highContrastColor
                : (Color)ColorConverter.ConvertFromString(dark ? darkHex : lightHex);
            var brush = new SolidColorBrush(color);
            brush.Freeze();
            Resources[key] = brush;
        }
    }
}
