$ErrorActionPreference = "Stop"
Add-Type -AssemblyName PresentationFramework
trap {
    [System.Windows.MessageBox]::Show("Kronos Pro startup error:`n`n$($_.Exception.Message)`n`nAt line $($_.InvocationInfo.ScriptLineNumber)", "Kronos Pro Error", "OK", "Error") | Out-Null
    break
}

# Verify Edge WebView2 Runtime is installed on this Windows PC
$wv2Keys = @(
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}",
    "HKLM:\SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}",
    "HKCU:\Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}"
)
$hasRuntime = $false
foreach ($k in $wv2Keys) { if (Test-Path $k) { $hasRuntime = $true; break } }
if (-not $hasRuntime) {
    [System.Windows.MessageBox]::Show("Microsoft Edge WebView2 Runtime is missing on this PC.`n`nPlease install 'Microsoft Edge WebView2 Runtime (Evergreen Bootstrapper)' from Microsoft and relaunch Kronos Pro.", "Kronos Pro - Missing WebView2 Runtime", "OK", "Warning") | Out-Null
    exit 1
}

$localLib = Join-Path $PSScriptRoot "lib"
$env:PATH = "$localLib;$env:PATH"
Get-ChildItem $PSScriptRoot -Recurse | Unblock-File -ErrorAction SilentlyContinue
Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Core.dll")
Add-Type -Path (Join-Path $localLib "Microsoft.Web.WebView2.Wpf.dll")
)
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
$win.Width = 560
$win.Height = 560
$workArea = [System.Windows.SystemParameters]::WorkArea
$win.Left = [System.Windows.SystemParameters]::WorkArea.Width - 575
$win.Top = 20

$wv = New-Object Microsoft.Web.WebView2.Wpf.WebView2
$wv.DefaultBackgroundColor = [System.Drawing.Color]::Transparent
$win.Content = $wv

$win.Add_SourceInitialized({
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $source = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $source.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
    $margins = New-Object DwmGlass+MARGINS
    $margins.Left = -1; $margins.Right = -1; $margins.Top = -1; $margins.Bottom = -1
    [DwmGlass]::DwmExtendFrameIntoClientArea($hwnd, [ref]$margins) | Out-Null
})

$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.SystemIcons]::Application
$tray.Text = "Kronos Pro Desktop Widget"
$tray.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Items.Add("Toggle Drag & Drop Layout Mode", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnDrag').click()") }
}) | Out-Null
$menu.Items.Add("Configure Kronos Pro", $null, {
    if ($wv.CoreWebView2) { $wv.CoreWebView2.ExecuteScriptAsync("document.getElementById('btnCfg').click()") }
}) | Out-Null
$menu.Items.Add("Move to Top-Right", $null, { $win.Left = [System.Windows.SystemParameters]::WorkArea.Width - 575; $win.Top = 20 }) | Out-Null
$menu.Items.Add("Move to Center", $null, { $win.Left = ([System.Windows.SystemParameters]::WorkArea.Width - 575) / 2; $win.Top = ([System.Windows.SystemParameters]::WorkArea.Height - 575) / 2 }) | Out-Null
$menu.Items.Add("Quit Kronos Pro", $null, { $tray.Visible = $false; $tray.Dispose(); $win.Close() }) | Out-Null
$tray.ContextMenuStrip = $menu

$wv.add_CoreWebView2InitializationCompleted({
    $uri = (New-Object System.Uri((Join-Path $src "index.html"))).AbsoluteUri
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
$win.Add_SourceInitialized({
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
                $web.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":false}')
            } else {
                [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null
                $web.CoreWebView2.PostWebMessageAsString('{"type":"lockState","locked":true}')
            }
            $handled = $true
        }
        return [IntPtr]::Zero
    })
})

$web.CoreWebView2.Add_WebMessageReceived({
    param($s, $e)
    $cmd = $e.TryGetWebMessageAsString() | ConvertFrom-Json
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $lnkPath = Join-Path ([Environment]::GetFolderPath("Startup")) "Kronos Pro Widget.lnk"
    if ($cmd.type -eq "setLock") {
        $ex = [KronosWin32]::GetWindowLong($hwnd, -20)
        if ($cmd.locked) { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -bor 0x20)) | Out-Null }
        else { [KronosWin32]::SetWindowLong($hwnd, -20, ($ex -band (-bnot 0x20))) | Out-Null }
    } elseif ($cmd.type -eq "setOpacity") {
        $win.Opacity = [double]$cmd.value } elseif ($cmd.type -eq "setStartup") {
        if ($cmd.enabled) {
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnkPath)
            $sc.TargetPath = "powershell.exe"
            $sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
            $sc.WorkingDirectory = $PSScriptRoot
            $sc.Save()
        } elseif (Test-Path $lnkPath) {
            Remove-Item $lnkPath -Force
        }
    } elseif ($cmd.type -eq "queryStartup") {
        $exists = (Test-Path $lnkPath).ToString().ToLower()
        $web.CoreWebView2.PostWebMessageAsString("{`"type`":`"startupState`",`"enabled`":$exists}")
    }
})


$win.ShowDialog() | Out-Null
