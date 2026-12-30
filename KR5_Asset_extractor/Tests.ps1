param([string]$GameExe = 'E:\SteamLibrary\steamapps\common\Kingdom Rush Alliance\Kingdom Rush Alliance.exe')
$ErrorActionPreference = 'Stop'
$root = [IO.Directory]::GetParent($PSScriptRoot).FullName
$work = Join-Path $root ('_work\extractor-tests\' + [Guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($work) | Out-Null
$catalog = Join-Path $root 'documentation\assetList.md'
$console = & (Join-Path $PSScriptRoot 'Build.ps1') -Console
if ($LASTEXITCODE -ne 0) { throw 'Compilation failed.' }
function Invoke-ExtractorTest([string[]]$Arguments, [int]$Expected, [string]$Answer = '') {
    $output = $Answer | & $console @Arguments 2>&1
    $code = $LASTEXITCODE
    if ($code -ne $Expected) { throw ("Expected exit code " + $Expected + ", received " + $code + ". " + ($output -join ' ')) }
    return $output
}
$optionalCatalog = Join-Path $work 'optional.md'
$missingCatalog = Join-Path $work 'required.md'
$entry = '| copy | test | _assets/kr5-desktop/sounds/files/__missing_test_resource__.ogg | mods/KR5Towers/test.ogg | '
[IO.File]::WriteAllText($optionalCatalog, $entry + 'no | - |')
[IO.File]::WriteAllText($missingCatalog, $entry + 'yes | - |')
$optionalResult = @(Invoke-ExtractorTest @('--extract', $GameExe, '--root', $work, '--catalog', $optionalCatalog) 0)
if (-not ($optionalResult -match 'Optional resource skipped; extraction continues')) { throw 'Optional skip was not reported.' }
if (-not ($optionalResult -match 'Extraction complete')) { throw 'Optional resource prevented completion.' }
Invoke-ExtractorTest @('--check', $GameExe, '--root', $work, '--catalog', $missingCatalog) 1 | Out-Null
$common = @('--root', $work, '--catalog', $catalog)
Invoke-ExtractorTest (@('--check', $GameExe) + $common) 0 | Out-Null
Invoke-ExtractorTest (@('--extract', $GameExe) + $common) 0 | Out-Null
Invoke-ExtractorTest (@('--extract', $GameExe) + $common) 0 | Out-Null

$animation = [IO.File]::ReadAllText((Join-Path $work 'mods\KR5Towers\towers\sand\animations.lua'))
if ($animation -notmatch 'tower_sand_lvl4_skill_2_decal_out\s*=\s*\{[^}]*\bto\s*=\s*46\b') {
    throw 'The Sand animation adaptation was not preserved.'
}
$file = Join-Path $work 'mods\KR5Towers\towers\sand\sounds\kr_voice_dunesentinels_select_e.ogg'
[IO.File]::AppendAllText($file, 'test-conflict')
$before = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
Invoke-ExtractorTest (@('--extract', $GameExe) + $common) 2 'n' | Out-Null
if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $before) { throw 'Declining changed the file.' }
Invoke-ExtractorTest (@('--extract', $GameExe) + $common) 0 'y' | Out-Null
if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -eq $before) { throw 'The file was not replaced.' }
$backups = Get-ChildItem -LiteralPath (Join-Path $work 'mods\KR5Towers\.backup') -Recurse -File
if (-not ($backups | Where-Object { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash -eq $before })) {
    throw 'The original file backup was not found.'
}
Invoke-ExtractorTest @('--check', $catalog, '--root', $work, '--catalog', $catalog) 1 | Out-Null
$invalid = Join-Path $work 'invalid.md'
[IO.File]::WriteAllText($invalid, "| copy | test | ../outside | mods/KR5Towers/test.bin | yes | - |" + [Environment]::NewLine)
Invoke-ExtractorTest @('--check', $GameExe, '--root', $work, '--catalog', $invalid) 1 | Out-Null
Write-Output ('Extractor validated. Test files are in ' + $work)
