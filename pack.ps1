$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$dst=Join-Path $PSScriptRoot "Seongsan-Walk.exe"
Copy-Item base.exe $dst -Force
$stream=[IO.File]::OpenWrite($dst)
try {
 $start=[int]$stream.Length
 $stream.Position=$start
 $writer=[IO.BinaryWriter]::new($stream)
 $shader=[IO.File]::ReadAllBytes("$PSScriptRoot/drive.hlsl")
 $writer.Write([int]$shader.Length)
 $writer.Write($shader)
 foreach($asset in 'sky','verge','road','wall','pines','houses'){
  $raw="$PSScriptRoot/$asset.rgba"
  if(!(Test-Path $raw) -or (Get-Item $raw).LastWriteTime -lt (Get-Item "assets/$asset.png").LastWriteTime){
   ffmpeg -loglevel error -y -i "assets/$asset.png" -pix_fmt rgba -f rawvideo $raw
   if($LASTEXITCODE){throw "Texture conversion failed"}
  }
  $writer.Write([IO.File]::ReadAllBytes($raw))
 }
 $writer.Write($start)
}finally{$stream.Dispose()}

