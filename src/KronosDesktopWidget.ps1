$createdNew = $false
$script:kronosMutex = New-Object System.Threading.Mutex($true, "Local\KronosProDesktopWidget_SingleInstance", [ref]$createdNew)
if (-not $createdNew) { exit }
$dllDir = Join-Path $env:LOCALAPPDATA "KronosProWeb"; if (-not (Test-Path $dllDir)) { New-Item -ItemType Directory -Path $dllDir -Force | Out-Null }
$dllPath = Join-Path $dllDir "KronosNativeHelpers_v1.dll"
if (-not (Test-Path $dllPath)) {
    Add-Type -OutputAssembly $dllPath -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosScreenCheck {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] static extern IntPtr GetDesktopWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    public static bool IsFullscreen(int sw, int sh) {
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero || fg == GetDesktopWindow() || fg == GetShellWindow()) return false;
        RECT r; if (!GetWindowRect(fg, out r)) return false;
        return (r.Left <= 0 && r.Top <= 0 && (r.Right - r.Left) >= sw && (r.Bottom - r.Top) >= sh);
    }
}
public class KronosFastAudio {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator { int NotImpl1(); int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice { int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface); }
    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation { int GetPeakValue(out float pfPeak); int GetMeteringChannelCount(out int pnChannelCount); int GetChannelsPeakValues(int u32ChannelCount, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] float[] afPeakValues); }
    private static IAudioMeterInformation _meter;
    public static string GetStereo() {
        try {
            if (_meter == null) {
                var enumr = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
                IMMDevice dev; if (enumr.GetDefaultAudioEndpoint(0, 1, out dev) != 0 || dev == null) enumr.GetDefaultAudioEndpoint(0, 0, out dev);
                Guid iid = new Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064");
                object o; dev.Activate(ref iid, 23, IntPtr.Zero, out o);
                _meter = (IAudioMeterInformation)o;
            }
            int ch = 0; _meter.GetMeteringChannelCount(out ch);
            if (ch >= 2) { float[] v = new float[ch]; _meter.GetChannelsPeakValues(ch, v); return v[0].ToString("F3", System.Globalization.CultureInfo.InvariantCulture) + "," + v[1].ToString("F3", System.Globalization.CultureInfo.InvariantCulture); }
            float pk = 0f; _meter.GetPeakValue(out pk);
            string s = pk.ToString("F3", System.Globalization.CultureInfo.InvariantCulture); return s + "," + s;
        } catch { _meter = null; return "0,0"; }
    }
}
"@
}
[System.Reflection.Assembly]::LoadFrom($dllPath) | Out-Null
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

trap {
    [System.Windows.Forms.MessageBox]::Show("Kronos Pro startup error:`n`n$($_.Exception.Message)`n`nLine: $($_.InvocationInfo.ScriptLineNumber)", "Kronos Pro Error", "OK", "Error") | Out-Null
    break
}

$localLib = Join-Path $PSScriptRoot "lib"
if (Test-Path $localLib) {
    $env:PATH = "$localLib;$env:PATH"
    Get-ChildItem $PSScriptRoot -Recurse | Unblock-File -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Core.dll")
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Wpf.dll")
} else {
    $wv2Root = "$env:LOCALAPPDATA\KronosProWeb"
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosRegion {
    [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateRoundRectRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect, int nWidthEllipse, int nHeightEllipse);
    [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr hrgnDest, IntPtr hrgnSrc1, IntPtr hrgnSrc2, int fnCombineMode);
    [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr hWnd, IntPtr hRgn, bool bRedraw);
}
"@
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosWin32 {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}
"@
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

$src = $PSScriptRoot
$wv2Dir = "$env:LOCALAPPDATA\KronosProWeb\wv2pkg"
$nativeSub = if ([Environment]::Is64BitProcess) { "win-x64" } else { "win-x86" }
$env:PATH = "$wv2Dir\runtimes\$nativeSub\native;" + $env:PATH


Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DwmGlass {
    [StructLayout(LayoutKind.Sequential)]
    public struct MARGINS { public int Left, Right, Top, Bottom; }
    [DllImport("dwmapi.dll")]
    public static extern int DwmExtendFrameIntoClientArea(IntPtr hWnd, ref MARGINS pMarInset);
}
"@

$win = New-Object System.Windows.Window
$win.WindowStyle = [System.Windows.WindowStyle]::None
$win.ResizeMode = [System.Windows.ResizeMode]::NoResize
$win.Background = [System.Windows.Media.Brushes]::Transparent
$win.ShowInTaskbar = $false
$dllDir = Join-Path $env:LOCALAPPDATA "KronosProWeb"; if (-not (Test-Path $dllDir)) { New-Item -ItemType Directory -Path $dllDir -Force | Out-Null }
$dllPath = Join-Path $dllDir "KronosNativeHelpers_v1.dll"
if (-not (Test-Path $dllPath)) {
    Add-Type -OutputAssembly $dllPath -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosScreenCheck {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] static extern IntPtr GetDesktopWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    public static bool IsFullscreen(int sw, int sh) {
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero || fg == GetDesktopWindow() || fg == GetShellWindow()) return false;
        RECT r; if (!GetWindowRect(fg, out r)) return false;
        return (r.Left <= 0 && r.Top <= 0 && (r.Right - r.Left) >= sw && (r.Bottom - r.Top) >= sh);
    }
}
public class KronosFastAudio {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator { int NotImpl1(); int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice { int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface); }
    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation { int GetPeakValue(out float pfPeak); int GetMeteringChannelCount(out int pnChannelCount); int GetChannelsPeakValues(int u32ChannelCount, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] float[] afPeakValues); }
    private static IAudioMeterInformation _meter;
    public static string GetStereo() {
        try {
            if (_meter == null) {
                var enumr = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
                IMMDevice dev; if (enumr.GetDefaultAudioEndpoint(0, 1, out dev) != 0 || dev == null) enumr.GetDefaultAudioEndpoint(0, 0, out dev);
                Guid iid = new Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064");
                object o; dev.Activate(ref iid, 23, IntPtr.Zero, out o);
                _meter = (IAudioMeterInformation)o;
            }
            int ch = 0; _meter.GetMeteringChannelCount(out ch);
            if (ch >= 2) { float[] v = new float[ch]; _meter.GetChannelsPeakValues(ch, v); return v[0].ToString("F3", System.Globalization.CultureInfo.InvariantCulture) + "," + v[1].ToString("F3", System.Globalization.CultureInfo.InvariantCulture); }
            float pk = 0f; _meter.GetPeakValue(out pk);
            string s = pk.ToString("F3", System.Globalization.CultureInfo.InvariantCulture); return s + "," + s;
        } catch { _meter = null; return "0,0"; }
    }
}
"@
}
[System.Reflection.Assembly]::LoadFrom($dllPath) | Out-Null
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

trap {
    [System.Windows.Forms.MessageBox]::Show("Kronos Pro startup error:`n`n$($_.Exception.Message)`n`nLine: $($_.InvocationInfo.ScriptLineNumber)", "Kronos Pro Error", "OK", "Error") | Out-Null
    break
}

$localLib = Join-Path $PSScriptRoot "lib"
if (Test-Path $localLib) {
    $env:PATH = "$localLib;$env:PATH"
    Get-ChildItem $PSScriptRoot -Recurse | Unblock-File -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Core.dll")
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Wpf.dll")
} else {
    $wv2Root = "$env:LOCALAPPDATA\KronosProWeb"
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosRegion {
    [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateRoundRectRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect, int nWidthEllipse, int nHeightEllipse);
    [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr hrgnDest, IntPtr hrgnSrc1, IntPtr hrgnSrc2, int fnCombineMode);
    [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr hWnd, IntPtr hRgn, bool bRedraw);
}
"@
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosWin32 {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}
"@
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

$src = $PSScriptRoot
$wv2Dir = "$env:LOCALAPPDATA\KronosProWeb\wv2pkg"
$nativeSub = if ([Environment]::Is64BitProcess) { "win-x64" } else { "win-x86" }
$env:PATH = "$wv2Dir\runtimes\$nativeSub\native;" + $env:PATH


Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DwmGlass {
    [StructLayout(LayoutKind.Sequential)]
    public struct MARGINS { public int Left, Right, Top, Bottom; }
    [DllImport("dwmapi.dll")]
    public static extern int DwmExtendFrameIntoClientArea(IntPtr hWnd, ref MARGINS pMarInset);
}
"@

$win = New-Object System.Windows.Window
$win.WindowStyle = [System.Windows.WindowStyle]::None
$win.ResizeMode = [System.Windows.ResizeMode]::NoResize
$win.Background = [System.Windows.Media.Brushes]::Transparent
$win.ShowInTaskbar = $false
$_pb = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $win.Left = $_pb.X; $win.Top = $_pb.Y; $win.Width = $_pb.Width
$win.Height = $_pb.Height
$workArea = [System.Windows.SystemParameters]::WorkArea
$win.Left = $_pb.X
$win.Top = $_pb.Y

$wv = New-Object Microsoft.Web.WebView2.Wpf.WebView2
$wv.DefaultBackgroundColor = [System.Drawing.Color]::Transparent
$win.Content = $wv

Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $source = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $source.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
    $margins = New-Object DwmGlass+MARGINS
    $margins.Left = -1; $margins.Right = -1; $margins.Top = -1; $margins.Bottom = -1
    [DwmGlass]::DwmExtendFrameIntoClientArea($hwnd, [ref]$margins) | Out-Null
})

$tray = New-Object System.Windows.Forms.NotifyIcon
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap(64, 64)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::Transparent)

# Dark chronograph dial background
$bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 14, 18, 26))
$g.FillEllipse($bgBrush, 2, 2, 60, 60)

# Outer metallic bezel
$bezelPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(220, 75, 90, 115), 2.5)
$g.DrawEllipse($bezelPen, 3, 3, 58, 58)

# Cyan outer telemetry arc
$cyanPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0, 229, 255), 4.5)
$cyanPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$cyanPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($cyanPen, 9, 9, 46, 46, -90, 255)

# Amber inner time arc
$amberPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 255, 145, 0), 4.0)
$amberPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$amberPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($amberPen, 17, 17, 30, 30, -90, 195)

# Chronograph hands & center pin
$handPen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 3.0)
$handPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$handPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($handPen, 32, 32, 32, 16)
$g.DrawLine($handPen, 32, 32, 43, 37)
$pinBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0, 229, 255))
$g.FillEllipse($pinBrush, 28, 28, 8, 8)
$g.Dispose()

$kronosIcon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
$tray.Icon = $kronosIcon
$tray.Text = "Kronos Pro Desktop Widget"
$tray.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Items.Add("Toggle Drag & Drop Layout Mode", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnDrag').click()") }
}) | Out-Null
$menu.Items.Add("Configure Kronos Pro", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnCfg').click()") }
}) | Out-Null
$menu.Items.Add("Move to Top-Right", $null, { $win.Left = $_pb.X; $win.Top = $_pb.Y }) | Out-Null
$menu.Items.Add("Move to Center", $null, { $win.Left = ([System.Windows.SystemParameters]::WorkArea.Width - 575) / 2; $win.Top = ([System.Windows.SystemParameters]::WorkArea.Height - 575) / 2 }) | Out-Null
$menu.Items.Add("Quit Kronos Pro", $null, { $tray.Visible = $false; $tray.Dispose(); $win.Close() }) | Out-Null
$tray.ContextMenuStrip = $menu

