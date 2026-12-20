param(
  [Parameter(Mandatory = $true)][string]$Word,
  [string]$Device = '',
  [int]$Index = 0,
  [switch]$NoTap,
  [string]$ShotName = 'ocr_tap'
)
$ErrorActionPreference = 'Stop'
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$adbArgs = if ($Device) { @('-s', $Device) } else { @() }
$png = "$env:TEMP\opencode\$ShotName.png"
& $adb @adbArgs exec-out screencap -p > $png 2>$null
Start-Sleep -Milliseconds 500
if (-not (Test-Path $png)) { throw "screenshot failed" }
$png2 = "$env:TEMP\opencode\${ShotName}_ocr.png"
Copy-Item $png $png2 -Force
$words = & powershell -ExecutionPolicy Bypass -File "$env:TEMP\opencode\ocr_words.ps1" $png2
$matches = @()
foreach ($line in $words) {
  $parts = $line -split "`t"
  if ($parts.Count -lt 5) { continue }
  if ($parts[0] -like "*$Word*") {
    $x = [int]$parts[1]; $y = [int]$parts[2]; $w = [int]$parts[3]; $h = [int]$parts[4]
    $matches += [pscustomobject]@{ Text = $parts[0]; X = $x + [int]($w / 2); Y = $y + [int]($h / 2); Raw = $line }
  }
}
if ($matches.Count -eq 0) { "NOTFOUND $Word"; exit 2 }
$matches | ForEach-Object { "MATCH $($_.Text) $($_.X) $($_.Y)" }
$pick = $matches[[Math]::Min($Index, $matches.Count - 1)]
if (-not $NoTap) {
  & $adb @adbArgs shell input tap $pick.X $pick.Y
  "TAPPED $($pick.Text) $($pick.X) $($pick.Y)"
}
