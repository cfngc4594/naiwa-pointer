# Naiwa Pointer for Windows

Native WPF cursor settings for Windows 11. The app applies Naiwa at startup and remembers the cursor size, global color, and per-cursor colors. **全部** sets the global color and retains individual overrides. **仅当前** changes the selected cursor. **系统默认** clears the 15 cursor paths and resets the Windows cursor base size to 32 logical pixels.

The renderer embeds the original Swift project's PNG sprites at build time. The slider sets the Windows cursor base size to 32–96 logical pixels. Cursor bitmaps and hotspots are rendered for the connected displays, up to the 256 px cursor file limit. Windows-specific roles reuse shared artwork. Help uses the alias sprite, App Starting uses the copy sprite, Pen uses the arrow, Move uses the open hand, and Up Arrow uses the upper tip of the vertical resize sprite.

## Build and test

Run from the repository root with the .NET 8 SDK or a newer SDK and the .NET 8 runtime for tests. The app can be cross-built with Windows targeting enabled. CI builds and publishes on Windows.

```sh
dotnet build windows/NaiwaPointer.Windows.sln -c Release
dotnet test windows/NaiwaPointer.Windows.Tests/NaiwaPointer.Windows.Tests.csproj -c Release -v normal
```

## Publish

Run on Windows. Each command produces a self-contained single executable, `NaiwaPointer.exe`.

```powershell
dotnet publish windows/NaiwaPointer.Windows/NaiwaPointer.Windows.csproj -c Release -r win-x64 -o windows/artifacts/win-x64
dotnet publish windows/NaiwaPointer.Windows/NaiwaPointer.Windows.csproj -c Release -r win-arm64 -o windows/artifacts/win-arm64
```

The Windows workflow uploads `NaiwaPointer-windows-x64.zip` and `SHA256SUMS.txt` together. A manual run with an existing release tag can also attach the ZIP and `SHA256SUMS-windows-x64.txt` to that release.

Cursor files and preferences live under `%LOCALAPPDATA%\NaiwaPointer`. Windows continues to use the chosen scheme after the app closes. Select **系统默认** before removing the app if you want to return to the system cursors.