$wv.add_CoreWebView2InitializationCompleted({
    $uri = (New-Object System.Uri((Join-Path $src "index.html"))).AbsoluteUri
        $audTimer = New-Object System.Windows.Threading.DispatcherTimer
    $audTimer.Interval = [TimeSpan]::FromMilliseconds(25)
        $script:audSilentTicks = 0; $script:audSentZero = $false
    $audTimer.Add_Tick({
        try {
            if ($wv -and $wv.CoreWebView2) {
                if (-not $script:fsChk) { $script:fsChk = 0; $script:wasFs = $false }
                if ($script:pinDesktop -and $win.WindowState -eq 'Minimized') { $win.WindowState = 'Normal' }
                if (($script:fsChk++ % 20) -eq 0) {
                    $sw = [int][System.Windows.SystemParameters]::PrimaryScreenWidth; $sh = [int][System.Windows.SystemParameters]::PrimaryScreenHeight
                    $isFs = [KronosScreenCheck]::IsFullscreen($sw, $sh)
                    if ($isFs -ne $script:wasFs) { $script:wasFs = $isFs; $wv.CoreWebView2.PostWebMessageAsString($(if ($isFs) { "PAUSE" } else { "RESUME" })); if ($isFs) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(1000) } }
                }
                if ($script:wasFs) { return }
                if (-not $script:mTick) { $script:mTick = 0; $script:lastMedia = "" }
                if (($script:mTick++ % 45) -eq 0) {
                    $mj = Get-NowPlayingJson
                    if ($mj -ne $script:lastMedia) { $script:lastMedia = $mj; $wv.CoreWebView2.PostWebMessageAsString("MEDIA:" + $mj) }
                }
                $val = [KronosFastAudio]::GetStereo()
                if ($val -eq "0.000,0.000" -or $val -eq "0,0") {
                    if (-not $script:audSentZero) { $wv.CoreWebView2.PostWebMessageAsString("0,0"); $script:audSentZero = $true }
                    if ($script:audSilentTicks -lt 80) { $script:audSilentTicks++ }
                    elseif ($audTimer.Interval.TotalMilliseconds -lt 250) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(250) }
                } else {
                    $script:audSilentTicks = 0; $script:audSentZero = $false
                    if ($audTimer.Interval.TotalMilliseconds -gt 25) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(25) }
                    $wv.CoreWebView2.PostWebMessageAsString($val)
                }
            }
        } catch {}
    })
    $wv.CoreWebView2.Add_NavigationCompleted({ $audTimer.Start() }); $audTimer.Start()
    $wv.CoreWebView2.Add_WebMessageReceived({
        param($s, $e)
                        $raw = $e.TryGetWebMessageAsString()
                if ($raw -and $raw.Contains('"hitZones"')) {
        try { $script:kronosHit = $raw | ConvertFrom-Json } catch {}
        return
    }
    if ($raw -and $raw.Contains('"editTagline"')) {
        if ($script:tagDlgOpen) { return }
        $script:tagDlgOpen = $true
        try {
            $u = $raw | ConvertFrom-Json
            $tIn = Join-Path $env:TEMP "k_tin.txt"; $tOut = Join-Path $env:TEMP "k_tout.txt"
            $tPs = Join-Path $PSScriptRoot "kronos_tag_dlg.ps1"
            if (-not (Test-Path $tPs)) { $tPs = Join-Path $env:TEMP "kronos_tag_dlg.ps1" }
            [IO.File]::WriteAllText($tIn, [string]$u.cur, [Text.UTF8Encoding]::new($false))
            if (Test-Path $tOut) { Remove-Item $tOut -Force }
            if (Test-Path $tPs) {
                $psi = New-Object System.Diagnostics.ProcessStartInfo("powershell.exe", "-NoProfile -Sta -ExecutionPolicy Bypass -File `"$tPs`" `"$tIn`" `"$tOut`""); $psi.CreateNoWindow = $true; $psi.UseShellExecute = $false; $proc = [System.Diagnostics.Process]::Start($psi); $proc.WaitForExit()
                if (Test-Path $tOut) {
                    $res = ([IO.File]::ReadAllText($tOut, [Text.UTF8Encoding]::new($false)) -replace '\|', ([char]0x2022)) -replace '\\','\\\\' -replace "'","\'"
                    $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onTaglineEdited && window._onTaglineEdited('$res')")
                }
            }
        } catch {} finally { $script:tagDlgOpen = $false }
        return
    }
    if ($raw -and $raw.Contains('"pickLogo"')) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            Add-Type -AssemblyName System.Drawing
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.Filter = "Images (*.png;*.jpg;*.jpeg;*.webp;*.bmp)|*.png;*.jpg;*.jpeg;*.webp;*.bmp"
            $dlg.Title = "Select Brand Logo Image"
            if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $srcImg = [System.Drawing.Image]::FromFile($dlg.FileName)
                $bmp = New-Object System.Drawing.Bitmap(128, 128)
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($srcImg, 0, 0, 128, 128)
                $ms = New-Object System.IO.MemoryStream
                $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
                $b64 = [Convert]::ToBase64String($ms.ToArray())
                $g.Dispose(); $bmp.Dispose(); $srcImg.Dispose(); $ms.Dispose()
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onLogoPicked && window._onLogoPicked('data:image/png;base64,$b64')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"checkUpdate"')) {
        try {
            $vFile = Join-Path $PSScriptRoot "version.txt"
            $localVer = if (Test-Path $vFile) { ([System.IO.File]::ReadAllText($vFile)).Trim() } else { "2.0.0" }
            $u = "https://raw." + "githubusercontent" + ".com/Swasti-O/Kronos-Pro-Windows-Fixed/main/src/version.txt?t=" + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $remoteVer = (Invoke-RestMethod -Uri $u -UseBasicParsing -TimeoutSec 8).ToString().Trim()
            $hasUpd = ($remoteVer -and $remoteVer -ne $localVer)
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('$localVer','$remoteVer',$($hasUpd.ToString().ToLower()))")
        } catch {
            $err = ($_.Exception.Message -replace "['\r\n]", "")
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('2.0.0','err:$err',false)")
        }
        return
    }
    if ($raw -and $raw.Contains('"applyUpdate"')) {
        try {
            $b = "https://raw." + "githubusercontent" + ".com/Swasti-O/Kronos-Pro-Windows-Fixed/main/src"
            $ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $newHtml = (Invoke-RestMethod -Uri "$b/index.html?t=$ts" -UseBasicParsing -TimeoutSec 15).ToString()
            $newPs   = (Invoke-RestMethod -Uri "$b/KronosDesktopWidget.ps1?t=$ts" -UseBasicParsing -TimeoutSec 15).ToString()
            $newVer  = (Invoke-RestMethod -Uri "$b/version.txt?t=$ts" -UseBasicParsing -TimeoutSec 10).ToString().Trim()
            if ($newHtml.Length -gt 5000 -and $newPs.Length -gt 2000) {
                $u8 = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "index.html"), $newHtml, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "KronosDesktopWidget.ps1"), $newPs, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "version.txt"), $newVer, $u8)
                try { $script:kronosMutex.ReleaseMutex(); $script:kronosMutex.Dispose() } catch {}; Start-Process "powershell.exe" "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $PSScriptRoot 'KronosDesktopWidget.ps1')`""
                $win.Close()
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"exportJson"')) {
        try {
            $obj = $raw | ConvertFrom-Json
            $sfd = New-Object System.Windows.Forms.SaveFileDialog
            $sfd.Title = "Export Kronos Pro Profile (.json)"
            $sfd.Filter = "JSON Profile (*.json)|*.json"
            $sfd.FileName = "kronos-pro-profile.json"
            $sfd.InitialDirectory = [Environment]::GetFolderPath("Desktop")
            if ($sfd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                [System.IO.File]::WriteAllText($sfd.FileName, $obj.data, [System.Text.UTF8Encoding]::new($false))
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._flashProfileBtn && window._flashProfileBtn('btnExport','Exported!')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"importJson"')) {
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = "Import Kronos Pro Profile (.json)"
        $dlg.Filter = "JSON Profile (*.json)|*.json|All Files (*.*)|*.*"
        $dlg.InitialDirectory = [Environment]::GetFolderPath("Desktop")
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $jsonTxt = [System.IO.File]::ReadAllText($dlg.FileName, [System.Text.UTF8Encoding]::new($false))
            $b64 = [Convert]::ToBase64String([System.Text.UTF8Encoding]::new($false).GetBytes($jsonTxt))
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._applyImportedJson && window._applyImportedJson('$b64')")
        }
        return
    }
        if ($raw -and $raw.StartsWith('{"type":"media"')) {
            $ws = New-Object -ComObject WScript.Shell
            $sessions = @()
            try { if ($script:mediaMgr) { $sessions = @($script:mediaMgr.GetSessions()) } } catch {}
            if ($raw.Contains('"toggle"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TryTogglePlayPauseAsync() } catch {} } } else { $ws.SendKeys([char]179) } }
            elseif ($raw.Contains('"next"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipNextAsync() } catch {} } } else { $ws.SendKeys([char]176) } }
            elseif ($raw.Contains('"prev"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipPreviousAsync() } catch {} } } else { $ws.SendKeys([char]177) } }
            elseif ($raw -match '"(volUp|volDown)"(?:,"steps":(\d+))?') { $ch = if ($Matches[1] -eq "volUp") { [char]175 } else { [char]174 }; $n = if ($Matches[2]) { [Math]::Min(12, [int]$Matches[2] * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { $ws.SendKeys($ch) } }
            return
        }
        $cmd = $raw | ConvertFrom-Json
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $lnkPath = Join-Path ([Environment]::GetFolderPath("Startup")) "Kronos Pro Widget.lnk"
    if ($cmd.type -eq "media") {
        if ($cmd.action -eq "toggle") { [KronosMediaKeys]::Tap(0xB3) }
        elseif ($cmd.action -eq "next") { [KronosMediaKeys]::Tap(0xB0) }
        elseif ($cmd.action -eq "volUp") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAF) } }
        elseif ($cmd.action -eq "volDown") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAE) } }
    } elseif ($cmd.type -eq "pinDesk") {
        $script:pinDesktop = [bool]$cmd.enabled
    } elseif ($cmd.type -eq "getMonitors") {
        Send-MonitorsJson
    } elseif ($cmd.type -eq "moveMon") {
        try { $idx = [int]$cmd.idx; $scrs = [System.Windows.Forms.Screen]::AllScreens; if ($idx -ge 0 -and $idx -lt $scrs.Length) { $b = $scrs[$idx].Bounds; $win.Left = $b.X; $win.Top = $b.Y; $win.Width = $b.Width; $win.Height = $b.Height } } catch {}
    } elseif ($cmd.type -eq "setLock") {
        $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
        if ($cmd.locked) { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null }
        else { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null }
    } elseif ($cmd.type -eq "setOpacity") {
        $win.Opacity = [double]$cmd.value } elseif ($cmd.type -eq "setStartup") {
        if ($cmd.enabled) {
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnkPath)
            $sc.TargetPath = "powershell.exe"
            $sc.Arguments = "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
            $sc.WorkingDirectory = $PSScriptRoot
            $sc.Save()
        } elseif (Test-Path $lnkPath) {
            Remove-Item $lnkPath -Force
        }
    } elseif ($cmd.type -eq "queryStartup") {
        $exists = (Test-Path $lnkPath).ToString().ToLower()
        $wv.CoreWebView2.PostWebMessageAsString("{`"type`":`"startupState`",`"enabled`":$exists}")
    }
})
    $wv.CoreWebView2.Navigate($uri)
})

$wv.add_NavigationCompleted({
    $wv.CoreWebView2.ExecuteScriptAsync("if(document.getElementById('drawer').classList.contains('open')) document.getElementById('btnCfg').click(); if(typeof dragMode!=='undefined' && dragMode) document.getElementById('btnDrag').click();") | Out-Null
})

$userData = Join-Path $env:LOCALAPPDATA "KronosProWeb\wv2profile"
$envTask = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null, $userData)
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(150)
$timer.Add_Tick({
    if ($envTask.IsCompleted) {
        $timer.Stop()
        $wv.EnsureCoreWebView2Async($envTask.Result) | Out-Null
    }
})
$timer.Start()

