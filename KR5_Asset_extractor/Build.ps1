param([switch]$Console)
$ErrorActionPreference = 'Stop'
$root = [IO.Directory]::GetParent($PSScriptRoot).FullName
$work = Join-Path $root '_work\extractor-build'
$temp = Join-Path $work 'tmp'
[IO.Directory]::CreateDirectory($temp) | Out-Null
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $compiler)) { throw '.NET Framework compiler not found.' }
$oldTemp = $env:TEMP
$oldTmp = $env:TMP
try {
    $env:TEMP = $temp
    $env:TMP = $temp
    $target = if ($Console) { 'exe' } else { 'winexe' }
    $out = if ($Console) { Join-Path $work 'KR5Extractor.Console.exe' } else { Join-Path $PSScriptRoot 'KR5Extractor.exe' }
    $refs = @('System.dll','System.Core.dll','System.Drawing.dll','System.Windows.Forms.dll','System.IO.Compression.dll')
    & $compiler /nologo /optimize+ /platform:x64 ("/target:" + $target) ("/out:" + $out) ($refs | ForEach-Object { '/reference:' + $_ }) (Join-Path $PSScriptRoot 'Extractor.cs') (Join-Path $PSScriptRoot 'LuaData.cs')
    if ($LASTEXITCODE -ne 0) { throw 'Extractor compilation failed.' }
    Write-Output $out
} finally {
    $env:TEMP = $oldTemp
    $env:TMP = $oldTmp
}
