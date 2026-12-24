# TRUE REALITY WIDE - applies the suite wallpaper.
# Hands the .jpg straight to Windows. Rainmeter's !SetWallpaper bang first
# converts it to a 24 MB bitmap in %APPDATA%\Rainmeter, which then shows up
# in Settings > Personalization > Background.
param([Parameter(Mandatory = $true)][string]$Path)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { exit 1 }

Add-Type -Namespace TrueReality -Name Desktop -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern bool SystemParametersInfo(uint action, uint param, string value, uint flags);
'@

# Fill
Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name WallpaperStyle -Value '10'
Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name TileWallpaper -Value '0'

# 20 = SPI_SETDESKWALLPAPER, 3 = save to the user profile and notify running apps
if (-not [TrueReality.Desktop]::SystemParametersInfo(20, 0, $Path, 3)) { exit 1 }
