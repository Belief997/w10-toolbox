# Synthesize sentences.txt with an online neural voice (edge-tts).
# One mp3 per sentence plus one continuous mp3, so it can be used for read-along.
param(
  [string]$Voice = 'en-US-EmmaNeural',
  [string]$Rate = '-10%',
  [string]$OutDir = (Join-Path $PSScriptRoot 'tts-neural')
)

$sentences = Join-Path $PSScriptRoot 'sentences.txt'
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }

$lines = Get-Content -Path $sentences -Encoding UTF8 | Where-Object { $_.Trim().Length -gt 0 }
$index = 0
$rows = @()
foreach ($line in $lines) {
  $index++
  $text = $line.Trim()
  $name = 's{0:d2}.mp3' -f $index
  $path = Join-Path $OutDir $name
  # --rate=-10% keeps consonants clean while giving a bit more time to follow
  python -m edge_tts --voice $Voice --rate=$Rate --text $text --write-media $path 2>$null
  if (Test-Path $path) {
    $rows += [pscustomobject]@{ Index = $index; File = $name; Bytes = (Get-Item $path).Length; Text = $text }
    '{0:d2} {1,7} bytes  {2}' -f $index, (Get-Item $path).Length, $text
  } else {
    '{0:d2} FAILED  {1}' -f $index, $text
  }
}

$all = ($rows | ForEach-Object { $_.Text }) -join ' '
$full = Join-Path $OutDir 'full.mp3'
python -m edge_tts --voice $Voice --rate=$Rate --text $all --write-media $full 2>$null
if (Test-Path $full) { 'full {0,7} bytes  {1}' -f (Get-Item $full).Length, $full }

$rows | ForEach-Object { '{0:d2}  {1}  {2}' -f $_.Index, $_.File, $_.Text } |
  Set-Content -Path (Join-Path $OutDir 'index.txt') -Encoding UTF8
"voice=$Voice rate=$Rate sentences=$index"
