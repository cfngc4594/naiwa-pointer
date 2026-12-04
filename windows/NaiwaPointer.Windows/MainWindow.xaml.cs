using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;
using NaiwaPointer.Windows.Core;

namespace NaiwaPointer.Windows;

public partial class MainWindow : Window
{
    private readonly CursorSchemeController controller = new();
    private readonly SemaphoreSlim systemGate = new(1);
    private readonly Dictionary<WindowsCursorSlot, Image> galleryImages = [];
    private readonly Dictionary<WindowsCursorSlot, CursorPreview> previews = [];
    private readonly Dictionary<NaiwaColorPreset, RadioButton> swatches = [];
    private readonly Stopwatch animationTime = Stopwatch.StartNew();
    private readonly DispatcherTimer animationTimer = new(DispatcherPriority.Render)
    {
        Interval = TimeSpan.FromMilliseconds(1000.0 / 30)
    };
    private readonly DispatcherTimer settingsTimer = new() { Interval = TimeSpan.FromMilliseconds(250) };

    private CursorPreferences preferences = PreferencesStore.Load();
    private WindowsCursorSlot selectedSlot = WindowsCursorSlot.Arrow;
    private CancellationTokenSource? systemRequest;
    private Task systemUpdate = Task.CompletedTask;
    private CancellationTokenSource? previewRequest;
    private bool wantsNaiwa = true;
    private bool ready;
    private bool updatingSwatches;
    private bool settingsDirty;
    private bool closing;
    private bool canClose;

    public MainWindow()
    {
        InitializeComponent();
        BuildGallery();
        BuildSwatches();
        SizeSlider.Value = preferences.Size;
        UpdateSelection();
        UpdateSizeLabel();

        animationTimer.Tick += (_, _) => UpdatePreviewImages();
        settingsTimer.Tick += (_, _) => PersistSettings();
        StateChanged += (_, _) =>
        {
            if (WindowState == WindowState.Minimized)
                animationTimer.Stop();
            else if (!closing)
                animationTimer.Start();
        };
        Loaded += (_, _) =>
        {
            ready = true;
            animationTimer.Start();
            RequestPreviews();
            RequestSystemUpdate();
        };
    }

    private void MinimizeWindow(object sender, RoutedEventArgs e) => SystemCommands.MinimizeWindow(this);

    private void CloseWindow(object sender, RoutedEventArgs e) => SystemCommands.CloseWindow(this);