$telemTimer = New-Object System.Windows.Threading.DispatcherTimer
$telemTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$telemTimer.Add_Tick({
    if ($wv.CoreWebView2) {
        try {
            $cpu = [math]::Round((Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average / 100, 2)
            $os = Get-CimInstance Win32_OperatingSystem
            $ram = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / $os.TotalVisibleMemorySize, 2)
            $batObj = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
            $hasBat = [bool]$batObj
            $bat = if ($hasBat) { [math]::Round($batObj.EstimatedChargeRemaining / 100, 2) } else { 0 }
            $json = "{`"cpu`":$cpu,`"ram`":$ram,`"bat`":$bat,`"has_bat`":$($hasBat.ToString().ToLower()),`"temp`":46,`"net_bytes`":180000,`"disk_bytes`":420000}"
            $wv.CoreWebView2.PostWebMessageAsJson($json)
        } catch {}
    }
})
$telemTimer.Start()

$win.Add_Loaded({ $win.Activate() })
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    [KronosWin32]::RegisterHotKey($hwnd, 9001, 0x0003, 0x4C) | Out-Null # Ctrl+Alt+L
    $srcHwnd = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $srcHwnd.AddHook({
        param($hwnd, $msg, $wParam, $lParam, [ref]$handled)
        if ($msg -eq 0x0312 -and $wParam.ToInt32() -eq 9001) {
            $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
            $isLocked = ($ex -band 0x20) -ne 0
            if ($isLocked) {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":false}')
            } else {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":true}')
            }
            $handled = $true
        }
        return [IntPtr]::Zero
    })
})

$win.ShowDialog() | Out-Null
$dllPath = Join-Path $dllDir "KronosNativeHelpers_v1.dll"
if (-not (Test-Path $dllPath)) {
    Add-Type -OutputAssembly $dllPath -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosScreenCheck {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] static extern IntPtr GetDesktopWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    public static bool IsFullscreen(int sw, int sh) {
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero || fg == GetDesktopWindow() || fg == GetShellWindow()) return false;
        RECT r; if (!GetWindowRect(fg, out r)) return false;
        return (r.Left <= 0 && r.Top <= 0 && (r.Right - r.Left) >= sw && (r.Bottom - r.Top) >= sh);
    }
}
public class KronosFastAudio {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator { int NotImpl1(); int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice { int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface); }
    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation { int GetPeakValue(out float pfPeak); int GetMeteringChannelCount(out int pnChannelCount); int GetChannelsPeakValues(int u32ChannelCount, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] float[] afPeakValues); }
    private static IAudioMeterInformation _meter;
    public static string GetStereo() {
        try {
            if (_meter == null) {
                var enumr = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
                IMMDevice dev; if (enumr.GetDefaultAudioEndpoint(0, 1, out dev) != 0 || dev == null) enumr.GetDefaultAudioEndpoint(0, 0, out dev);
                Guid iid = new Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064");
                object o; dev.Activate(ref iid, 23, IntPtr.Zero, out o);
                _meter = (IAudioMeterInformation)o;
            }
            int ch = 0; _meter.GetMeteringChannelCount(out ch);
            if (ch >= 2) { float[] v = new float[ch]; _meter.GetChannelsPeakValues(ch, v); return v[0].ToString("F3", System.Globalization.CultureInfo.InvariantCulture) + "," + v[1].ToString("F3", System.Globalization.CultureInfo.InvariantCulture); }
            float pk = 0f; _meter.GetPeakValue(out pk);
            string s = pk.ToString("F3", System.Globalization.CultureInfo.InvariantCulture); return s + "," + s;
        } catch { _meter = null; return "0,0"; }
    }
}
"@
}
[System.Reflection.Assembly]::LoadFrom($dllPath) | Out-Null
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

trap {
    [System.Windows.Forms.MessageBox]::Show("Kronos Pro startup error:`n`n$($_.Exception.Message)`n`nLine: $($_.InvocationInfo.ScriptLineNumber)", "Kronos Pro Error", "OK", "Error") | Out-Null
    break
}

$localLib = Join-Path $PSScriptRoot "lib"
if (Test-Path $localLib) {
    $env:PATH = "$localLib;$env:PATH"
    Get-ChildItem $PSScriptRoot -Recurse | Unblock-File -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Core.dll")
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Wpf.dll")
} else {
    $wv2Root = "$env:LOCALAPPDATA\KronosProWeb"
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosRegion {
    [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateRoundRectRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect, int nWidthEllipse, int nHeightEllipse);
    [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr hrgnDest, IntPtr hrgnSrc1, IntPtr hrgnSrc2, int fnCombineMode);
    [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr hWnd, IntPtr hRgn, bool bRedraw);
}
"@
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosWin32 {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}
"@
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

$src = $PSScriptRoot
$wv2Dir = "$env:LOCALAPPDATA\KronosProWeb\wv2pkg"
$nativeSub = if ([Environment]::Is64BitProcess) { "win-x64" } else { "win-x86" }
$env:PATH = "$wv2Dir\runtimes\$nativeSub\native;" + $env:PATH


Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DwmGlass {
    [StructLayout(LayoutKind.Sequential)]
    public struct MARGINS { public int Left, Right, Top, Bottom; }
    [DllImport("dwmapi.dll")]
    public static extern int DwmExtendFrameIntoClientArea(IntPtr hWnd, ref MARGINS pMarInset);
}
"@

$win = New-Object System.Windows.Window
$win.WindowStyle = [System.Windows.WindowStyle]::None
$win.ResizeMode = [System.Windows.ResizeMode]::NoResize
$win.Background = [System.Windows.Media.Brushes]::Transparent
$win.ShowInTaskbar = $false
$_pb = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $win.Left = $_pb.X; $win.Top = $_pb.Y; $win.Width = $_pb.Width
$win.Height = $_pb.Height
$workArea = [System.Windows.SystemParameters]::WorkArea
$win.Left = $_pb.X
$win.Top = $_pb.Y

$wv = New-Object Microsoft.Web.WebView2.Wpf.WebView2
$wv.DefaultBackgroundColor = [System.Drawing.Color]::Transparent
$win.Content = $wv

Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $source = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $source.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
    $margins = New-Object DwmGlass+MARGINS
    $margins.Left = -1; $margins.Right = -1; $margins.Top = -1; $margins.Bottom = -1
    [DwmGlass]::DwmExtendFrameIntoClientArea($hwnd, [ref]$margins) | Out-Null
})

$tray = New-Object System.Windows.Forms.NotifyIcon
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap(64, 64)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::Transparent)

# Dark chronograph dial background
$bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 14, 18, 26))
$g.FillEllipse($bgBrush, 2, 2, 60, 60)

# Outer metallic bezel
$bezelPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(220, 75, 90, 115), 2.5)
$g.DrawEllipse($bezelPen, 3, 3, 58, 58)

# Cyan outer telemetry arc
$cyanPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0, 229, 255), 4.5)
$cyanPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$cyanPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($cyanPen, 9, 9, 46, 46, -90, 255)

# Amber inner time arc
$amberPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 255, 145, 0), 4.0)
$amberPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$amberPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($amberPen, 17, 17, 30, 30, -90, 195)

# Chronograph hands & center pin
$handPen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 3.0)
$handPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$handPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($handPen, 32, 32, 32, 16)
$g.DrawLine($handPen, 32, 32, 43, 37)
$pinBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0, 229, 255))
$g.FillEllipse($pinBrush, 28, 28, 8, 8)
$g.Dispose()

$kronosIcon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
$tray.Icon = $kronosIcon
$tray.Text = "Kronos Pro Desktop Widget"
$tray.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Items.Add("Toggle Drag & Drop Layout Mode", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnDrag').click()") }
}) | Out-Null
$menu.Items.Add("Configure Kronos Pro", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnCfg').click()") }
}) | Out-Null
$menu.Items.Add("Move to Top-Right", $null, { $win.Left = $_pb.X; $win.Top = $_pb.Y }) | Out-Null
$menu.Items.Add("Move to Center", $null, { $win.Left = ([System.Windows.SystemParameters]::WorkArea.Width - 575) / 2; $win.Top = ([System.Windows.SystemParameters]::WorkArea.Height - 575) / 2 }) | Out-Null
$menu.Items.Add("Quit Kronos Pro", $null, { $tray.Visible = $false; $tray.Dispose(); $win.Close() }) | Out-Null
$tray.ContextMenuStrip = $menu

$wv.add_CoreWebView2InitializationCompleted({
    $uri = (New-Object System.Uri((Join-Path $src "index.html"))).AbsoluteUri
        $audTimer = New-Object System.Windows.Threading.DispatcherTimer
    $audTimer.Interval = [TimeSpan]::FromMilliseconds(25)
        $script:audSilentTicks = 0; $script:audSentZero = $false
    $audTimer.Add_Tick({
        try {
            if ($wv -and $wv.CoreWebView2) {
                if (-not $script:fsChk) { $script:fsChk = 0; $script:wasFs = $false }
                if ($script:pinDesktop -and $win.WindowState -eq 'Minimized') { $win.WindowState = 'Normal' }
                if (($script:fsChk++ % 20) -eq 0) {
                    $sw = [int][System.Windows.SystemParameters]::PrimaryScreenWidth; $sh = [int][System.Windows.SystemParameters]::PrimaryScreenHeight
                    $isFs = [KronosScreenCheck]::IsFullscreen($sw, $sh)
                    if ($isFs -ne $script:wasFs) { $script:wasFs = $isFs; $wv.CoreWebView2.PostWebMessageAsString($(if ($isFs) { "PAUSE" } else { "RESUME" })); if ($isFs) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(1000) } }
                }
                if ($script:wasFs) { return }
                if (-not $script:mTick) { $script:mTick = 0; $script:lastMedia = "" }
                if (($script:mTick++ % 45) -eq 0) {
                    $mj = Get-NowPlayingJson
                    if ($mj -ne $script:lastMedia) { $script:lastMedia = $mj; $wv.CoreWebView2.PostWebMessageAsString("MEDIA:" + $mj) }
                }
                $val = [KronosFastAudio]::GetStereo()
                if ($val -eq "0.000,0.000" -or $val -eq "0,0") {
                    if (-not $script:audSentZero) { $wv.CoreWebView2.PostWebMessageAsString("0,0"); $script:audSentZero = $true }
                    if ($script:audSilentTicks -lt 80) { $script:audSilentTicks++ }
                    elseif ($audTimer.Interval.TotalMilliseconds -lt 250) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(250) }
                } else {
                    $script:audSilentTicks = 0; $script:audSentZero = $false
                    if ($audTimer.Interval.TotalMilliseconds -gt 25) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(25) }
                    $wv.CoreWebView2.PostWebMessageAsString($val)
                }
            }
        } catch {}
    })
    $wv.CoreWebView2.Add_NavigationCompleted({ $audTimer.Start() }); $audTimer.Start()
    $wv.CoreWebView2.Add_WebMessageReceived({
        param($s, $e)
                        $raw = $e.TryGetWebMessageAsString()
                if ($raw -and $raw.Contains('"hitZones"')) {
        try { $script:kronosHit = $raw | ConvertFrom-Json } catch {}
        return
    }
    if ($raw -and $raw.Contains('"editTagline"')) {
        if ($script:tagDlgOpen) { return }
        $script:tagDlgOpen = $true
        try {
            $u = $raw | ConvertFrom-Json
            $tIn = Join-Path $env:TEMP "k_tin.txt"; $tOut = Join-Path $env:TEMP "k_tout.txt"
            $tPs = Join-Path $PSScriptRoot "kronos_tag_dlg.ps1"
            if (-not (Test-Path $tPs)) { $tPs = Join-Path $env:TEMP "kronos_tag_dlg.ps1" }
            [IO.File]::WriteAllText($tIn, [string]$u.cur, [Text.UTF8Encoding]::new($false))
            if (Test-Path $tOut) { Remove-Item $tOut -Force }
            if (Test-Path $tPs) {
                $psi = New-Object System.Diagnostics.ProcessStartInfo("powershell.exe", "-NoProfile -Sta -ExecutionPolicy Bypass -File `"$tPs`" `"$tIn`" `"$tOut`""); $psi.CreateNoWindow = $true; $psi.UseShellExecute = $false; $proc = [System.Diagnostics.Process]::Start($psi); $proc.WaitForExit()
                if (Test-Path $tOut) {
                    $res = ([IO.File]::ReadAllText($tOut, [Text.UTF8Encoding]::new($false)) -replace '\|', ([char]0x2022)) -replace '\\','\\\\' -replace "'","\'"
                    $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onTaglineEdited && window._onTaglineEdited('$res')")
                }
            }
        } catch {} finally { $script:tagDlgOpen = $false }
        return
    }
    if ($raw -and $raw.Contains('"pickLogo"')) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            Add-Type -AssemblyName System.Drawing
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.Filter = "Images (*.png;*.jpg;*.jpeg;*.webp;*.bmp)|*.png;*.jpg;*.jpeg;*.webp;*.bmp"
            $dlg.Title = "Select Brand Logo Image"
            if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $srcImg = [System.Drawing.Image]::FromFile($dlg.FileName)
                $bmp = New-Object System.Drawing.Bitmap(128, 128)
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($srcImg, 0, 0, 128, 128)
                $ms = New-Object System.IO.MemoryStream
                $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
                $b64 = [Convert]::ToBase64String($ms.ToArray())
                $g.Dispose(); $bmp.Dispose(); $srcImg.Dispose(); $ms.Dispose()
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onLogoPicked && window._onLogoPicked('data:image/png;base64,$b64')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"checkUpdate"')) {
        try {
            $vFile = Join-Path $PSScriptRoot "version.txt"
            $localVer = if (Test-Path $vFile) { ([System.IO.File]::ReadAllText($vFile)).Trim() } else { "2.0.0" }
            $url = "https://githubusercontent.com" + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $remoteVer = ($wc.DownloadString($url)).Trim()
            $hasUpd = ($remoteVer -and $remoteVer -ne $localVer)
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('$localVer','$remoteVer',$($hasUpd.ToString().ToLower()))")
        } catch {
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('2.0.0','offline',false)")
        }
        return
    }
    if ($raw -and $raw.Contains('"applyUpdate"')) {
        try {
            $base = "https://githubusercontent.com"
            $ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $newHtml = $wc.DownloadString("$base/index.html?t=$ts")
            $newPs = $wc.DownloadString("$base/KronosDesktopWidget.ps1?t=$ts")
            $newVer = ($wc.DownloadString("$base/version.txt?t=$ts")).Trim()
            if ($newHtml.Length -gt 5000 -and $newPs.Length -gt 2000) {
                $u8 = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "index.html"), $newHtml, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "KronosDesktopWidget.ps1"), $newPs, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "version.txt"), $newVer, $u8)
                try { $script:kronosMutex.ReleaseMutex(); $script:kronosMutex.Dispose() } catch {}; Start-Process "powershell.exe" "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $PSScriptRoot 'KronosDesktopWidget.ps1')`""
                $win.Close()
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"exportJson"')) {
        try {
            $obj = $raw | ConvertFrom-Json
            $sfd = New-Object System.Windows.Forms.SaveFileDialog
            $sfd.Title = "Export Kronos Pro Profile (.json)"
            $sfd.Filter = "JSON Profile (*.json)|*.json"
            $sfd.FileName = "kronos-pro-profile.json"
            $sfd.InitialDirectory = [Environment]::GetFolderPath("Desktop")
            if ($sfd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                [System.IO.File]::WriteAllText($sfd.FileName, $obj.data, [System.Text.UTF8Encoding]::new($false))
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._flashProfileBtn && window._flashProfileBtn('btnExport','Exported!')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"importJson"')) {
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = "Import Kronos Pro Profile (.json)"
        $dlg.Filter = "JSON Profile (*.json)|*.json|All Files (*.*)|*.*"
        $dlg.InitialDirectory = [Environment]::GetFolderPath("Desktop")
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $jsonTxt = [System.IO.File]::ReadAllText($dlg.FileName, [System.Text.UTF8Encoding]::new($false))
            $b64 = [Convert]::ToBase64String([System.Text.UTF8Encoding]::new($false).GetBytes($jsonTxt))
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._applyImportedJson && window._applyImportedJson('$b64')")
        }
        return
    }
        if ($raw -and $raw.StartsWith('{"type":"media"')) {
            $ws = New-Object -ComObject WScript.Shell
            $sessions = @()
            try { if ($script:mediaMgr) { $sessions = @($script:mediaMgr.GetSessions()) } } catch {}
            if ($raw.Contains('"toggle"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TryTogglePlayPauseAsync() } catch {} } } else { $ws.SendKeys([char]179) } }
            elseif ($raw.Contains('"next"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipNextAsync() } catch {} } } else { $ws.SendKeys([char]176) } }
            elseif ($raw.Contains('"prev"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipPreviousAsync() } catch {} } } else { $ws.SendKeys([char]177) } }
            elseif ($raw -match '"(volUp|volDown)"(?:,"steps":(\d+))?') { $ch = if ($Matches[1] -eq "volUp") { [char]175 } else { [char]174 }; $n = if ($Matches[2]) { [Math]::Min(12, [int]$Matches[2] * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { $ws.SendKeys($ch) } }
            return
        }
        $cmd = $raw | ConvertFrom-Json
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $lnkPath = Join-Path ([Environment]::GetFolderPath("Startup")) "Kronos Pro Widget.lnk"
    if ($cmd.type -eq "media") {
        if ($cmd.action -eq "toggle") { [KronosMediaKeys]::Tap(0xB3) }
        elseif ($cmd.action -eq "next") { [KronosMediaKeys]::Tap(0xB0) }
        elseif ($cmd.action -eq "volUp") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAF) } }
        elseif ($cmd.action -eq "volDown") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAE) } }
    } elseif ($cmd.type -eq "pinDesk") {
        $script:pinDesktop = [bool]$cmd.enabled
    } elseif ($cmd.type -eq "getMonitors") {
        Send-MonitorsJson
    } elseif ($cmd.type -eq "moveMon") {
        try { $idx = [int]$cmd.idx; $scrs = [System.Windows.Forms.Screen]::AllScreens; if ($idx -ge 0 -and $idx -lt $scrs.Length) { $b = $scrs[$idx].Bounds; $win.Left = $b.X; $win.Top = $b.Y; $win.Width = $b.Width; $win.Height = $b.Height } } catch {}
    } elseif ($cmd.type -eq "setLock") {
        $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
        if ($cmd.locked) { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null }
        else { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null }
    } elseif ($cmd.type -eq "setOpacity") {
        $win.Opacity = [double]$cmd.value } elseif ($cmd.type -eq "setStartup") {
        if ($cmd.enabled) {
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnkPath)
            $sc.TargetPath = "powershell.exe"
            $sc.Arguments = "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
            $sc.WorkingDirectory = $PSScriptRoot
            $sc.Save()
        } elseif (Test-Path $lnkPath) {
            Remove-Item $lnkPath -Force
        }
    } elseif ($cmd.type -eq "queryStartup") {
        $exists = (Test-Path $lnkPath).ToString().ToLower()
        $wv.CoreWebView2.PostWebMessageAsString("{`"type`":`"startupState`",`"enabled`":$exists}")
    }
})
    $wv.CoreWebView2.Navigate($uri)
})

$wv.add_NavigationCompleted({
    $wv.CoreWebView2.ExecuteScriptAsync("if(document.getElementById('drawer').classList.contains('open')) document.getElementById('btnCfg').click(); if(typeof dragMode!=='undefined' && dragMode) document.getElementById('btnDrag').click();") | Out-Null
})

$userData = Join-Path $env:LOCALAPPDATA "KronosProWeb\wv2profile"
$envTask = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null, $userData)
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(150)
$timer.Add_Tick({
    if ($envTask.IsCompleted) {
        $timer.Stop()
        $wv.EnsureCoreWebView2Async($envTask.Result) | Out-Null
    }
})
$timer.Start()

