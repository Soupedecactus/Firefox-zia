#Requires -Version 5.1
<#
.SYNOPSIS
  Test helper: captures the main window of a process (PrintWindow API) to a PNG.
  Used only with test profiles that contain fictitious or public data.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][int]$ProcessId, [Parameter(Mandatory)][string]$OutFile)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
if (-not ('ZiaWin' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class ZiaWin {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
'@
}
$p = Get-Process -Id $ProcessId
$h = $p.MainWindowHandle
if ($h -eq [IntPtr]::Zero) { throw "Process $ProcessId has no main window." }
$r = New-Object ZiaWin+RECT
[void][ZiaWin]::GetWindowRect($h, [ref]$r)
$w = $r.Right - $r.Left; $ht = $r.Bottom - $r.Top
$bmp = New-Object Drawing.Bitmap $w, $ht
$g = [Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
[void][ZiaWin]::PrintWindow($h, $hdc, 2)   # PW_RENDERFULLCONTENT
$g.ReleaseHdc($hdc); $g.Dispose()
$bmp.Save($OutFile, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
Get-Item $OutFile
