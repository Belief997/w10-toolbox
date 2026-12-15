# Compare output formats / rates for one sentence so we can pick the least "muffled" one.
Add-Type -AssemblyName System.Speech
$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
$synth.SelectVoice('Microsoft Zira Desktop')

"=== voice info ==="
$info = $synth.Voice.VoiceInfo
"Name: $($info.Name)  Culture: $($info.Culture)  Gender: $($info.Gender)"
"=== engine audio formats (native first) ==="
$synth.Voice.SupportedAudioFormats | ForEach-Object {
  "{0} Hz / {1} bit / {2} ch" -f $_.AverageBytesPerSecond * 8 / $_.BitsPerSample, $_.BitsPerSample, $_.ChannelCount
}

$text = 'At night, we watch the bright moon in the sky.'
$dir = Join-Path $PSScriptRoot 'compare'
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }

function New-Fmt([int]$rate) {
  New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo (
    $rate,
    [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,
    [System.Speech.AudioFormat.AudioChannel]::Mono
  )
}

$cases = @(
  @{ Name = 'a-default-r-2'; Format = $null;           Rate = -2 },
  @{ Name = 'b-22k-r-2';     Format = (New-Fmt 22050); Rate = -2 },
  @{ Name = 'c-16k-r-2';     Format = (New-Fmt 16000); Rate = -2 },
  @{ Name = 'd-default-r0';  Format = $null;           Rate = 0 },
  @{ Name = 'e-22k-r0';      Format = (New-Fmt 22050); Rate = 0 }
)

foreach ($case in $cases) {
  $synth.Rate = $case.Rate
  $path = Join-Path $dir ($case.Name + '.wav')
  if ($case.Format) { $synth.SetOutputToWaveFile($path, $case.Format) }
  else { $synth.SetOutputToWaveFile($path) }
  $synth.Speak($text)
  $synth.SetOutputToNull()

  $b = [System.IO.File]::ReadAllBytes($path)
  $hz = [System.BitConverter]::ToInt32($b, 24)
  $bits = [System.BitConverter]::ToInt16($b, 34)
  $ch = [System.BitConverter]::ToInt16($b, 22)
  $sec = [math]::Round(($b.Length - 44) / ($hz * $ch * $bits / 8), 2)
  "{0,-14} {1,6} Hz {2} bit {3} ch  {4,5} s  {5} bytes" -f $case.Name, $hz, $bits, $ch, $sec, $b.Length
}
$synth.Dispose()
