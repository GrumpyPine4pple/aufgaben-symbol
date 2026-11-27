@echo off
rem Aufgaben-Zentrale als App mit Symbol E anlegen (Schreibtisch, Startmenue, Taskleiste). Doppelklick genuegt.
rem Erzeugt von bauen.js aus verknuepfung-windows.ps1 und aufgaben-zentrale.ico; nicht von Hand aendern.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText('%~f0');$a=$t.LastIndexOf(':'+':PS:'+':');$b=$t.LastIndexOf(':'+':ICO:'+':');$env:ICO64=$t.Substring($b+7).Trim();iex $t.Substring($a+6,$b-$a-6)"
echo.
pause
exit /b
::PS::
# Legt die Aufgaben-Zentrale am Windows-Rechner als eigenes Fenster ohne Browser-Leisten an (David, 26.11.2026:
# „und auch an meinem Windows PC?“): Verknüpfung auf dem Schreibtisch und im Startmenü, Edge im App-Modus, Symbol E.
# Edge nutzt sein normales Profil, die Anmeldung bei Claude bleibt also bestehen.
# Taskleiste (David, 27.11.2026: dort stand das Symbol von Claude oder Edge): Windows ordnet ein Fenster über seine
# Kennung (AppUserModelID) einer angehefteten Verknüpfung zu. Das Skript öffnet das Fenster, liest dessen Kennung aus
# und schreibt sie in die Verknüpfungen; angeheftet zeigt die Taskleiste dann Symbol E, auch wenn das Fenster offen ist.
# Aufruf: powershell -ExecutionPolicy Bypass -File werkzeuge\home-symbol\verknuepfung-windows.ps1
# Aus diesem Skript und aufgaben-zentrale.ico erzeugt bauen.js die Datei Aufgaben-Zentrale-einrichten.cmd (Symbol in ICO64).
$ErrorActionPreference = 'Stop'
$ziel = 'https://claude.ai/artifact/15iNZZM6a1f89rPp13J3uQ'
$ordner = Join-Path $env:LOCALAPPDATA 'Aufgaben-Zentrale'
New-Item -ItemType Directory -Force -Path $ordner | Out-Null
$symbol = Join-Path $ordner 'aufgaben-zentrale.ico'
if ($env:ICO64) { [IO.File]::WriteAllBytes($symbol, [Convert]::FromBase64String($env:ICO64)) }
else { Copy-Item (Join-Path $PSScriptRoot 'aufgaben-zentrale.ico') $symbol -Force }
$edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
if (-not (Test-Path $edge)) { $edge = "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe" }
if (-not (Test-Path $edge)) { Write-Host 'Microsoft Edge wurde nicht gefunden.'; exit 1 }

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

public static class AppKennung {
  [StructLayout(LayoutKind.Sequential)]
  public struct PROPERTYKEY { public Guid fmtid; public uint pid; }

  [StructLayout(LayoutKind.Sequential)]
  public struct PROPVARIANT { public ushort vt; public ushort r1; public ushort r2; public ushort r3; public IntPtr p; public IntPtr p2; }

