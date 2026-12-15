# Build "full track with a fixed pause after every sentence" from s01.mp3..sNN.mp3.
# Re-encodes so the mp3 timestamps stay monotonic (plain -c copy warns and can
# confuse some players).
param(
  [Parameter(Mandatory = $true)][string]$Dir,
  [double]$PauseSec = 0.8
)

$ffBin = 'D:\RemotePrj\w10-toolbox\12_h264_bw\mvtool\ff\bin'
$ffmpeg = Join-Path $ffBin 'ffmpeg.exe'
$ffprobe = Join-Path $ffBin 'ffprobe.exe'
if (-not (Test-Path $ffmpeg)) { throw "ffmpeg not found: $ffmpeg" }

$silence = Join-Path $Dir '_silence.mp3'
& $ffmpeg -y -v error -f lavfi -i 'anullsrc=r=24000:cl=mono' -t $PauseSec -q:a 9 $silence
if (-not (Test-Path $silence)) { throw 'failed to build the silence clip' }

$list = Join-Path $Dir '_concat.txt'
$lines = @()
Get-ChildItem $Dir -Filter '*.mp3' | Where-Object { $_.Name -match '^s\d+\.mp3$' } |
  Sort-Object Name | ForEach-Object {
  $lines += "file '$($_.FullName -replace '\\', '/')'"
  $lines += "file '$($silence -replace '\\', '/')'"
}
$lines | Set-Content -Path $list -Encoding ASCII

$out = Join-Path $Dir 'full-pauses.mp3'
& $ffmpeg -y -v error -f concat -safe 0 -i $list -c:a libmp3lame -b:a 64k $out

$sec = & $ffprobe -v error -show_entries format=duration -of csv=p=0 $out
'{0}  {1} s  {2} KB' -f (Split-Path $out -Leaf), [math]::Round([double]$sec, 2), [math]::Round((Get-Item $out).Length / 1KB)
Remove-Item $silence, $list -ErrorAction SilentlyContinue