    private void BuildGallery()
    {
        var style = (Style)FindResource("GalleryTile");
        var imageStyle = (Style)FindResource("GalleryCursorImage");
        foreach (var definition in WindowsCursorSlots.All)
        {
            var image = new Image
            {
                Style = imageStyle,
                RenderTransform = new ScaleTransform(1, 1)
            };
            galleryImages.Add(definition.Slot, image);
            var label = new TextBlock
            {
                Text = definition.Title,
                HorizontalAlignment = HorizontalAlignment.Center,
                FontSize = 12,
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            var content = new StackPanel { Children = { image, label } };
            var tile = new RadioButton
            {
                GroupName = "GallerySlots",
                Style = style,
                Content = content,
                ToolTip = definition.Subtitle,
                IsChecked = definition.Slot == selectedSlot
            };
            AutomationProperties.SetName(tile, definition.Title);
            tile.Checked += (_, _) =>
            {
                selectedSlot = definition.Slot;
                UpdateSelection();
            };
            Gallery.Children.Add(tile);
        }
    }

    private void BuildSwatches()
    {
        var style = (Style)FindResource("Swatch");
        foreach (var preset in NaiwaColorPresets.All)
        {
            var definition = preset.Describe();
            var swatch = new RadioButton
            {
                GroupName = "Palette",
                Style = style,
                ToolTip = definition.Title,
                Content = new Ellipse
                {
                    Width = 20,
                    Height = 20,
                    Fill = SwatchBrush(preset),
                    Stroke = new SolidColorBrush(Color.FromArgb(80, 35, 45, 50)),
                    StrokeThickness = 0.75
                }
            };
            AutomationProperties.SetName(swatch, definition.Title);
            swatch.Checked += (_, _) => SelectColor(preset);
            swatch.Click += (_, _) => SelectColor(preset);
            swatches.Add(preset, swatch);
            SwatchGrid.Children.Add(swatch);
        }
    }

    private static Brush SwatchBrush(NaiwaColorPreset preset)
    {
        var definition = preset.Describe();
        Color[] colors = definition.GradientSwatch.Select(ToColor).ToArray();
        if (colors.Length == 0)
            return new SolidColorBrush(ToColor(definition.Swatch));
        if (preset == NaiwaColorPreset.RainbowFlow)
            return AngularSwatch(colors);

        var brush = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 1) };
        for (int i = 0; i < colors.Length; i++)
            brush.GradientStops.Add(new GradientStop(colors[i], (double)i / (colors.Length - 1)));
        return brush;
    }

    private static Brush AngularSwatch(Color[] colors)
    {
        const int size = 48;
        byte[] pixels = new byte[size * size * 4];
        for (int y = 0; y < size; y++)
        {
            for (int x = 0; x < size; x++)
            {
                const double center = (size - 1) / 2.0;
                double turn = (Math.Atan2(y - center, x - center) / Math.Tau + 1) % 1;
                double scaled = turn * (colors.Length - 1);
                int lower = (int)scaled;
                double mix = scaled - lower;
                Color from = colors[lower];
                Color to = colors[lower + 1];
                int offset = (y * size + x) * 4;
                pixels[offset] = Blend(from.B, to.B, mix);
                pixels[offset + 1] = Blend(from.G, to.G, mix);
                pixels[offset + 2] = Blend(from.R, to.R, mix);
                pixels[offset + 3] = 255;
            }
        }

        var source = BitmapSource.Create(size, size, 96, 96, PixelFormats.Bgra32, null, pixels, size * 4);
        source.Freeze();
        return new ImageBrush(source);

        static byte Blend(byte from, byte to, double mix) => (byte)Math.Round(from + (to - from) * mix);
    }

    private static Color ToColor(SwatchRgb rgb) => Color.FromRgb(
        (byte)Math.Round(rgb.Red * 255), (byte)Math.Round(rgb.Green * 255), (byte)Math.Round(rgb.Blue * 255));

    private void UpdateSelection()
    {
        var definition = selectedSlot.Describe();
        var preset = preferences.EffectivePreset(selectedSlot);
        bool hasOverride = preferences.Overrides.ContainsKey(selectedSlot);
        bool all = AllScope.IsChecked == true;
        SelectedTitle.Text = definition.Title;
        SelectedPreviewTile.ToolTip = definition.Subtitle;
        SelectedColor.Text = hasOverride ? $"{preset.Describe().Title} · 单独" : $"跟随{preset.Describe().Title}";
        Color tint = ToColor(preset.Describe().Swatch);
        SelectedPreviewTile.Background = new RadialGradientBrush(Color.FromArgb(58, tint.R, tint.G, tint.B), Color.FromArgb(15, tint.R, tint.G, tint.B));

        ResetOverride.Content = all ? $"全部统一为{preferences.GlobalPreset.Describe().Title}" : "恢复跟随全局";
        ResetOverride.Visibility = (all ? preferences.Overrides.Count > 0 : hasOverride) ? Visibility.Visible : Visibility.Hidden;

        updatingSwatches = true;
        swatches[all ? preferences.GlobalPreset : preset].IsChecked = true;
        updatingSwatches = false;
        UpdatePreviewImages();
    }

    private void ScopeChanged(object sender, RoutedEventArgs e)
    {
        if (ready)
            UpdateSelection();
    }

    private void SelectColor(NaiwaColorPreset preset)
    {
        if (!ready || updatingSwatches)
            return;

        if (AllScope.IsChecked == true)
        {
            if (preferences.GlobalPreset == preset)
                return;
            preferences = preferences with { GlobalPreset = preset };
        }
        else
        {
            if (preferences.Overrides.TryGetValue(selectedSlot, out var current) && current == preset)
                return;
            var overrides = new Dictionary<WindowsCursorSlot, NaiwaColorPreset>(preferences.Overrides)
            {
                [selectedSlot] = preset
            };
            preferences = preferences with { Overrides = overrides };
        }
        ColorChanged();
    }

    private void ResetOverrides(object sender, RoutedEventArgs e)
    {
        if (AllScope.IsChecked == true)
        {
            preferences = preferences with { Overrides = [] };
        }
        else
        {
            var overrides = new Dictionary<WindowsCursorSlot, NaiwaColorPreset>(preferences.Overrides);
            overrides.Remove(selectedSlot);
            preferences = preferences with { Overrides = overrides };
        }
        ColorChanged();
    }

    private void ColorChanged()
    {
        UpdateSelection();
        RequestPreviews();
        PreferencesChanged(systemDelay: 140);
    }

    private void CursorSizeSliderChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (!ready)
            return;

        int size = (int)Math.Round(e.NewValue, MidpointRounding.AwayFromZero);
        if (size == preferences.Size)
            return;
        preferences = preferences with { Size = size };
        UpdateSizeLabel();
        PreferencesChanged(systemDelay: 200);
    }

    private void UpdateSizeLabel() => SizeValue.Text = preferences.Size.ToString(CultureInfo.InvariantCulture) + " px";

    private void PreferencesChanged(int systemDelay)
    {
        settingsDirty = true;
        settingsTimer.Stop();
        settingsTimer.Start();
        if (wantsNaiwa)
            RequestSystemUpdate(systemDelay);
    }

    private void PersistSettings()
    {
        settingsTimer.Stop();
        if (!settingsDirty)
            return;
        try
        {
            PreferencesStore.Save(preferences);
            settingsDirty = false;
        }
        catch (Exception error) when (error is System.IO.IOException or UnauthorizedAccessException)
        {
            SetStatus("无法保存配色或尺寸", true, error.Message);
        }
    }

    private void RequestPreviews()
    {
        previewRequest?.Cancel();
        var request = new CancellationTokenSource();
        previewRequest = request;
        var changes = WindowsCursorSlots.All
            .Select(item => (item.Slot, Preset: preferences.EffectivePreset(item.Slot)))
            .Where(item => !previews.TryGetValue(item.Slot, out var cached) || cached.Preset != item.Preset)
            .ToArray();
        _ = LoadPreviewsAsync(changes, request);
    }

    private async Task LoadPreviewsAsync((WindowsCursorSlot Slot, NaiwaColorPreset Preset)[] changes,
        CancellationTokenSource request)
    {
        try
        {
            // Update one tile at a time so switching the global preset stays responsive.
            foreach (var change in changes)
            {
                var preview = await Task.Run(() => CursorPreview.Render(change.Slot, change.Preset, request.Token), request.Token);
                request.Token.ThrowIfCancellationRequested();
                previews[change.Slot] = preview;
                UpdatePreviewImages();
            }
        }
        catch (OperationCanceledException) when (request.IsCancellationRequested) { }
        catch (Exception error)
        {
            if (!request.IsCancellationRequested)
                SetStatus("无法载入预览", true, error.Message);
        }
        finally
        {
            if (ReferenceEquals(previewRequest, request))
                previewRequest = null;
            request.Dispose();
        }
    }

    private void UpdatePreviewImages()
    {
        double seconds = SystemParameters.ClientAreaAnimation ? animationTime.Elapsed.TotalSeconds : 0;
        foreach (var (slot, preview) in previews)
        {
            int fps = slot == WindowsCursorSlot.Wait ? CursorSpriteRenderer.WaitFramesPerSecond : CursorSpriteRenderer.FlowFramesPerSecond;
            int index = (int)(seconds * fps % preview.Frames.Length);
            if (galleryImages[slot].Source != preview.Frames[index])
                galleryImages[slot].Source = preview.Frames[index];
        }
        SelectedPreview.Source = galleryImages[selectedSlot].Source;
    }

    private void ModeChanged(object sender, RoutedEventArgs e)
    {
        if (!ready)
            return;
        wantsNaiwa = ReferenceEquals(sender, NaiwaMode);
        RequestSystemUpdate();
    }

    private void RetrySystemUpdate(object sender, RoutedEventArgs e) => RequestSystemUpdate();

    private void RequestSystemUpdate(int delay = 0)
    {
        if (closing)
            return;

        systemRequest?.Cancel();
        var request = new CancellationTokenSource();
        systemRequest = request;
        RetryButton.Visibility = Visibility.Collapsed;
        SetStatus(wantsNaiwa ? "正在应用奶蛙光标…" : "正在恢复系统默认光标…");
        systemUpdate = UpdateSystemAsync(wantsNaiwa, preferences, delay, request);
    }

    private async Task UpdateSystemAsync(bool enable, CursorPreferences snapshot, int delay, CancellationTokenSource request)
    {
        try
        {
            await Task.Delay(delay, request.Token);
            await systemGate.WaitAsync(request.Token);
            try
            {
                await Task.Run(() => controller.Update(enable, snapshot, request.Token), request.Token);
            }
            finally
            {
                systemGate.Release();
            }
            if (ReferenceEquals(systemRequest, request) && !closing)
                SetStatus(enable ? "奶蛙光标已应用" : "已恢复系统默认光标");
        }
        catch (OperationCanceledException) when (request.IsCancellationRequested) { }
        catch (Exception error)
        {
            if (ReferenceEquals(systemRequest, request) && !closing)
            {
                SetStatus(enable ? "应用光标失败" : "恢复系统默认光标失败", true, error.Message);
                RetryButton.Visibility = Visibility.Visible;
            }
        }
        finally
        {
            if (ReferenceEquals(systemRequest, request))
                systemRequest = null;
            request.Dispose();
        }
    }

    private void SetStatus(string text, bool error = false, string? details = null)
    {
        StatusText.Text = text;
        StatusText.ToolTip = details;
        StatusText.SetResourceReference(TextBlock.ForegroundProperty, error ? "ErrorBrush" : "MutedBrush");
        UIElementAutomationPeer.FromElement(StatusText)?.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged);
    }

    protected override async void OnClosing(CancelEventArgs e)
    {
        base.OnClosing(e);
        if (canClose || e.Cancel)
            return;

        e.Cancel = true;
        if (closing)
            return;
        closing = true;
        IsEnabled = false;
        animationTimer.Stop();
        previewRequest?.Cancel();
        PersistSettings();

        // Finish the latest update even if the slider debounce is still pending.
        await systemUpdate;
        canClose = true;
        // Defer a second Close if the update completed during the first Closing event.
        _ = Dispatcher.InvokeAsync(Close);
    }
}