$telemTimer = New-Object System.Windows.Threading.DispatcherTimer
$telemTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$telemTimer.Add_Tick({
    if ($wv.CoreWebView2) {
        try {
            $cpu = [math]::Round((Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average / 100, 2)
            $os = Get-CimInstance Win32_OperatingSystem
            $ram = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / $os.TotalVisibleMemorySize, 2)
            $batObj = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
            $hasBat = [bool]$batObj
            $bat = if ($hasBat) { [math]::Round($batObj.EstimatedChargeRemaining / 100, 2) } else { 0 }
            $json = "{`"cpu`":$cpu,`"ram`":$ram,`"bat`":$bat,`"has_bat`":$($hasBat.ToString().ToLower()),`"temp`":46,`"net_bytes`":180000,`"disk_bytes`":420000}"
            $wv.CoreWebView2.PostWebMessageAsJson($json)
        } catch {}
    }
})
$telemTimer.Start()

$win.Add_Loaded({ $win.Activate() })
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    [KronosWin32]::RegisterHotKey($hwnd, 9001, 0x0003, 0x4C) | Out-Null # Ctrl+Alt+L
    $srcHwnd = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $srcHwnd.AddHook({
        param($hwnd, $msg, $wParam, $lParam, [ref]$handled)
        if ($msg -eq 0x0312 -and $wParam.ToInt32() -eq 9001) {
            $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
            $isLocked = ($ex -band 0x20) -ne 0
            if ($isLocked) {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":false}')
            } else {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":true}')
            }
            $handled = $true
        }
        return [IntPtr]::Zero
    })
})

$win.ShowDialog() | Out-Null
pb.X; $win.Top = $dllDir = Join-Path $env:LOCALAPPDATA "KronosProWeb"; if (-not (Test-Path $dllDir)) { New-Item -ItemType Directory -Path $dllDir -Force | Out-Null }
$dllPath = Join-Path $dllDir "KronosNativeHelpers_v1.dll"
if (-not (Test-Path $dllPath)) {
    Add-Type -OutputAssembly $dllPath -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosScreenCheck {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] static extern IntPtr GetDesktopWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    public static bool IsFullscreen(int sw, int sh) {
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero || fg == GetDesktopWindow() || fg == GetShellWindow()) return false;
        RECT r; if (!GetWindowRect(fg, out r)) return false;
        return (r.Left <= 0 && r.Top <= 0 && (r.Right - r.Left) >= sw && (r.Bottom - r.Top) >= sh);
    }
}
public class KronosFastAudio {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator { int NotImpl1(); int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice { int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface); }
    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation { int GetPeakValue(out float pfPeak); int GetMeteringChannelCount(out int pnChannelCount); int GetChannelsPeakValues(int u32ChannelCount, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] float[] afPeakValues); }
    private static IAudioMeterInformation _meter;
    public static string GetStereo() {
        try {
            if (_meter == null) {
                var enumr = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
                IMMDevice dev; if (enumr.GetDefaultAudioEndpoint(0, 1, out dev) != 0 || dev == null) enumr.GetDefaultAudioEndpoint(0, 0, out dev);
                Guid iid = new Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064");
                object o; dev.Activate(ref iid, 23, IntPtr.Zero, out o);
                _meter = (IAudioMeterInformation)o;
            }
            int ch = 0; _meter.GetMeteringChannelCount(out ch);
            if (ch >= 2) { float[] v = new float[ch]; _meter.GetChannelsPeakValues(ch, v); return v[0].ToString("F3", System.Globalization.CultureInfo.InvariantCulture) + "," + v[1].ToString("F3", System.Globalization.CultureInfo.InvariantCulture); }
            float pk = 0f; _meter.GetPeakValue(out pk);
            string s = pk.ToString("F3", System.Globalization.CultureInfo.InvariantCulture); return s + "," + s;
        } catch { _meter = null; return "0,0"; }
    }
}
"@
}
[System.Reflection.Assembly]::LoadFrom($dllPath) | Out-Null
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

trap {
    [System.Windows.Forms.MessageBox]::Show("Kronos Pro startup error:`n`n$($_.Exception.Message)`n`nLine: $($_.InvocationInfo.ScriptLineNumber)", "Kronos Pro Error", "OK", "Error") | Out-Null
    break
}

$localLib = Join-Path $PSScriptRoot "lib"
if (Test-Path $localLib) {
    $env:PATH = "$localLib;$env:PATH"
    Get-ChildItem $PSScriptRoot -Recurse | Unblock-File -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Core.dll")
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Wpf.dll")
} else {
    $wv2Root = "$env:LOCALAPPDATA\KronosProWeb"
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosRegion {
    [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateRoundRectRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect, int nWidthEllipse, int nHeightEllipse);
    [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr hrgnDest, IntPtr hrgnSrc1, IntPtr hrgnSrc2, int fnCombineMode);
    [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr hWnd, IntPtr hRgn, bool bRedraw);
}
"@
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosWin32 {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}
"@
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

$src = $PSScriptRoot
$wv2Dir = "$env:LOCALAPPDATA\KronosProWeb\wv2pkg"
$nativeSub = if ([Environment]::Is64BitProcess) { "win-x64" } else { "win-x86" }
$env:PATH = "$wv2Dir\runtimes\$nativeSub\native;" + $env:PATH


Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DwmGlass {
    [StructLayout(LayoutKind.Sequential)]
    public struct MARGINS { public int Left, Right, Top, Bottom; }
    [DllImport("dwmapi.dll")]
    public static extern int DwmExtendFrameIntoClientArea(IntPtr hWnd, ref MARGINS pMarInset);
}
"@

$win = New-Object System.Windows.Window
$win.WindowStyle = [System.Windows.WindowStyle]::None
$win.ResizeMode = [System.Windows.ResizeMode]::NoResize
$win.Background = [System.Windows.Media.Brushes]::Transparent
$win.ShowInTaskbar = $false
$_pb = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $win.Left = $_pb.X; $win.Top = $_pb.Y; $win.Width = $_pb.Width
$win.Height = $_pb.Height
$workArea = [System.Windows.SystemParameters]::WorkArea
$win.Left = $_pb.X
$win.Top = $_pb.Y

$wv = New-Object Microsoft.Web.WebView2.Wpf.WebView2
$wv.DefaultBackgroundColor = [System.Drawing.Color]::Transparent
$win.Content = $wv

Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $source = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $source.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
    $margins = New-Object DwmGlass+MARGINS
    $margins.Left = -1; $margins.Right = -1; $margins.Top = -1; $margins.Bottom = -1
    [DwmGlass]::DwmExtendFrameIntoClientArea($hwnd, [ref]$margins) | Out-Null
})

$tray = New-Object System.Windows.Forms.NotifyIcon
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap(64, 64)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::Transparent)

# Dark chronograph dial background
$bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 14, 18, 26))
$g.FillEllipse($bgBrush, 2, 2, 60, 60)

# Outer metallic bezel
$bezelPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(220, 75, 90, 115), 2.5)
$g.DrawEllipse($bezelPen, 3, 3, 58, 58)

# Cyan outer telemetry arc
$cyanPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0, 229, 255), 4.5)
$cyanPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$cyanPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($cyanPen, 9, 9, 46, 46, -90, 255)

# Amber inner time arc
$amberPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 255, 145, 0), 4.0)
$amberPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$amberPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($amberPen, 17, 17, 30, 30, -90, 195)

# Chronograph hands & center pin
$handPen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 3.0)
$handPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$handPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($handPen, 32, 32, 32, 16)
$g.DrawLine($handPen, 32, 32, 43, 37)
$pinBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0, 229, 255))
$g.FillEllipse($pinBrush, 28, 28, 8, 8)
$g.Dispose()

$kronosIcon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
$tray.Icon = $kronosIcon
$tray.Text = "Kronos Pro Desktop Widget"
$tray.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Items.Add("Toggle Drag & Drop Layout Mode", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnDrag').click()") }
}) | Out-Null
$menu.Items.Add("Configure Kronos Pro", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnCfg').click()") }
}) | Out-Null
$menu.Items.Add("Move to Top-Right", $null, { $win.Left = $_pb.X; $win.Top = $_pb.Y }) | Out-Null
$menu.Items.Add("Move to Center", $null, { $win.Left = ([System.Windows.SystemParameters]::WorkArea.Width - 575) / 2; $win.Top = ([System.Windows.SystemParameters]::WorkArea.Height - 575) / 2 }) | Out-Null
$menu.Items.Add("Quit Kronos Pro", $null, { $tray.Visible = $false; $tray.Dispose(); $win.Close() }) | Out-Null
$tray.ContextMenuStrip = $menu

$wv.add_CoreWebView2InitializationCompleted({
    $uri = (New-Object System.Uri((Join-Path $src "index.html"))).AbsoluteUri
        $audTimer = New-Object System.Windows.Threading.DispatcherTimer
    $audTimer.Interval = [TimeSpan]::FromMilliseconds(25)
        $script:audSilentTicks = 0; $script:audSentZero = $false
    $audTimer.Add_Tick({
        try {
            if ($wv -and $wv.CoreWebView2) {
                if (-not $script:fsChk) { $script:fsChk = 0; $script:wasFs = $false }
                if ($script:pinDesktop -and $win.WindowState -eq 'Minimized') { $win.WindowState = 'Normal' }
                if (($script:fsChk++ % 20) -eq 0) {
                    $sw = [int][System.Windows.SystemParameters]::PrimaryScreenWidth; $sh = [int][System.Windows.SystemParameters]::PrimaryScreenHeight
                    $isFs = [KronosScreenCheck]::IsFullscreen($sw, $sh)
                    if ($isFs -ne $script:wasFs) { $script:wasFs = $isFs; $wv.CoreWebView2.PostWebMessageAsString($(if ($isFs) { "PAUSE" } else { "RESUME" })); if ($isFs) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(1000) } }
                }
                if ($script:wasFs) { return }
                if (-not $script:mTick) { $script:mTick = 0; $script:lastMedia = "" }
                if (($script:mTick++ % 45) -eq 0) {
                    $mj = Get-NowPlayingJson
                    if ($mj -ne $script:lastMedia) { $script:lastMedia = $mj; $wv.CoreWebView2.PostWebMessageAsString("MEDIA:" + $mj) }
                }
                $val = [KronosFastAudio]::GetStereo()
                if ($val -eq "0.000,0.000" -or $val -eq "0,0") {
                    if (-not $script:audSentZero) { $wv.CoreWebView2.PostWebMessageAsString("0,0"); $script:audSentZero = $true }
                    if ($script:audSilentTicks -lt 80) { $script:audSilentTicks++ }
                    elseif ($audTimer.Interval.TotalMilliseconds -lt 250) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(250) }
                } else {
                    $script:audSilentTicks = 0; $script:audSentZero = $false
                    if ($audTimer.Interval.TotalMilliseconds -gt 25) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(25) }
                    $wv.CoreWebView2.PostWebMessageAsString($val)
                }
            }
        } catch {}
    })
    $wv.CoreWebView2.Add_NavigationCompleted({ $audTimer.Start() }); $audTimer.Start()
    $wv.CoreWebView2.Add_WebMessageReceived({
        param($s, $e)
                        $raw = $e.TryGetWebMessageAsString()
                if ($raw -and $raw.Contains('"hitZones"')) {
        try { $script:kronosHit = $raw | ConvertFrom-Json } catch {}
        return
    }
    if ($raw -and $raw.Contains('"editTagline"')) {
        if ($script:tagDlgOpen) { return }
        $script:tagDlgOpen = $true
        try {
            $u = $raw | ConvertFrom-Json
            $tIn = Join-Path $env:TEMP "k_tin.txt"; $tOut = Join-Path $env:TEMP "k_tout.txt"
            $tPs = Join-Path $PSScriptRoot "kronos_tag_dlg.ps1"
            if (-not (Test-Path $tPs)) { $tPs = Join-Path $env:TEMP "kronos_tag_dlg.ps1" }
            [IO.File]::WriteAllText($tIn, [string]$u.cur, [Text.UTF8Encoding]::new($false))
            if (Test-Path $tOut) { Remove-Item $tOut -Force }
            if (Test-Path $tPs) {
                $psi = New-Object System.Diagnostics.ProcessStartInfo("powershell.exe", "-NoProfile -Sta -ExecutionPolicy Bypass -File `"$tPs`" `"$tIn`" `"$tOut`""); $psi.CreateNoWindow = $true; $psi.UseShellExecute = $false; $proc = [System.Diagnostics.Process]::Start($psi); $proc.WaitForExit()
                if (Test-Path $tOut) {
                    $res = ([IO.File]::ReadAllText($tOut, [Text.UTF8Encoding]::new($false)) -replace '\|', ([char]0x2022)) -replace '\\','\\\\' -replace "'","\'"
                    $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onTaglineEdited && window._onTaglineEdited('$res')")
                }
            }
        } catch {} finally { $script:tagDlgOpen = $false }
        return
    }
    if ($raw -and $raw.Contains('"pickLogo"')) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            Add-Type -AssemblyName System.Drawing
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.Filter = "Images (*.png;*.jpg;*.jpeg;*.webp;*.bmp)|*.png;*.jpg;*.jpeg;*.webp;*.bmp"
            $dlg.Title = "Select Brand Logo Image"
            if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $srcImg = [System.Drawing.Image]::FromFile($dlg.FileName)
                $bmp = New-Object System.Drawing.Bitmap(128, 128)
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($srcImg, 0, 0, 128, 128)
                $ms = New-Object System.IO.MemoryStream
                $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
                $b64 = [Convert]::ToBase64String($ms.ToArray())
                $g.Dispose(); $bmp.Dispose(); $srcImg.Dispose(); $ms.Dispose()
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onLogoPicked && window._onLogoPicked('data:image/png;base64,$b64')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"checkUpdate"')) {
        try {
            $vFile = Join-Path $PSScriptRoot "version.txt"
            $localVer = if (Test-Path $vFile) { ([System.IO.File]::ReadAllText($vFile)).Trim() } else { "2.0.0" }
            $url = "https://githubusercontent.com" + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $remoteVer = ($wc.DownloadString($url)).Trim()
            $hasUpd = ($remoteVer -and $remoteVer -ne $localVer)
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('$localVer','$remoteVer',$($hasUpd.ToString().ToLower()))")
        } catch {
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('2.0.0','offline',false)")
        }
        return
    }
    if ($raw -and $raw.Contains('"applyUpdate"')) {
        try {
            $base = "https://githubusercontent.com"
            $ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $newHtml = $wc.DownloadString("$base/index.html?t=$ts")
            $newPs = $wc.DownloadString("$base/KronosDesktopWidget.ps1?t=$ts")
            $newVer = ($wc.DownloadString("$base/version.txt?t=$ts")).Trim()
            if ($newHtml.Length -gt 5000 -and $newPs.Length -gt 2000) {
                $u8 = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "index.html"), $newHtml, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "KronosDesktopWidget.ps1"), $newPs, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "version.txt"), $newVer, $u8)
                try { $script:kronosMutex.ReleaseMutex(); $script:kronosMutex.Dispose() } catch {}; Start-Process "powershell.exe" "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $PSScriptRoot 'KronosDesktopWidget.ps1')`""
                $win.Close()
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"exportJson"')) {
        try {
            $obj = $raw | ConvertFrom-Json
            $sfd = New-Object System.Windows.Forms.SaveFileDialog
            $sfd.Title = "Export Kronos Pro Profile (.json)"
            $sfd.Filter = "JSON Profile (*.json)|*.json"
            $sfd.FileName = "kronos-pro-profile.json"
            $sfd.InitialDirectory = [Environment]::GetFolderPath("Desktop")
            if ($sfd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                [System.IO.File]::WriteAllText($sfd.FileName, $obj.data, [System.Text.UTF8Encoding]::new($false))
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._flashProfileBtn && window._flashProfileBtn('btnExport','Exported!')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"importJson"')) {
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = "Import Kronos Pro Profile (.json)"
        $dlg.Filter = "JSON Profile (*.json)|*.json|All Files (*.*)|*.*"
        $dlg.InitialDirectory = [Environment]::GetFolderPath("Desktop")
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $jsonTxt = [System.IO.File]::ReadAllText($dlg.FileName, [System.Text.UTF8Encoding]::new($false))
            $b64 = [Convert]::ToBase64String([System.Text.UTF8Encoding]::new($false).GetBytes($jsonTxt))
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._applyImportedJson && window._applyImportedJson('$b64')")
        }
        return
    }
        if ($raw -and $raw.StartsWith('{"type":"media"')) {
            $ws = New-Object -ComObject WScript.Shell
            $sessions = @()
            try { if ($script:mediaMgr) { $sessions = @($script:mediaMgr.GetSessions()) } } catch {}
            if ($raw.Contains('"toggle"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TryTogglePlayPauseAsync() } catch {} } } else { $ws.SendKeys([char]179) } }
            elseif ($raw.Contains('"next"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipNextAsync() } catch {} } } else { $ws.SendKeys([char]176) } }
            elseif ($raw.Contains('"prev"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipPreviousAsync() } catch {} } } else { $ws.SendKeys([char]177) } }
            elseif ($raw -match '"(volUp|volDown)"(?:,"steps":(\d+))?') { $ch = if ($Matches[1] -eq "volUp") { [char]175 } else { [char]174 }; $n = if ($Matches[2]) { [Math]::Min(12, [int]$Matches[2] * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { $ws.SendKeys($ch) } }
            return
        }
        $cmd = $raw | ConvertFrom-Json
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $lnkPath = Join-Path ([Environment]::GetFolderPath("Startup")) "Kronos Pro Widget.lnk"
    if ($cmd.type -eq "media") {
        if ($cmd.action -eq "toggle") { [KronosMediaKeys]::Tap(0xB3) }
        elseif ($cmd.action -eq "next") { [KronosMediaKeys]::Tap(0xB0) }
        elseif ($cmd.action -eq "volUp") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAF) } }
        elseif ($cmd.action -eq "volDown") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAE) } }
    } elseif ($cmd.type -eq "pinDesk") {
        $script:pinDesktop = [bool]$cmd.enabled
    } elseif ($cmd.type -eq "getMonitors") {
        Send-MonitorsJson
    } elseif ($cmd.type -eq "moveMon") {
        try { $idx = [int]$cmd.idx; $scrs = [System.Windows.Forms.Screen]::AllScreens; if ($idx -ge 0 -and $idx -lt $scrs.Length) { $b = $scrs[$idx].Bounds; $win.Left = $b.X; $win.Top = $b.Y; $win.Width = $b.Width; $win.Height = $b.Height } } catch {}
    } elseif ($cmd.type -eq "setLock") {
        $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
        if ($cmd.locked) { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null }
        else { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null }
    } elseif ($cmd.type -eq "setOpacity") {
        $win.Opacity = [double]$cmd.value } elseif ($cmd.type -eq "setStartup") {
        if ($cmd.enabled) {
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnkPath)
            $sc.TargetPath = "powershell.exe"
            $sc.Arguments = "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
            $sc.WorkingDirectory = $PSScriptRoot
            $sc.Save()
        } elseif (Test-Path $lnkPath) {
            Remove-Item $lnkPath -Force
        }
    } elseif ($cmd.type -eq "queryStartup") {
        $exists = (Test-Path $lnkPath).ToString().ToLower()
        $wv.CoreWebView2.PostWebMessageAsString("{`"type`":`"startupState`",`"enabled`":$exists}")
    }
})
    $wv.CoreWebView2.Navigate($uri)
})

$wv.add_NavigationCompleted({
    $wv.CoreWebView2.ExecuteScriptAsync("if(document.getElementById('drawer').classList.contains('open')) document.getElementById('btnCfg').click(); if(typeof dragMode!=='undefined' && dragMode) document.getElementById('btnDrag').click();") | Out-Null
})

$userData = Join-Path $env:LOCALAPPDATA "KronosProWeb\wv2profile"
$envTask = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null, $userData)
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(150)
$timer.Add_Tick({
    if ($envTask.IsCompleted) {
        $timer.Stop()
        $wv.EnsureCoreWebView2Async($envTask.Result) | Out-Null
    }
})
$timer.Start()

