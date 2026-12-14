#Requires -Version 5.1
<#
.SYNOPSIS
  Pixel-compares two PNG screenshots (System.Drawing, no extra dependency).
  Prints differing-pixel counts and the bounding box of the differences, and
  optionally writes a diff image (differences in magenta over a dimmed copy).
.PARAMETER Tolerance
  Max per-channel difference still considered equal (default 0 = exact).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$A,
    [Parameter(Mandatory)][string]$B,
    [string]$DiffOut,
    [int]$Tolerance = 0
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
if (-not ('ZiaPixelDiff' -as [type])) {
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class ZiaPixelDiff {
  static int[] Read(Bitmap b) {
    var d = b.LockBits(new Rectangle(0,0,b.Width,b.Height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
    var px = new int[b.Width*b.Height]; Marshal.Copy(d.Scan0, px, 0, px.Length); b.UnlockBits(d); return px;
  }
  public static long[] Compare(string a, string b, string diffOut, int tol) {
    using (var x = new Bitmap(a)) using (var y = new Bitmap(b)) {
      if (x.Width != y.Width || x.Height != y.Height) return new long[] { -1, x.Width, x.Height, y.Width, y.Height, 0, 0, 0, 0 };
      int w = x.Width, h = x.Height; var p = Read(x); var q = Read(y);
      long diff = 0, maxd = 0; int minX = w, minY = h, maxX = -1, maxY = -1;
      var o = new int[p.Length];
      for (int i = 0; i < p.Length; i++) {
        int d = 0;
        for (int s = 0; s < 32; s += 8) { int c = Math.Abs(((p[i] >> s) & 255) - ((q[i] >> s) & 255)); if (c > d) d = c; }
        if (d > maxd) maxd = d;
        if (d > tol) { diff++; int X = i % w, Y = i / w; if (X < minX) minX = X; if (Y < minY) minY = Y; if (X > maxX) maxX = X; if (Y > maxY) maxY = Y; o[i] = unchecked((int)0xFFFF00FF); }
        else { int g = (((p[i] >> 16) & 255) + ((p[i] >> 8) & 255) + (p[i] & 255)) / 9; o[i] = unchecked((int)0xFF000000) | (g << 16) | (g << 8) | g; }
      }
      if (diffOut != null && diffOut.Length > 0) {
        using (var z = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
          var d = z.LockBits(new Rectangle(0,0,w,h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
          Marshal.Copy(o, 0, d.Scan0, o.Length); z.UnlockBits(d); z.Save(diffOut, ImageFormat.Png);
        }
      }
      return new long[] { diff, w, h, (long)w*h, maxd, minX, minY, maxX, maxY };
    }
  }
}
'@
}
$r = [ZiaPixelDiff]::Compare((Resolve-Path $A).Path, (Resolve-Path $B).Path, $DiffOut, $Tolerance)
if ($r[0] -lt 0) {
    [pscustomobject]@{ A = (Split-Path -Leaf $A); B = (Split-Path -Leaf $B); SizeMismatch = "$($r[1])x$($r[2]) vs $($r[3])x$($r[4])" }
    return
}
[pscustomobject]@{
    A = (Split-Path -Leaf $A); B = (Split-Path -Leaf $B); Size = "$($r[1])x$($r[2])"
    DiffPixels = $r[0]; DiffPercent = [math]::Round(100.0 * $r[0] / $r[3], 4); MaxChannelDelta = $r[4]
    DiffBox = $(if ($r[0]) { "x$($r[5])-$($r[7]) y$($r[6])-$($r[8])" } else { '' })
}
