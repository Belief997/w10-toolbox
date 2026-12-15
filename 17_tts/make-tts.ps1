# Read sentences.txt (one sentence per line) and synthesize each line to WAV
# with the US English SAPI voice, plus one continuous file.
# Keep this file ASCII-only: Windows PowerShell 5.1 parses non-ASCII .ps1
# without a BOM as GBK and fails on it.
param(
  [string]$Sentences = (Join-Path $PSScriptRoot 'sentences.txt'),
  [string]$OutDir    = (Join-Path $PSScriptRoot 'tts'),
  [string]$Voice     = 'Microsoft Zira Desktop',
  [int]$Rate         = -2          # -10..10, negative = slower
)

Add-Type -AssemblyName System.Speech
$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
$synth.SelectVoice($Voice)
$synth.Rate = $Rate

# 22.05 kHz 16-bit mono: small files, good enough for speech
$format = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo (
  22050,
  [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,
  [System.Speech.AudioFormat.AudioChannel]::Mono
)

if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }

$lines = Get-Content -Path $Sentences -Encoding UTF8 |
  Where-Object { $_.Trim().Length -gt 0 }

$index = 0
$rows = @()
foreach ($line in $lines) {
  $index++
  $text = $line.Trim()
  $name = 's{0:d2}.wav' -f $index
  $path = Join-Path $OutDir $name
  $synth.SetOutputToWaveFile($path, $format)
  $synth.Speak($text)
  $synth.SetOutputToNull()
  $size = (Get-Item $path).Length
  $rows += [pscustomobject]@{ Index = $index; File = $name; Bytes = $size; Text = $text }
  Write-Output ('{0:d2} {1,8} bytes  {2}' -f $index, $size, $text)
}

# whole speech, one sentence after another (for shadowing the full text)
$full = Join-Path $OutDir 'full.wav'
$synth.SetOutputToWaveFile($full, $format)
foreach ($row in $rows) { $synth.Speak($row.Text) }
$synth.SetOutputToNull()
Write-Output ('full {0,8} bytes  {1}' -f (Get-Item $full).Length, $full)
$synth.Dispose()

# index next to the audio
$rows | ForEach-Object { '{0:d2}  {1}  {2}' -f $_.Index, $_.File, $_.Text } |
  Set-Content -Path (Join-Path $OutDir 'index.txt') -Encoding UTF8
Write-Output ("voice={0} rate={1} sentences={2}" -f $Voice, $Rate, $index)