$telemTimer = New-Object System.Windows.Threading.DispatcherTimer
$telemTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$telemTimer.Add_Tick({
    if ($wv.CoreWebView2) {
        try {
            $cpu = [math]::Round((Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average / 100, 2)
            $os = Get-CimInstance Win32_OperatingSystem
            $ram = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / $os.TotalVisibleMemorySize, 2)
            $batObj = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
            $hasBat = [bool]$batObj
            $bat = if ($hasBat) { [math]::Round($batObj.EstimatedChargeRemaining / 100, 2) } else { 0 }
            $json = "{`"cpu`":$cpu,`"ram`":$ram,`"bat`":$bat,`"has_bat`":$($hasBat.ToString().ToLower()),`"temp`":46,`"net_bytes`":180000,`"disk_bytes`":420000}"
            $wv.CoreWebView2.PostWebMessageAsJson($json)
        } catch {}
    }
})
$telemTimer.Start()

$win.Add_Loaded({ $win.Activate() })
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    [KronosWin32]::RegisterHotKey($hwnd, 9001, 0x0003, 0x4C) | Out-Null # Ctrl+Alt+L
    $srcHwnd = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $srcHwnd.AddHook({
        param($hwnd, $msg, $wParam, $lParam, [ref]$handled)
        if ($msg -eq 0x0312 -and $wParam.ToInt32() -eq 9001) {
            $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
            $isLocked = ($ex -band 0x20) -ne 0
            if ($isLocked) {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":false}')
            } else {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":true}')
            }
            $handled = $true
        }
        return [IntPtr]::Zero
    })
})

$win.ShowDialog() | Out-Null
pb.Y; $win.Width = $dllDir = Join-Path $env:LOCALAPPDATA "KronosProWeb"; if (-not (Test-Path $dllDir)) { New-Item -ItemType Directory -Path $dllDir -Force | Out-Null }
$dllPath = Join-Path $dllDir "KronosNativeHelpers_v1.dll"
if (-not (Test-Path $dllPath)) {
    Add-Type -OutputAssembly $dllPath -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosScreenCheck {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] static extern IntPtr GetDesktopWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    public static bool IsFullscreen(int sw, int sh) {
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero || fg == GetDesktopWindow() || fg == GetShellWindow()) return false;
        RECT r; if (!GetWindowRect(fg, out r)) return false;
        return (r.Left <= 0 && r.Top <= 0 && (r.Right - r.Left) >= sw && (r.Bottom - r.Top) >= sh);
    }
}
public class KronosFastAudio {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator { int NotImpl1(); int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice { int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface); }
    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation { int GetPeakValue(out float pfPeak); int GetMeteringChannelCount(out int pnChannelCount); int GetChannelsPeakValues(int u32ChannelCount, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] float[] afPeakValues); }
    private static IAudioMeterInformation _meter;
    public static string GetStereo() {
        try {
            if (_meter == null) {
                var enumr = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
                IMMDevice dev; if (enumr.GetDefaultAudioEndpoint(0, 1, out dev) != 0 || dev == null) enumr.GetDefaultAudioEndpoint(0, 0, out dev);
                Guid iid = new Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064");
                object o; dev.Activate(ref iid, 23, IntPtr.Zero, out o);
                _meter = (IAudioMeterInformation)o;
            }
            int ch = 0; _meter.GetMeteringChannelCount(out ch);
            if (ch >= 2) { float[] v = new float[ch]; _meter.GetChannelsPeakValues(ch, v); return v[0].ToString("F3", System.Globalization.CultureInfo.InvariantCulture) + "," + v[1].ToString("F3", System.Globalization.CultureInfo.InvariantCulture); }
            float pk = 0f; _meter.GetPeakValue(out pk);
            string s = pk.ToString("F3", System.Globalization.CultureInfo.InvariantCulture); return s + "," + s;
        } catch { _meter = null; return "0,0"; }
    }
}
"@
}
[System.Reflection.Assembly]::LoadFrom($dllPath) | Out-Null
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

trap {
    [System.Windows.Forms.MessageBox]::Show("Kronos Pro startup error:`n`n$($_.Exception.Message)`n`nLine: $($_.InvocationInfo.ScriptLineNumber)", "Kronos Pro Error", "OK", "Error") | Out-Null
    break
}

$localLib = Join-Path $PSScriptRoot "lib"
if (Test-Path $localLib) {
    $env:PATH = "$localLib;$env:PATH"
    Get-ChildItem $PSScriptRoot -Recurse | Unblock-File -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Core.dll")
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Wpf.dll")
} else {
    $wv2Root = "$env:LOCALAPPDATA\KronosProWeb"
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosRegion {
    [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateRoundRectRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect, int nWidthEllipse, int nHeightEllipse);
    [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr hrgnDest, IntPtr hrgnSrc1, IntPtr hrgnSrc2, int fnCombineMode);
    [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr hWnd, IntPtr hRgn, bool bRedraw);
}
"@
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosWin32 {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}
"@
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

$src = $PSScriptRoot
$wv2Dir = "$env:LOCALAPPDATA\KronosProWeb\wv2pkg"
$nativeSub = if ([Environment]::Is64BitProcess) { "win-x64" } else { "win-x86" }
$env:PATH = "$wv2Dir\runtimes\$nativeSub\native;" + $env:PATH


Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DwmGlass {
    [StructLayout(LayoutKind.Sequential)]
    public struct MARGINS { public int Left, Right, Top, Bottom; }
    [DllImport("dwmapi.dll")]
    public static extern int DwmExtendFrameIntoClientArea(IntPtr hWnd, ref MARGINS pMarInset);
}
"@

$win = New-Object System.Windows.Window
$win.WindowStyle = [System.Windows.WindowStyle]::None
$win.ResizeMode = [System.Windows.ResizeMode]::NoResize
$win.Background = [System.Windows.Media.Brushes]::Transparent
$win.ShowInTaskbar = $false
$_pb = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $win.Left = $_pb.X; $win.Top = $_pb.Y; $win.Width = $_pb.Width
$win.Height = $_pb.Height
$workArea = [System.Windows.SystemParameters]::WorkArea
$win.Left = $_pb.X
$win.Top = $_pb.Y

$wv = New-Object Microsoft.Web.WebView2.Wpf.WebView2
$wv.DefaultBackgroundColor = [System.Drawing.Color]::Transparent
$win.Content = $wv

Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $source = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $source.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
    $margins = New-Object DwmGlass+MARGINS
    $margins.Left = -1; $margins.Right = -1; $margins.Top = -1; $margins.Bottom = -1
    [DwmGlass]::DwmExtendFrameIntoClientArea($hwnd, [ref]$margins) | Out-Null
})

$tray = New-Object System.Windows.Forms.NotifyIcon
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap(64, 64)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::Transparent)

# Dark chronograph dial background
$bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 14, 18, 26))
$g.FillEllipse($bgBrush, 2, 2, 60, 60)

# Outer metallic bezel
$bezelPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(220, 75, 90, 115), 2.5)
$g.DrawEllipse($bezelPen, 3, 3, 58, 58)

# Cyan outer telemetry arc
$cyanPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0, 229, 255), 4.5)
$cyanPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$cyanPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($cyanPen, 9, 9, 46, 46, -90, 255)

# Amber inner time arc
$amberPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 255, 145, 0), 4.0)
$amberPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$amberPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($amberPen, 17, 17, 30, 30, -90, 195)

# Chronograph hands & center pin
$handPen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 3.0)
$handPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$handPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($handPen, 32, 32, 32, 16)
$g.DrawLine($handPen, 32, 32, 43, 37)
$pinBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0, 229, 255))
$g.FillEllipse($pinBrush, 28, 28, 8, 8)
$g.Dispose()

$kronosIcon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
$tray.Icon = $kronosIcon
$tray.Text = "Kronos Pro Desktop Widget"
$tray.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Items.Add("Toggle Drag & Drop Layout Mode", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnDrag').click()") }
}) | Out-Null
$menu.Items.Add("Configure Kronos Pro", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnCfg').click()") }
}) | Out-Null
$menu.Items.Add("Move to Top-Right", $null, { $win.Left = $_pb.X; $win.Top = $_pb.Y }) | Out-Null
$menu.Items.Add("Move to Center", $null, { $win.Left = ([System.Windows.SystemParameters]::WorkArea.Width - 575) / 2; $win.Top = ([System.Windows.SystemParameters]::WorkArea.Height - 575) / 2 }) | Out-Null
$menu.Items.Add("Quit Kronos Pro", $null, { $tray.Visible = $false; $tray.Dispose(); $win.Close() }) | Out-Null
$tray.ContextMenuStrip = $menu

$wv.add_CoreWebView2InitializationCompleted({
    $uri = (New-Object System.Uri((Join-Path $src "index.html"))).AbsoluteUri
        $audTimer = New-Object System.Windows.Threading.DispatcherTimer
    $audTimer.Interval = [TimeSpan]::FromMilliseconds(25)
        $script:audSilentTicks = 0; $script:audSentZero = $false
    $audTimer.Add_Tick({
        try {
            if ($wv -and $wv.CoreWebView2) {
                if (-not $script:fsChk) { $script:fsChk = 0; $script:wasFs = $false }
                if ($script:pinDesktop -and $win.WindowState -eq 'Minimized') { $win.WindowState = 'Normal' }
                if (($script:fsChk++ % 20) -eq 0) {
                    $sw = [int][System.Windows.SystemParameters]::PrimaryScreenWidth; $sh = [int][System.Windows.SystemParameters]::PrimaryScreenHeight
                    $isFs = [KronosScreenCheck]::IsFullscreen($sw, $sh)
                    if ($isFs -ne $script:wasFs) { $script:wasFs = $isFs; $wv.CoreWebView2.PostWebMessageAsString($(if ($isFs) { "PAUSE" } else { "RESUME" })); if ($isFs) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(1000) } }
                }
                if ($script:wasFs) { return }
                if (-not $script:mTick) { $script:mTick = 0; $script:lastMedia = "" }
                if (($script:mTick++ % 45) -eq 0) {
                    $mj = Get-NowPlayingJson
                    if ($mj -ne $script:lastMedia) { $script:lastMedia = $mj; $wv.CoreWebView2.PostWebMessageAsString("MEDIA:" + $mj) }
                }
                $val = [KronosFastAudio]::GetStereo()
                if ($val -eq "0.000,0.000" -or $val -eq "0,0") {
                    if (-not $script:audSentZero) { $wv.CoreWebView2.PostWebMessageAsString("0,0"); $script:audSentZero = $true }
                    if ($script:audSilentTicks -lt 80) { $script:audSilentTicks++ }
                    elseif ($audTimer.Interval.TotalMilliseconds -lt 250) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(250) }
                } else {
                    $script:audSilentTicks = 0; $script:audSentZero = $false
                    if ($audTimer.Interval.TotalMilliseconds -gt 25) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(25) }
                    $wv.CoreWebView2.PostWebMessageAsString($val)
                }
            }
        } catch {}
    })
    $wv.CoreWebView2.Add_NavigationCompleted({ $audTimer.Start() }); $audTimer.Start()
    $wv.CoreWebView2.Add_WebMessageReceived({
        param($s, $e)
                        $raw = $e.TryGetWebMessageAsString()
                if ($raw -and $raw.Contains('"hitZones"')) {
        try { $script:kronosHit = $raw | ConvertFrom-Json } catch {}
        return
    }
    if ($raw -and $raw.Contains('"editTagline"')) {
        if ($script:tagDlgOpen) { return }
        $script:tagDlgOpen = $true
        try {
            $u = $raw | ConvertFrom-Json
            $tIn = Join-Path $env:TEMP "k_tin.txt"; $tOut = Join-Path $env:TEMP "k_tout.txt"
            $tPs = Join-Path $PSScriptRoot "kronos_tag_dlg.ps1"
            if (-not (Test-Path $tPs)) { $tPs = Join-Path $env:TEMP "kronos_tag_dlg.ps1" }
            [IO.File]::WriteAllText($tIn, [string]$u.cur, [Text.UTF8Encoding]::new($false))
            if (Test-Path $tOut) { Remove-Item $tOut -Force }
            if (Test-Path $tPs) {
                $psi = New-Object System.Diagnostics.ProcessStartInfo("powershell.exe", "-NoProfile -Sta -ExecutionPolicy Bypass -File `"$tPs`" `"$tIn`" `"$tOut`""); $psi.CreateNoWindow = $true; $psi.UseShellExecute = $false; $proc = [System.Diagnostics.Process]::Start($psi); $proc.WaitForExit()
                if (Test-Path $tOut) {
                    $res = ([IO.File]::ReadAllText($tOut, [Text.UTF8Encoding]::new($false)) -replace '\|', ([char]0x2022)) -replace '\\','\\\\' -replace "'","\'"
                    $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onTaglineEdited && window._onTaglineEdited('$res')")
                }
            }
        } catch {} finally { $script:tagDlgOpen = $false }
        return
    }
    if ($raw -and $raw.Contains('"pickLogo"')) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            Add-Type -AssemblyName System.Drawing
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.Filter = "Images (*.png;*.jpg;*.jpeg;*.webp;*.bmp)|*.png;*.jpg;*.jpeg;*.webp;*.bmp"
            $dlg.Title = "Select Brand Logo Image"
            if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $srcImg = [System.Drawing.Image]::FromFile($dlg.FileName)
                $bmp = New-Object System.Drawing.Bitmap(128, 128)
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($srcImg, 0, 0, 128, 128)
                $ms = New-Object System.IO.MemoryStream
                $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
                $b64 = [Convert]::ToBase64String($ms.ToArray())
                $g.Dispose(); $bmp.Dispose(); $srcImg.Dispose(); $ms.Dispose()
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onLogoPicked && window._onLogoPicked('data:image/png;base64,$b64')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"checkUpdate"')) {
        try {
            $vFile = Join-Path $PSScriptRoot "version.txt"
            $localVer = if (Test-Path $vFile) { ([System.IO.File]::ReadAllText($vFile)).Trim() } else { "2.0.0" }
            $url = "https://githubusercontent.com" + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $remoteVer = ($wc.DownloadString($url)).Trim()
            $hasUpd = ($remoteVer -and $remoteVer -ne $localVer)
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('$localVer','$remoteVer',$($hasUpd.ToString().ToLower()))")
        } catch {
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('2.0.0','offline',false)")
        }
        return
    }
    if ($raw -and $raw.Contains('"applyUpdate"')) {
        try {
            $base = "https://githubusercontent.com"
            $ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $newHtml = $wc.DownloadString("$base/index.html?t=$ts")
            $newPs = $wc.DownloadString("$base/KronosDesktopWidget.ps1?t=$ts")
            $newVer = ($wc.DownloadString("$base/version.txt?t=$ts")).Trim()
            if ($newHtml.Length -gt 5000 -and $newPs.Length -gt 2000) {
                $u8 = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "index.html"), $newHtml, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "KronosDesktopWidget.ps1"), $newPs, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "version.txt"), $newVer, $u8)
                try { $script:kronosMutex.ReleaseMutex(); $script:kronosMutex.Dispose() } catch {}; Start-Process "powershell.exe" "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $PSScriptRoot 'KronosDesktopWidget.ps1')`""
                $win.Close()
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"exportJson"')) {
        try {
            $obj = $raw | ConvertFrom-Json
            $sfd = New-Object System.Windows.Forms.SaveFileDialog
            $sfd.Title = "Export Kronos Pro Profile (.json)"
            $sfd.Filter = "JSON Profile (*.json)|*.json"
            $sfd.FileName = "kronos-pro-profile.json"
            $sfd.InitialDirectory = [Environment]::GetFolderPath("Desktop")
            if ($sfd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                [System.IO.File]::WriteAllText($sfd.FileName, $obj.data, [System.Text.UTF8Encoding]::new($false))
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._flashProfileBtn && window._flashProfileBtn('btnExport','Exported!')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"importJson"')) {
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = "Import Kronos Pro Profile (.json)"
        $dlg.Filter = "JSON Profile (*.json)|*.json|All Files (*.*)|*.*"
        $dlg.InitialDirectory = [Environment]::GetFolderPath("Desktop")
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $jsonTxt = [System.IO.File]::ReadAllText($dlg.FileName, [System.Text.UTF8Encoding]::new($false))
            $b64 = [Convert]::ToBase64String([System.Text.UTF8Encoding]::new($false).GetBytes($jsonTxt))
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._applyImportedJson && window._applyImportedJson('$b64')")
        }
        return
    }
        if ($raw -and $raw.StartsWith('{"type":"media"')) {
            $ws = New-Object -ComObject WScript.Shell
            $sessions = @()
            try { if ($script:mediaMgr) { $sessions = @($script:mediaMgr.GetSessions()) } } catch {}
            if ($raw.Contains('"toggle"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TryTogglePlayPauseAsync() } catch {} } } else { $ws.SendKeys([char]179) } }
            elseif ($raw.Contains('"next"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipNextAsync() } catch {} } } else { $ws.SendKeys([char]176) } }
            elseif ($raw.Contains('"prev"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipPreviousAsync() } catch {} } } else { $ws.SendKeys([char]177) } }
            elseif ($raw -match '"(volUp|volDown)"(?:,"steps":(\d+))?') { $ch = if ($Matches[1] -eq "volUp") { [char]175 } else { [char]174 }; $n = if ($Matches[2]) { [Math]::Min(12, [int]$Matches[2] * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { $ws.SendKeys($ch) } }
            return
        }
        $cmd = $raw | ConvertFrom-Json
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $lnkPath = Join-Path ([Environment]::GetFolderPath("Startup")) "Kronos Pro Widget.lnk"
    if ($cmd.type -eq "media") {
        if ($cmd.action -eq "toggle") { [KronosMediaKeys]::Tap(0xB3) }
        elseif ($cmd.action -eq "next") { [KronosMediaKeys]::Tap(0xB0) }
        elseif ($cmd.action -eq "volUp") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAF) } }
        elseif ($cmd.action -eq "volDown") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAE) } }
    } elseif ($cmd.type -eq "pinDesk") {
        $script:pinDesktop = [bool]$cmd.enabled
    } elseif ($cmd.type -eq "getMonitors") {
        Send-MonitorsJson
    } elseif ($cmd.type -eq "moveMon") {
        try { $idx = [int]$cmd.idx; $scrs = [System.Windows.Forms.Screen]::AllScreens; if ($idx -ge 0 -and $idx -lt $scrs.Length) { $b = $scrs[$idx].Bounds; $win.Left = $b.X; $win.Top = $b.Y; $win.Width = $b.Width; $win.Height = $b.Height } } catch {}
    } elseif ($cmd.type -eq "setLock") {
        $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
        if ($cmd.locked) { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null }
        else { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null }
    } elseif ($cmd.type -eq "setOpacity") {
        $win.Opacity = [double]$cmd.value } elseif ($cmd.type -eq "setStartup") {
        if ($cmd.enabled) {
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnkPath)
            $sc.TargetPath = "powershell.exe"
            $sc.Arguments = "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
            $sc.WorkingDirectory = $PSScriptRoot
            $sc.Save()
        } elseif (Test-Path $lnkPath) {
            Remove-Item $lnkPath -Force
        }
    } elseif ($cmd.type -eq "queryStartup") {
        $exists = (Test-Path $lnkPath).ToString().ToLower()
        $wv.CoreWebView2.PostWebMessageAsString("{`"type`":`"startupState`",`"enabled`":$exists}")
    }
})
    $wv.CoreWebView2.Navigate($uri)
})

$wv.add_NavigationCompleted({
    $wv.CoreWebView2.ExecuteScriptAsync("if(document.getElementById('drawer').classList.contains('open')) document.getElementById('btnCfg').click(); if(typeof dragMode!=='undefined' && dragMode) document.getElementById('btnDrag').click();") | Out-Null
})

$userData = Join-Path $env:LOCALAPPDATA "KronosProWeb\wv2profile"
$envTask = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null, $userData)
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(150)
$timer.Add_Tick({
    if ($envTask.IsCompleted) {
        $timer.Stop()
        $wv.EnsureCoreWebView2Async($envTask.Result) | Out-Null
    }
})
$timer.Start()

