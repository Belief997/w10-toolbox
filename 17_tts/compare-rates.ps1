# A/B: same sentence at different rates, plus a "normal rate + pauses" full text.
# Goal: find a setting that is slow enough to follow but keeps consonants crisp.
Add-Type -AssemblyName System.Speech
$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
$synth.SelectVoice('Microsoft Zira Desktop')

$dir = Join-Path $PSScriptRoot 'compare'
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }

$sentence = 'At night, we watch the bright moon in the sky.'

foreach ($rate in @(0, -1, -2, -3)) {
  $synth.Rate = $rate
  $path = Join-Path $dir ('rate{0}.wav' -f $rate)
  $synth.SetOutputToWaveFile($path)
  $synth.Speak($sentence)
  $synth.SetOutputToNull()
  $b = [System.IO.File]::ReadAllBytes($path)
  $sec = [math]::Round(($b.Length - 44) / 44100, 2)
  "rate {0,2}  {1,5} s  {2}" -f $rate, $sec, (Split-Path $path -Leaf)
}

# whole speech: rate 0 (crisp) + 700 ms break between sentences
$lines = Get-Content -Path (Join-Path $PSScriptRoot 'sentences.txt') -Encoding UTF8 |
  Where-Object { $_.Trim().Length -gt 0 }
$synth.Rate = 0
$full = Join-Path $dir 'full-r0-pauses.wav'
$synth.SetOutputToWaveFile($full)
foreach ($line in $lines) {
  $safe = [System.Security.SecurityElement]::Escape($line.Trim())
  $ssml = "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'>" +
          "<s>$safe</s><break time='700ms'/></speak>"
  $synth.SpeakSsml($ssml)
}
$synth.SetOutputToNull()
$b = [System.IO.File]::ReadAllBytes($full)
"full r0 + pauses  {0,5} s  full-r0-pauses.wav" -f [math]::Round(($b.Length - 44) / 44100, 2)
$synth.Dispose()