  [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IPropertyStore {
    [PreserveSig] int GetCount(out uint c);
    [PreserveSig] int GetAt(uint i, out PROPERTYKEY k);
    [PreserveSig] int GetValue(ref PROPERTYKEY k, out PROPVARIANT v);
    [PreserveSig] int SetValue(ref PROPERTYKEY k, ref PROPVARIANT v);
    [PreserveSig] int Commit();
  }

  [ComImport, Guid("00021401-0000-0000-C000-000000000046")]
  class ShellLink { }

  [DllImport("shell32.dll")]
  static extern int SHGetPropertyStoreForWindow(IntPtr hwnd, ref Guid riid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore ps);
  [DllImport("ole32.dll")]
  static extern int PropVariantClear(ref PROPVARIANT v);
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")]
  static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll")]
  static extern bool IsWindowVisible(IntPtr h);

  static PROPERTYKEY Schluessel() {
    PROPERTYKEY k = new PROPERTYKEY(); k.fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"); k.pid = 5; return k;
  }

  static string Lesen(IntPtr h) {
    Guid g = typeof(IPropertyStore).GUID; IPropertyStore ps;
    if (SHGetPropertyStoreForWindow(h, ref g, out ps) != 0 || ps == null) return null;
    PROPERTYKEY k = Schluessel(); PROPVARIANT v;
    string s = null;
    if (ps.GetValue(ref k, out v) == 0) { if (v.vt == 31) s = Marshal.PtrToStringUni(v.p); PropVariantClear(ref v); }
    Marshal.ReleaseComObject(ps);
    return s;
  }

  // Kennung des Edge-Fensters, das die Aufgaben-Zentrale zeigt (Edge bildet sie aus der Adresse, etwa MSEdge.claude.ai_/artifact/…)
  public static string Suchen() {
    string gefunden = null;
    EnumWindows(delegate(IntPtr h, IntPtr l) {
      if (!IsWindowVisible(h)) return true;
      string s = Lesen(h);
      if (s != null && s.IndexOf("claude.ai", StringComparison.OrdinalIgnoreCase) >= 0) { gefunden = s; return false; }
      return true;
    }, IntPtr.Zero);
    return gefunden;
  }

  public static void Setzen(string datei, string kennung) {
    object link = new ShellLink();
    IPersistFile pf = (IPersistFile)link;
    pf.Load(datei, 2);
    IPropertyStore ps = (IPropertyStore)link;
    PROPERTYKEY k = Schluessel();
    PROPVARIANT v = new PROPVARIANT(); v.vt = 31; v.p = Marshal.StringToCoTaskMemUni(kennung);
    int hr = ps.SetValue(ref k, ref v);
    Marshal.FreeCoTaskMem(v.p);
    if (hr != 0) throw new Exception("SetValue " + hr);
    hr = ps.Commit();
    if (hr != 0) throw new Exception("Commit " + hr);
    pf.Save(datei, true);
    Marshal.ReleaseComObject(link);
  }
}
'@

$links = @()
$shell = New-Object -ComObject WScript.Shell
foreach ($o in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))) {
  $alt = Join-Path $o 'Aufgaben-Zentrale.url'
  if (Test-Path $alt) { Remove-Item $alt -Confirm:$false }
  $pfad = Join-Path $o 'Aufgaben-Zentrale.lnk'
  $v = $shell.CreateShortcut($pfad)
  $v.TargetPath = $edge
  $v.Arguments = "--app=$ziel"
  $v.IconLocation = "$symbol,0"
  $v.Description = 'Aufgaben-Zentrale'
  $v.Save()
  $links += $pfad
}

Write-Host 'Die Aufgaben-Zentrale oeffnet sich jetzt einmal, bitte kurz warten ...'
Start-Process $edge "--app=$ziel"
$kennung = $null
for ($i = 0; $i -lt 40 -and -not $kennung; $i++) { Start-Sleep -Milliseconds 500; $kennung = [AppKennung]::Suchen() }
# Notfalls die Kennung, die Edge nach den Regeln von Chromium vergibt (Profil Standard, auf 31 Zeichen gekuerzt)
if (-not $kennung) { $kennung = 'MSEdge.claude.ai_/artifact/15iNZZM6a1f'; $quelle = 'berechnet' } else { $quelle = 'ausgelesen' }
try { foreach ($l in $links) { [AppKennung]::Setzen($l, $kennung) } }
catch { Write-Host "Kennung fuer die Taskleiste konnte nicht gesetzt werden: $($_.Exception.Message)"; $quelle = 'nicht gesetzt' }
Write-Host ''
Write-Host 'Fertig: Aufgaben-Zentrale liegt auf dem Schreibtisch und im Startmenue.'
Write-Host "Kennung fuer die Taskleiste ($quelle): $kennung"
Write-Host 'Fuer die Taskleiste: altes Symbol dort loesen, dann Rechtsklick auf das neue Symbol auf dem Schreibtisch, An Taskleiste anheften.'
::ICO::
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