$telemTimer = New-Object System.Windows.Threading.DispatcherTimer
$telemTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$telemTimer.Add_Tick({
    if ($wv.CoreWebView2) {
        try {
            $cpu = [math]::Round((Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average / 100, 2)
            $os = Get-CimInstance Win32_OperatingSystem
            $ram = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / $os.TotalVisibleMemorySize, 2)
            $batObj = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
            $hasBat = [bool]$batObj
            $bat = if ($hasBat) { [math]::Round($batObj.EstimatedChargeRemaining / 100, 2) } else { 0 }
            $json = "{`"cpu`":$cpu,`"ram`":$ram,`"bat`":$bat,`"has_bat`":$($hasBat.ToString().ToLower()),`"temp`":46,`"net_bytes`":180000,`"disk_bytes`":420000}"
            $wv.CoreWebView2.PostWebMessageAsJson($json)
        } catch {}
    }
})
$telemTimer.Start()

$win.Add_Loaded({ $win.Activate() })
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    [KronosWin32]::RegisterHotKey($hwnd, 9001, 0x0003, 0x4C) | Out-Null # Ctrl+Alt+L
    $srcHwnd = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $srcHwnd.AddHook({
        param($hwnd, $msg, $wParam, $lParam, [ref]$handled)
        if ($msg -eq 0x0312 -and $wParam.ToInt32() -eq 9001) {
            $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
            $isLocked = ($ex -band 0x20) -ne 0
            if ($isLocked) {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":false}')
            } else {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":true}')
            }
            $handled = $true
        }
        return [IntPtr]::Zero
    })
})

$win.ShowDialog() | Out-Null
pb.Width; $win.Height = $dllDir = Join-Path $env:LOCALAPPDATA "KronosProWeb"; if (-not (Test-Path $dllDir)) { New-Item -ItemType Directory -Path $dllDir -Force | Out-Null }
$dllPath = Join-Path $dllDir "KronosNativeHelpers_v1.dll"
if (-not (Test-Path $dllPath)) {
    Add-Type -OutputAssembly $dllPath -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosScreenCheck {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] static extern IntPtr GetDesktopWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    public static bool IsFullscreen(int sw, int sh) {
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero || fg == GetDesktopWindow() || fg == GetShellWindow()) return false;
        RECT r; if (!GetWindowRect(fg, out r)) return false;
        return (r.Left <= 0 && r.Top <= 0 && (r.Right - r.Left) >= sw && (r.Bottom - r.Top) >= sh);
    }
}
public class KronosFastAudio {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator { int NotImpl1(); int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice { int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface); }
    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation { int GetPeakValue(out float pfPeak); int GetMeteringChannelCount(out int pnChannelCount); int GetChannelsPeakValues(int u32ChannelCount, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] float[] afPeakValues); }
    private static IAudioMeterInformation _meter;
    public static string GetStereo() {
        try {
            if (_meter == null) {
                var enumr = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
                IMMDevice dev; if (enumr.GetDefaultAudioEndpoint(0, 1, out dev) != 0 || dev == null) enumr.GetDefaultAudioEndpoint(0, 0, out dev);
                Guid iid = new Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064");
                object o; dev.Activate(ref iid, 23, IntPtr.Zero, out o);
                _meter = (IAudioMeterInformation)o;
            }
            int ch = 0; _meter.GetMeteringChannelCount(out ch);
            if (ch >= 2) { float[] v = new float[ch]; _meter.GetChannelsPeakValues(ch, v); return v[0].ToString("F3", System.Globalization.CultureInfo.InvariantCulture) + "," + v[1].ToString("F3", System.Globalization.CultureInfo.InvariantCulture); }
            float pk = 0f; _meter.GetPeakValue(out pk);
            string s = pk.ToString("F3", System.Globalization.CultureInfo.InvariantCulture); return s + "," + s;
        } catch { _meter = null; return "0,0"; }
    }
}
"@
}
[System.Reflection.Assembly]::LoadFrom($dllPath) | Out-Null
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

trap {
    [System.Windows.Forms.MessageBox]::Show("Kronos Pro startup error:`n`n$($_.Exception.Message)`n`nLine: $($_.InvocationInfo.ScriptLineNumber)", "Kronos Pro Error", "OK", "Error") | Out-Null
    break
}

$localLib = Join-Path $PSScriptRoot "lib"
if (Test-Path $localLib) {
    $env:PATH = "$localLib;$env:PATH"
    Get-ChildItem $PSScriptRoot -Recurse | Unblock-File -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Core.dll")
    Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Wpf.dll")
} else {
    $wv2Root = "$env:LOCALAPPDATA\KronosProWeb"
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosRegion {
    [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateRoundRectRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect, int nWidthEllipse, int nHeightEllipse);
    [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr hrgnDest, IntPtr hrgnSrc1, IntPtr hrgnSrc2, int fnCombineMode);
    [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr hWnd, IntPtr hRgn, bool bRedraw);
}
"@
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosWin32 {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}
"@
Add-Type -AssemblyName System.Runtime.WindowsRuntime -ErrorAction SilentlyContinue
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$script:asTaskMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await-WinRT($op, $type) { $t = $script:asTaskMethod.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(400) | Out-Null; return $t.Result }
$script:mediaMgr = $null; try { $script:mediaMgr = Await-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) } catch {}
function Get-NowPlayingJson {
    try {
        if (-not $script:mediaMgr) { return '{"playing":false}' }
        $s = $script:mediaMgr.GetCurrentSession(); if (-not $s) { return '{"playing":false}' }
        $pb = $s.GetPlaybackInfo(); $isPlay = ($pb -and $pb.PlaybackStatus -eq 'Playing')
        $info = Await-WinRT ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        $t = ($info.Title -replace '"','\"' -replace "`r|`n",' '); $a = ($info.Artist -replace '"','\"' -replace "`r|`n",' ')
        return ('{"playing":' + ($isPlay.ToString().ToLower()) + ',"title":"' + $t + '","artist":"' + $a + '"}')
    } catch { return '{"playing":false}' }
}
Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
$script:pinDesktop = $true
function Send-MonitorsJson {
    try {
        $scrs = [System.Windows.Forms.Screen]::AllScreens; $arr = @()
        for ($i = 0; $i -lt $scrs.Length; $i++) { $b = $scrs[$i].Bounds; $arr += ('{"idx":' + $i + ',"name":"Monitor ' + ($i+1) + ($(if($scrs[$i].Primary){' (Primary)'}else{''})) + '","x":' + $b.X + ',"y":' + $b.Y + ',"w":' + $b.Width + ',"h":' + $b.Height + '}') }
        $wv.CoreWebView2.PostWebMessageAsString("MONITORS:[" + ($arr -join ",") + "]")
    } catch {}
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KronosMediaKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    public static void Tap(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
}
"@
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

$src = $PSScriptRoot
$wv2Dir = "$env:LOCALAPPDATA\KronosProWeb\wv2pkg"
$nativeSub = if ([Environment]::Is64BitProcess) { "win-x64" } else { "win-x86" }
$env:PATH = "$wv2Dir\runtimes\$nativeSub\native;" + $env:PATH


Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DwmGlass {
    [StructLayout(LayoutKind.Sequential)]
    public struct MARGINS { public int Left, Right, Top, Bottom; }
    [DllImport("dwmapi.dll")]
    public static extern int DwmExtendFrameIntoClientArea(IntPtr hWnd, ref MARGINS pMarInset);
}
"@

$win = New-Object System.Windows.Window
$win.WindowStyle = [System.Windows.WindowStyle]::None
$win.ResizeMode = [System.Windows.ResizeMode]::NoResize
$win.Background = [System.Windows.Media.Brushes]::Transparent
$win.ShowInTaskbar = $false
$_pb = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $win.Left = $_pb.X; $win.Top = $_pb.Y; $win.Width = $_pb.Width
$win.Height = $_pb.Height
$workArea = [System.Windows.SystemParameters]::WorkArea
$win.Left = $_pb.X
$win.Top = $_pb.Y

$wv = New-Object Microsoft.Web.WebView2.Wpf.WebView2
$wv.DefaultBackgroundColor = [System.Drawing.Color]::Transparent
$win.Content = $wv

Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $source = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $source.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
    $margins = New-Object DwmGlass+MARGINS
    $margins.Left = -1; $margins.Right = -1; $margins.Top = -1; $margins.Bottom = -1
    [DwmGlass]::DwmExtendFrameIntoClientArea($hwnd, [ref]$margins) | Out-Null
})

$tray = New-Object System.Windows.Forms.NotifyIcon
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap(64, 64)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::Transparent)

# Dark chronograph dial background
$bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 14, 18, 26))
$g.FillEllipse($bgBrush, 2, 2, 60, 60)

# Outer metallic bezel
$bezelPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(220, 75, 90, 115), 2.5)
$g.DrawEllipse($bezelPen, 3, 3, 58, 58)

# Cyan outer telemetry arc
$cyanPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0, 229, 255), 4.5)
$cyanPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$cyanPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($cyanPen, 9, 9, 46, 46, -90, 255)

# Amber inner time arc
$amberPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 255, 145, 0), 4.0)
$amberPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$amberPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($amberPen, 17, 17, 30, 30, -90, 195)

# Chronograph hands & center pin
$handPen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 3.0)
$handPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$handPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($handPen, 32, 32, 32, 16)
$g.DrawLine($handPen, 32, 32, 43, 37)
$pinBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0, 229, 255))
$g.FillEllipse($pinBrush, 28, 28, 8, 8)
$g.Dispose()

$kronosIcon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
$tray.Icon = $kronosIcon
$tray.Text = "Kronos Pro Desktop Widget"
$tray.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Items.Add("Toggle Drag & Drop Layout Mode", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnDrag').click()") }
}) | Out-Null
$menu.Items.Add("Configure Kronos Pro", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnCfg').click()") }
}) | Out-Null
$menu.Items.Add("Move to Top-Right", $null, { $win.Left = $_pb.X; $win.Top = $_pb.Y }) | Out-Null
$menu.Items.Add("Move to Center", $null, { $win.Left = ([System.Windows.SystemParameters]::WorkArea.Width - 575) / 2; $win.Top = ([System.Windows.SystemParameters]::WorkArea.Height - 575) / 2 }) | Out-Null
$menu.Items.Add("Quit Kronos Pro", $null, { $tray.Visible = $false; $tray.Dispose(); $win.Close() }) | Out-Null
$tray.ContextMenuStrip = $menu

$wv.add_CoreWebView2InitializationCompleted({
    $uri = (New-Object System.Uri((Join-Path $src "index.html"))).AbsoluteUri
        $audTimer = New-Object System.Windows.Threading.DispatcherTimer
    $audTimer.Interval = [TimeSpan]::FromMilliseconds(25)
        $script:audSilentTicks = 0; $script:audSentZero = $false
    $audTimer.Add_Tick({
        try {
            if ($wv -and $wv.CoreWebView2) {
                if (-not $script:fsChk) { $script:fsChk = 0; $script:wasFs = $false }
                if ($script:pinDesktop -and $win.WindowState -eq 'Minimized') { $win.WindowState = 'Normal' }
                if (($script:fsChk++ % 20) -eq 0) {
                    $sw = [int][System.Windows.SystemParameters]::PrimaryScreenWidth; $sh = [int][System.Windows.SystemParameters]::PrimaryScreenHeight
                    $isFs = [KronosScreenCheck]::IsFullscreen($sw, $sh)
                    if ($isFs -ne $script:wasFs) { $script:wasFs = $isFs; $wv.CoreWebView2.PostWebMessageAsString($(if ($isFs) { "PAUSE" } else { "RESUME" })); if ($isFs) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(1000) } }
                }
                if ($script:wasFs) { return }
                if (-not $script:mTick) { $script:mTick = 0; $script:lastMedia = "" }
                if (($script:mTick++ % 45) -eq 0) {
                    $mj = Get-NowPlayingJson
                    if ($mj -ne $script:lastMedia) { $script:lastMedia = $mj; $wv.CoreWebView2.PostWebMessageAsString("MEDIA:" + $mj) }
                }
                $val = [KronosFastAudio]::GetStereo()
                if ($val -eq "0.000,0.000" -or $val -eq "0,0") {
                    if (-not $script:audSentZero) { $wv.CoreWebView2.PostWebMessageAsString("0,0"); $script:audSentZero = $true }
                    if ($script:audSilentTicks -lt 80) { $script:audSilentTicks++ }
                    elseif ($audTimer.Interval.TotalMilliseconds -lt 250) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(250) }
                } else {
                    $script:audSilentTicks = 0; $script:audSentZero = $false
                    if ($audTimer.Interval.TotalMilliseconds -gt 25) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(25) }
                    $wv.CoreWebView2.PostWebMessageAsString($val)
                }
            }
        } catch {}
    })
    $wv.CoreWebView2.Add_NavigationCompleted({ $audTimer.Start() }); $audTimer.Start()
    $wv.CoreWebView2.Add_WebMessageReceived({
        param($s, $e)
                        $raw = $e.TryGetWebMessageAsString()
                if ($raw -and $raw.Contains('"hitZones"')) {
        try { $script:kronosHit = $raw | ConvertFrom-Json } catch {}
        return
    }
    if ($raw -and $raw.Contains('"editTagline"')) {
        if ($script:tagDlgOpen) { return }
        $script:tagDlgOpen = $true
        try {
            $u = $raw | ConvertFrom-Json
            $tIn = Join-Path $env:TEMP "k_tin.txt"; $tOut = Join-Path $env:TEMP "k_tout.txt"
            $tPs = Join-Path $PSScriptRoot "kronos_tag_dlg.ps1"
            if (-not (Test-Path $tPs)) { $tPs = Join-Path $env:TEMP "kronos_tag_dlg.ps1" }
            [IO.File]::WriteAllText($tIn, [string]$u.cur, [Text.UTF8Encoding]::new($false))
            if (Test-Path $tOut) { Remove-Item $tOut -Force }
            if (Test-Path $tPs) {
                $psi = New-Object System.Diagnostics.ProcessStartInfo("powershell.exe", "-NoProfile -Sta -ExecutionPolicy Bypass -File `"$tPs`" `"$tIn`" `"$tOut`""); $psi.CreateNoWindow = $true; $psi.UseShellExecute = $false; $proc = [System.Diagnostics.Process]::Start($psi); $proc.WaitForExit()
                if (Test-Path $tOut) {
                    $res = ([IO.File]::ReadAllText($tOut, [Text.UTF8Encoding]::new($false)) -replace '\|', ([char]0x2022)) -replace '\\','\\\\' -replace "'","\'"
                    $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onTaglineEdited && window._onTaglineEdited('$res')")
                }
            }
        } catch {} finally { $script:tagDlgOpen = $false }
        return
    }
    if ($raw -and $raw.Contains('"pickLogo"')) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            Add-Type -AssemblyName System.Drawing
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.Filter = "Images (*.png;*.jpg;*.jpeg;*.webp;*.bmp)|*.png;*.jpg;*.jpeg;*.webp;*.bmp"
            $dlg.Title = "Select Brand Logo Image"
            if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $srcImg = [System.Drawing.Image]::FromFile($dlg.FileName)
                $bmp = New-Object System.Drawing.Bitmap(128, 128)
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($srcImg, 0, 0, 128, 128)
                $ms = New-Object System.IO.MemoryStream
                $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
                $b64 = [Convert]::ToBase64String($ms.ToArray())
                $g.Dispose(); $bmp.Dispose(); $srcImg.Dispose(); $ms.Dispose()
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onLogoPicked && window._onLogoPicked('data:image/png;base64,$b64')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"checkUpdate"')) {
        try {
            $vFile = Join-Path $PSScriptRoot "version.txt"
            $localVer = if (Test-Path $vFile) { ([System.IO.File]::ReadAllText($vFile)).Trim() } else { "2.0.0" }
            $url = "https://githubusercontent.com" + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $remoteVer = ($wc.DownloadString($url)).Trim()
            $hasUpd = ($remoteVer -and $remoteVer -ne $localVer)
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('$localVer','$remoteVer',$($hasUpd.ToString().ToLower()))")
        } catch {
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('2.0.0','offline',false)")
        }
        return
    }
    if ($raw -and $raw.Contains('"applyUpdate"')) {
        try {
            $base = "https://githubusercontent.com"
            $ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $newHtml = $wc.DownloadString("$base/index.html?t=$ts")
            $newPs = $wc.DownloadString("$base/KronosDesktopWidget.ps1?t=$ts")
            $newVer = ($wc.DownloadString("$base/version.txt?t=$ts")).Trim()
            if ($newHtml.Length -gt 5000 -and $newPs.Length -gt 2000) {
                $u8 = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "index.html"), $newHtml, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "KronosDesktopWidget.ps1"), $newPs, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "version.txt"), $newVer, $u8)
                try { $script:kronosMutex.ReleaseMutex(); $script:kronosMutex.Dispose() } catch {}; Start-Process "powershell.exe" "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $PSScriptRoot 'KronosDesktopWidget.ps1')`""
                $win.Close()
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"exportJson"')) {
        try {
            $obj = $raw | ConvertFrom-Json
            $sfd = New-Object System.Windows.Forms.SaveFileDialog
            $sfd.Title = "Export Kronos Pro Profile (.json)"
            $sfd.Filter = "JSON Profile (*.json)|*.json"
            $sfd.FileName = "kronos-pro-profile.json"
            $sfd.InitialDirectory = [Environment]::GetFolderPath("Desktop")
            if ($sfd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                [System.IO.File]::WriteAllText($sfd.FileName, $obj.data, [System.Text.UTF8Encoding]::new($false))
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._flashProfileBtn && window._flashProfileBtn('btnExport','Exported!')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"importJson"')) {
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = "Import Kronos Pro Profile (.json)"
        $dlg.Filter = "JSON Profile (*.json)|*.json|All Files (*.*)|*.*"
        $dlg.InitialDirectory = [Environment]::GetFolderPath("Desktop")
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $jsonTxt = [System.IO.File]::ReadAllText($dlg.FileName, [System.Text.UTF8Encoding]::new($false))
            $b64 = [Convert]::ToBase64String([System.Text.UTF8Encoding]::new($false).GetBytes($jsonTxt))
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._applyImportedJson && window._applyImportedJson('$b64')")
        }
        return
    }
        if ($raw -and $raw.StartsWith('{"type":"media"')) {
            $ws = New-Object -ComObject WScript.Shell
            $sessions = @()
            try { if ($script:mediaMgr) { $sessions = @($script:mediaMgr.GetSessions()) } } catch {}
            if ($raw.Contains('"toggle"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TryTogglePlayPauseAsync() } catch {} } } else { $ws.SendKeys([char]179) } }
            elseif ($raw.Contains('"next"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipNextAsync() } catch {} } } else { $ws.SendKeys([char]176) } }
            elseif ($raw.Contains('"prev"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipPreviousAsync() } catch {} } } else { $ws.SendKeys([char]177) } }
            elseif ($raw -match '"(volUp|volDown)"(?:,"steps":(\d+))?') { $ch = if ($Matches[1] -eq "volUp") { [char]175 } else { [char]174 }; $n = if ($Matches[2]) { [Math]::Min(12, [int]$Matches[2] * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { $ws.SendKeys($ch) } }
            return
        }
        $cmd = $raw | ConvertFrom-Json
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $lnkPath = Join-Path ([Environment]::GetFolderPath("Startup")) "Kronos Pro Widget.lnk"
    if ($cmd.type -eq "media") {
        if ($cmd.action -eq "toggle") { [KronosMediaKeys]::Tap(0xB3) }
        elseif ($cmd.action -eq "next") { [KronosMediaKeys]::Tap(0xB0) }
        elseif ($cmd.action -eq "volUp") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAF) } }
        elseif ($cmd.action -eq "volDown") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAE) } }
    } elseif ($cmd.type -eq "pinDesk") {
        $script:pinDesktop = [bool]$cmd.enabled
    } elseif ($cmd.type -eq "getMonitors") {
        Send-MonitorsJson
    } elseif ($cmd.type -eq "moveMon") {
        try { $idx = [int]$cmd.idx; $scrs = [System.Windows.Forms.Screen]::AllScreens; if ($idx -ge 0 -and $idx -lt $scrs.Length) { $b = $scrs[$idx].Bounds; $win.Left = $b.X; $win.Top = $b.Y; $win.Width = $b.Width; $win.Height = $b.Height } } catch {}
    } elseif ($cmd.type -eq "setLock") {
        $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
        if ($cmd.locked) { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null }
        else { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null }
    } elseif ($cmd.type -eq "setOpacity") {
        $win.Opacity = [double]$cmd.value } elseif ($cmd.type -eq "setStartup") {
        if ($cmd.enabled) {
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnkPath)
            $sc.TargetPath = "powershell.exe"
            $sc.Arguments = "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
            $sc.WorkingDirectory = $PSScriptRoot
            $sc.Save()
        } elseif (Test-Path $lnkPath) {
            Remove-Item $lnkPath -Force
        }
    } elseif ($cmd.type -eq "queryStartup") {
        $exists = (Test-Path $lnkPath).ToString().ToLower()
        $wv.CoreWebView2.PostWebMessageAsString("{`"type`":`"startupState`",`"enabled`":$exists}")
    }
})
    $wv.CoreWebView2.Navigate($uri)
})

$wv.add_NavigationCompleted({
    $wv.CoreWebView2.ExecuteScriptAsync("if(document.getElementById('drawer').classList.contains('open')) document.getElementById('btnCfg').click(); if(typeof dragMode!=='undefined' && dragMode) document.getElementById('btnDrag').click();") | Out-Null
})

$userData = Join-Path $env:LOCALAPPDATA "KronosProWeb\wv2profile"
$envTask = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null, $userData)
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(150)
$timer.Add_Tick({
    if ($envTask.IsCompleted) {
        $timer.Stop()
        $wv.EnsureCoreWebView2Async($envTask.Result) | Out-Null
    }
})
$timer.Start()

$telemTimer = New-Object System.Windows.Threading.DispatcherTimer
$telemTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$telemTimer.Add_Tick({
    if ($wv.CoreWebView2) {
        try {
            $cpu = [math]::Round((Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average / 100, 2)
            $os = Get-CimInstance Win32_OperatingSystem
            $ram = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / $os.TotalVisibleMemorySize, 2)
            $batObj = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
            $hasBat = [bool]$batObj
            $bat = if ($hasBat) { [math]::Round($batObj.EstimatedChargeRemaining / 100, 2) } else { 0 }
            $json = "{`"cpu`":$cpu,`"ram`":$ram,`"bat`":$bat,`"has_bat`":$($hasBat.ToString().ToLower()),`"temp`":46,`"net_bytes`":180000,`"disk_bytes`":420000}"
            $wv.CoreWebView2.PostWebMessageAsJson($json)
        } catch {}
    }
})
$telemTimer.Start()

$win.Add_Loaded({ $win.Activate() })
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    [KronosWin32]::RegisterHotKey($hwnd, 9001, 0x0003, 0x4C) | Out-Null # Ctrl+Alt+L
    $srcHwnd = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $srcHwnd.AddHook({
        param($hwnd, $msg, $wParam, $lParam, [ref]$handled)
        if ($msg -eq 0x0312 -and $wParam.ToInt32() -eq 9001) {
            $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
            $isLocked = ($ex -band 0x20) -ne 0
            if ($isLocked) {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":false}')
            } else {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":true}')
            }
            $handled = $true
        }
        return [IntPtr]::Zero
    })
})

$win.ShowDialog() | Out-Null
pb.Height
$workArea = [System.Windows.SystemParameters]::WorkArea
$win.Left = $_pb.X
$win.Top = $_pb.Y

$wv = New-Object Microsoft.Web.WebView2.Wpf.WebView2
$wv.DefaultBackgroundColor = [System.Drawing.Color]::Transparent
$win.Content = $wv

Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $source = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $source.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
    $margins = New-Object DwmGlass+MARGINS
    $margins.Left = -1; $margins.Right = -1; $margins.Top = -1; $margins.Bottom = -1
    [DwmGlass]::DwmExtendFrameIntoClientArea($hwnd, [ref]$margins) | Out-Null
})

$tray = New-Object System.Windows.Forms.NotifyIcon
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap(64, 64)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::Transparent)

# Dark chronograph dial background
$bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 14, 18, 26))
$g.FillEllipse($bgBrush, 2, 2, 60, 60)

# Outer metallic bezel
$bezelPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(220, 75, 90, 115), 2.5)
$g.DrawEllipse($bezelPen, 3, 3, 58, 58)

# Cyan outer telemetry arc
$cyanPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0, 229, 255), 4.5)
$cyanPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$cyanPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($cyanPen, 9, 9, 46, 46, -90, 255)

# Amber inner time arc
$amberPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 255, 145, 0), 4.0)
$amberPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$amberPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($amberPen, 17, 17, 30, 30, -90, 195)

# Chronograph hands & center pin
$handPen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 3.0)
$handPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$handPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($handPen, 32, 32, 32, 16)
$g.DrawLine($handPen, 32, 32, 43, 37)
$pinBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0, 229, 255))
$g.FillEllipse($pinBrush, 28, 28, 8, 8)
$g.Dispose()

$kronosIcon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
$tray.Icon = $kronosIcon
$tray.Text = "Kronos Pro Desktop Widget"
$tray.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Items.Add("Toggle Drag & Drop Layout Mode", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnDrag').click()") }
}) | Out-Null
$menu.Items.Add("Configure Kronos Pro", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnCfg').click()") }
}) | Out-Null
$menu.Items.Add("Move to Top-Right", $null, { $win.Left = $_pb.X; $win.Top = $_pb.Y }) | Out-Null
$menu.Items.Add("Move to Center", $null, { $win.Left = ([System.Windows.SystemParameters]::WorkArea.Width - 575) / 2; $win.Top = ([System.Windows.SystemParameters]::WorkArea.Height - 575) / 2 }) | Out-Null
$menu.Items.Add("Quit Kronos Pro", $null, { $tray.Visible = $false; $tray.Dispose(); $win.Close() }) | Out-Null
$tray.ContextMenuStrip = $menu

$wv.add_CoreWebView2InitializationCompleted({
    $uri = (New-Object System.Uri((Join-Path $src "index.html"))).AbsoluteUri
        $audTimer = New-Object System.Windows.Threading.DispatcherTimer
    $audTimer.Interval = [TimeSpan]::FromMilliseconds(25)
        $script:audSilentTicks = 0; $script:audSentZero = $false
    $audTimer.Add_Tick({
        try {
            if ($wv -and $wv.CoreWebView2) {
                if (-not $script:fsChk) { $script:fsChk = 0; $script:wasFs = $false }
                if ($script:pinDesktop -and $win.WindowState -eq 'Minimized') { $win.WindowState = 'Normal' }
                if (($script:fsChk++ % 20) -eq 0) {
                    $sw = [int][System.Windows.SystemParameters]::PrimaryScreenWidth; $sh = [int][System.Windows.SystemParameters]::PrimaryScreenHeight
                    $isFs = [KronosScreenCheck]::IsFullscreen($sw, $sh)
                    if ($isFs -ne $script:wasFs) { $script:wasFs = $isFs; $wv.CoreWebView2.PostWebMessageAsString($(if ($isFs) { "PAUSE" } else { "RESUME" })); if ($isFs) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(1000) } }
                }
                if ($script:wasFs) { return }
                if (-not $script:mTick) { $script:mTick = 0; $script:lastMedia = "" }
                if (($script:mTick++ % 45) -eq 0) {
                    $mj = Get-NowPlayingJson
                    if ($mj -ne $script:lastMedia) { $script:lastMedia = $mj; $wv.CoreWebView2.PostWebMessageAsString("MEDIA:" + $mj) }
                }
                $val = [KronosFastAudio]::GetStereo()
                if ($val -eq "0.000,0.000" -or $val -eq "0,0") {
                    if (-not $script:audSentZero) { $wv.CoreWebView2.PostWebMessageAsString("0,0"); $script:audSentZero = $true }
                    if ($script:audSilentTicks -lt 80) { $script:audSilentTicks++ }
                    elseif ($audTimer.Interval.TotalMilliseconds -lt 250) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(250) }
                } else {
                    $script:audSilentTicks = 0; $script:audSentZero = $false
                    if ($audTimer.Interval.TotalMilliseconds -gt 25) { $audTimer.Interval = [TimeSpan]::FromMilliseconds(25) }
                    $wv.CoreWebView2.PostWebMessageAsString($val)
                }
            }
        } catch {}
    })
    $wv.CoreWebView2.Add_NavigationCompleted({ $audTimer.Start() }); $audTimer.Start()
    $wv.CoreWebView2.Add_WebMessageReceived({
        param($s, $e)
                        $raw = $e.TryGetWebMessageAsString()
                if ($raw -and $raw.Contains('"hitZones"')) {
        try { $script:kronosHit = $raw | ConvertFrom-Json } catch {}
        return
    }
    if ($raw -and $raw.Contains('"editTagline"')) {
        if ($script:tagDlgOpen) { return }
        $script:tagDlgOpen = $true
        try {
            $u = $raw | ConvertFrom-Json
            $tIn = Join-Path $env:TEMP "k_tin.txt"; $tOut = Join-Path $env:TEMP "k_tout.txt"
            $tPs = Join-Path $PSScriptRoot "kronos_tag_dlg.ps1"
            if (-not (Test-Path $tPs)) { $tPs = Join-Path $env:TEMP "kronos_tag_dlg.ps1" }
            [IO.File]::WriteAllText($tIn, [string]$u.cur, [Text.UTF8Encoding]::new($false))
            if (Test-Path $tOut) { Remove-Item $tOut -Force }
            if (Test-Path $tPs) {
                $psi = New-Object System.Diagnostics.ProcessStartInfo("powershell.exe", "-NoProfile -Sta -ExecutionPolicy Bypass -File `"$tPs`" `"$tIn`" `"$tOut`""); $psi.CreateNoWindow = $true; $psi.UseShellExecute = $false; $proc = [System.Diagnostics.Process]::Start($psi); $proc.WaitForExit()
                if (Test-Path $tOut) {
                    $res = ([IO.File]::ReadAllText($tOut, [Text.UTF8Encoding]::new($false)) -replace '\|', ([char]0x2022)) -replace '\\','\\\\' -replace "'","\'"
                    $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onTaglineEdited && window._onTaglineEdited('$res')")
                }
            }
        } catch {} finally { $script:tagDlgOpen = $false }
        return
    }
    if ($raw -and $raw.Contains('"pickLogo"')) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            Add-Type -AssemblyName System.Drawing
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.Filter = "Images (*.png;*.jpg;*.jpeg;*.webp;*.bmp)|*.png;*.jpg;*.jpeg;*.webp;*.bmp"
            $dlg.Title = "Select Brand Logo Image"
            if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $srcImg = [System.Drawing.Image]::FromFile($dlg.FileName)
                $bmp = New-Object System.Drawing.Bitmap(128, 128)
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($srcImg, 0, 0, 128, 128)
                $ms = New-Object System.IO.MemoryStream
                $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
                $b64 = [Convert]::ToBase64String($ms.ToArray())
                $g.Dispose(); $bmp.Dispose(); $srcImg.Dispose(); $ms.Dispose()
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onLogoPicked && window._onLogoPicked('data:image/png;base64,$b64')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"checkUpdate"')) {
        try {
            $vFile = Join-Path $PSScriptRoot "version.txt"
            $localVer = if (Test-Path $vFile) { ([System.IO.File]::ReadAllText($vFile)).Trim() } else { "2.0.0" }
            $url = "https://githubusercontent.com" + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $remoteVer = ($wc.DownloadString($url)).Trim()
            $hasUpd = ($remoteVer -and $remoteVer -ne $localVer)
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('$localVer','$remoteVer',$($hasUpd.ToString().ToLower()))")
        } catch {
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._onUpdateCheck && window._onUpdateCheck('2.0.0','offline',false)")
        }
        return
    }
    if ($raw -and $raw.Contains('"applyUpdate"')) {
        try {
            $base = "https://githubusercontent.com"
            $ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $wc = New-Object System.Net.WebClient
            $newHtml = $wc.DownloadString("$base/index.html?t=$ts")
            $newPs = $wc.DownloadString("$base/KronosDesktopWidget.ps1?t=$ts")
            $newVer = ($wc.DownloadString("$base/version.txt?t=$ts")).Trim()
            if ($newHtml.Length -gt 5000 -and $newPs.Length -gt 2000) {
                $u8 = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "index.html"), $newHtml, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "KronosDesktopWidget.ps1"), $newPs, $u8)
                [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "version.txt"), $newVer, $u8)
                try { $script:kronosMutex.ReleaseMutex(); $script:kronosMutex.Dispose() } catch {}; Start-Process "powershell.exe" "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $PSScriptRoot 'KronosDesktopWidget.ps1')`""
                $win.Close()
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"exportJson"')) {
        try {
            $obj = $raw | ConvertFrom-Json
            $sfd = New-Object System.Windows.Forms.SaveFileDialog
            $sfd.Title = "Export Kronos Pro Profile (.json)"
            $sfd.Filter = "JSON Profile (*.json)|*.json"
            $sfd.FileName = "kronos-pro-profile.json"
            $sfd.InitialDirectory = [Environment]::GetFolderPath("Desktop")
            if ($sfd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                [System.IO.File]::WriteAllText($sfd.FileName, $obj.data, [System.Text.UTF8Encoding]::new($false))
                $null = $wv.CoreWebView2.ExecuteScriptAsync("window._flashProfileBtn && window._flashProfileBtn('btnExport','Exported!')")
            }
        } catch {}
        return
    }
    if ($raw -and $raw.Contains('"importJson"')) {
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = "Import Kronos Pro Profile (.json)"
        $dlg.Filter = "JSON Profile (*.json)|*.json|All Files (*.*)|*.*"
        $dlg.InitialDirectory = [Environment]::GetFolderPath("Desktop")
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $jsonTxt = [System.IO.File]::ReadAllText($dlg.FileName, [System.Text.UTF8Encoding]::new($false))
            $b64 = [Convert]::ToBase64String([System.Text.UTF8Encoding]::new($false).GetBytes($jsonTxt))
            $null = $wv.CoreWebView2.ExecuteScriptAsync("window._applyImportedJson && window._applyImportedJson('$b64')")
        }
        return
    }
        if ($raw -and $raw.StartsWith('{"type":"media"')) {
            $ws = New-Object -ComObject WScript.Shell
            $sessions = @()
            try { if ($script:mediaMgr) { $sessions = @($script:mediaMgr.GetSessions()) } } catch {}
            if ($raw.Contains('"toggle"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TryTogglePlayPauseAsync() } catch {} } } else { $ws.SendKeys([char]179) } }
            elseif ($raw.Contains('"next"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipNextAsync() } catch {} } } else { $ws.SendKeys([char]176) } }
            elseif ($raw.Contains('"prev"')) { if ($sessions.Count -gt 0) { foreach ($s in $sessions) { try { $null = $s.TrySkipPreviousAsync() } catch {} } } else { $ws.SendKeys([char]177) } }
            elseif ($raw -match '"(volUp|volDown)"(?:,"steps":(\d+))?') { $ch = if ($Matches[1] -eq "volUp") { [char]175 } else { [char]174 }; $n = if ($Matches[2]) { [Math]::Min(12, [int]$Matches[2] * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { $ws.SendKeys($ch) } }
            return
        }
        $cmd = $raw | ConvertFrom-Json
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $lnkPath = Join-Path ([Environment]::GetFolderPath("Startup")) "Kronos Pro Widget.lnk"
    if ($cmd.type -eq "media") {
        if ($cmd.action -eq "toggle") { [KronosMediaKeys]::Tap(0xB3) }
        elseif ($cmd.action -eq "next") { [KronosMediaKeys]::Tap(0xB0) }
        elseif ($cmd.action -eq "volUp") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAF) } }
        elseif ($cmd.action -eq "volDown") { $n = if ($cmd.steps) { [Math]::Min(12, [int]$cmd.steps * 2) } else { 2 }; for ($i=0; $i -lt $n; $i++) { [KronosMediaKeys]::Tap(0xAE) } }
    } elseif ($cmd.type -eq "pinDesk") {
        $script:pinDesktop = [bool]$cmd.enabled
    } elseif ($cmd.type -eq "getMonitors") {
        Send-MonitorsJson
    } elseif ($cmd.type -eq "moveMon") {
        try { $idx = [int]$cmd.idx; $scrs = [System.Windows.Forms.Screen]::AllScreens; if ($idx -ge 0 -and $idx -lt $scrs.Length) { $b = $scrs[$idx].Bounds; $win.Left = $b.X; $win.Top = $b.Y; $win.Width = $b.Width; $win.Height = $b.Height } } catch {}
    } elseif ($cmd.type -eq "setLock") {
        $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
        if ($cmd.locked) { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null }
        else { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null }
    } elseif ($cmd.type -eq "setOpacity") {
        $win.Opacity = [double]$cmd.value } elseif ($cmd.type -eq "setStartup") {
        if ($cmd.enabled) {
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnkPath)
            $sc.TargetPath = "powershell.exe"
            $sc.Arguments = "-NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
            $sc.WorkingDirectory = $PSScriptRoot
            $sc.Save()
        } elseif (Test-Path $lnkPath) {
            Remove-Item $lnkPath -Force
        }
    } elseif ($cmd.type -eq "queryStartup") {
        $exists = (Test-Path $lnkPath).ToString().ToLower()
        $wv.CoreWebView2.PostWebMessageAsString("{`"type`":`"startupState`",`"enabled`":$exists}")
    }
})
    $wv.CoreWebView2.Navigate($uri)
})

$wv.add_NavigationCompleted({
    $wv.CoreWebView2.ExecuteScriptAsync("if(document.getElementById('drawer').classList.contains('open')) document.getElementById('btnCfg').click(); if(typeof dragMode!=='undefined' && dragMode) document.getElementById('btnDrag').click();") | Out-Null
})

$userData = Join-Path $env:LOCALAPPDATA "KronosProWeb\wv2profile"
$envTask = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null, $userData)
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(150)
$timer.Add_Tick({
    if ($envTask.IsCompleted) {
        $timer.Stop()
        $wv.EnsureCoreWebView2Async($envTask.Result) | Out-Null
    }
})
$timer.Start()

$telemTimer = New-Object System.Windows.Threading.DispatcherTimer
$telemTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$telemTimer.Add_Tick({
    if ($wv.CoreWebView2) {
        try {
            $cpu = [math]::Round((Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average / 100, 2)
            $os = Get-CimInstance Win32_OperatingSystem
            $ram = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / $os.TotalVisibleMemorySize, 2)
            $batObj = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
            $hasBat = [bool]$batObj
            $bat = if ($hasBat) { [math]::Round($batObj.EstimatedChargeRemaining / 100, 2) } else { 0 }
            $json = "{`"cpu`":$cpu,`"ram`":$ram,`"bat`":$bat,`"has_bat`":$($hasBat.ToString().ToLower()),`"temp`":46,`"net_bytes`":180000,`"disk_bytes`":420000}"
            $wv.CoreWebView2.PostWebMessageAsJson($json)
        } catch {}
    }
})
$telemTimer.Start()

$win.Add_Loaded({ $win.Activate() })
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosRgn { [DllImport("gdi32.dll")] public static extern IntPtr CreateRectRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern IntPtr CreateEllipticRgn(int x1, int y1, int x2, int y2); [DllImport("gdi32.dll")] public static extern int CombineRgn(IntPtr d, IntPtr s1, IntPtr s2, int m); [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o); [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr r, bool b); }' -ErrorAction SilentlyContinue
$script:lastRgnSig = ""
$hitTimer = New-Object System.Windows.Threading.DispatcherTimer
$hitTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$hitTimer.Add_Tick({
    try {
        $hz = $script:kronosHit; if (-not $hz -or -not $hz.dial -or $hz.dial.r -lt 20) { return }
        $sig = ($hz | ConvertTo-Json -Compress); if ($sig -eq $script:lastRgnSig) { return }; $script:lastRgnSig = $sig
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; if ($hwnd -eq [IntPtr]::Zero) { return }
        if ($hz.full) { [KronosRgn]::SetWindowRgn($hwnd, [IntPtr]::Zero, $true) | Out-Null; return }
        $dpi = ([System.Windows.PresentationSource]::FromVisual($win)).CompositionTarget.TransformToDevice.M11; if (-not $dpi) { $dpi = 1 }
        $dx = [int]($hz.dial.x * $dpi); $dy = [int]($hz.dial.y * $dpi); $dr = [int]($hz.dial.r * $dpi)
        $comb = [KronosRgn]::CreateEllipticRgn($dx - $dr, $dy - $dr, $dx + $dr, $dy + $dr)
        foreach ($extra in @($hz.sen, $hz.date)) { if ($extra -and $extra.r -gt 5) { $ex = [int]($extra.x * $dpi); $ey = [int]($extra.y * $dpi); $er = [int]($extra.r * $dpi); $re = [KronosRgn]::CreateEllipticRgn($ex - $er, $ey - $er, $ex + $er, $ey + $er); [KronosRgn]::CombineRgn($comb, $comb, $re, 2) | Out-Null; [KronosRgn]::DeleteObject($re) | Out-Null } }
        if ($hz.rects) { foreach ($rc in $hz.rects) { $r2 = [KronosRgn]::CreateRectRgn([int]($rc[0]*$dpi), [int]($rc[1]*$dpi), [int]($rc[2]*$dpi), [int]($rc[3]*$dpi)); [KronosRgn]::CombineRgn($comb, $comb, $r2, 2) | Out-Null; [KronosRgn]::DeleteObject($r2) | Out-Null } }
        [KronosRgn]::SetWindowRgn($hwnd, $comb, $true) | Out-Null
    } catch {}
})
$hitTimer.Start()
$win.Add_SourceInitialized({
    Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public class KronosDeskZ { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int n); [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int n, int v); }' -ErrorAction SilentlyContinue
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $null = [KronosDeskZ]::SetWindowLong($hwnd, -20, ([KronosDeskZ]::GetWindowLong($hwnd, -20) -bor 0x08000000))
    $null = [KronosDeskZ]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, 0, 0, 0x0013)
    $win.Add_Activated({ $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle; $null = [KronosDeskZ]::SetWindowPos($h, [IntPtr]1, 0, 0, 0, 0, 0x0013) })
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    [KronosWin32]::RegisterHotKey($hwnd, 9001, 0x0003, 0x4C) | Out-Null # Ctrl+Alt+L
    $srcHwnd = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $srcHwnd.AddHook({
        param($hwnd, $msg, $wParam, $lParam, [ref]$handled)
        if ($msg -eq 0x0312 -and $wParam.ToInt32() -eq 9001) {
            $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
            $isLocked = ($ex -band 0x20) -ne 0
            if ($isLocked) {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":false}')
            } else {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null
                $wv.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":true}')
            }
            $handled = $true
        }
        return [IntPtr]::Zero
    })
})

$win.ShowDialog() | Out-Null
