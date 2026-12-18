# Verifica las reglas mecánicas del playbook. Sale con código 1 si encuentra errores.
#
# 1. Cada .es.md tiene su .en.md y viceversa.
# 2. Ambas versiones tienen la misma composición: headings, filas de tabla y bloques de código.
# 3. Los links relativos apuntan a archivos que existen y al mismo idioma.
# 4. Cada referencia `archivo.md` §N (o §N del propio archivo) apunta a un heading que existe.
# 5. Plantillas AGENTS.md raíz ≤ 200 líneas; de módulo ≤ 150.
# 6. El español no usa voseo.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Root = Split-Path -Parent $scriptDir
$script:ErrorCount = 0

function Write-CheckError {
  param([Parameter(Mandatory = $true)][string]$Message)
  Write-Host "ERROR: $Message"
  $script:ErrorCount++
}

function Get-DocLines {
  param([Parameter(Mandatory = $true)][string]$Path)
  return [System.IO.File]::ReadAllLines((Join-Path $Root $Path), [System.Text.Encoding]::UTF8)
}

function Get-DocFiles {
  param([Parameter(Mandatory = $true)][string]$Suffix)
  $dirs = @('base', 'backend/conventions', 'backend/templates', 'backend/examples', 'backend/ports',
    'frontend/conventions', 'frontend/templates', 'frontend/examples', 'frontend/ports', 'templates')
  $files = foreach ($dir in $dirs) {
    $full = Join-Path $Root $dir
    if (Test-Path -LiteralPath $full) {
      Get-ChildItem -LiteralPath $full -File | Where-Object { $_.Name.EndsWith($Suffix) } |
        ForEach-Object { "$dir/$($_.Name)" }
    }
  }
  return @($files | Sort-Object)
}

function Get-Composition {
  param([Parameter(Mandatory = $true)][string]$Path)
  $inside = $false; $headings = 0; $tables = 0; $fences = 0
  foreach ($line in (Get-DocLines $Path)) {
    if ($line.StartsWith('```')) { $fences++; $inside = -not $inside; continue }
    if ($inside) { continue }
    if ($line.StartsWith('#')) { $headings++ }
    if ($line.StartsWith('|')) { $tables++ }
  }
  return @{ heading = $headings; table = $tables; fence = $fences }
}

$SectionCache = @{}
function Get-Sections {
  param([Parameter(Mandatory = $true)][string]$Path)
  if ($SectionCache.ContainsKey($Path)) { return $SectionCache[$Path] }
  $set = @{}; $inside = $false
  foreach ($line in (Get-DocLines $Path)) {
    if ($line.StartsWith('```')) { $inside = -not $inside; continue }
    if ($inside) { continue }
    if ($line -match '^#{2,4}\s+(\d+(?:\.\d+)?)[.\s]') { $set[$Matches[1]] = $true }
  }
  $SectionCache[$Path] = $set
  return $set
}

function Resolve-DocRef {
  param([string]$From, [string]$Name, [string]$Lang)
  $base = ($Name -split '/')[-1]
  if ($From -match '^(base|templates)/') {
    $dirs = @('base')
  } else {
    $side = ($From -split '/')[0]
    $dirs = @("$side/conventions", "$side/ports", "$side/examples", "$side/templates", 'base')
  }
  foreach ($dir in $dirs) {
    $candidate = "$dir/$base.$Lang.md"
    if (Test-Path -LiteralPath (Join-Path $Root $candidate)) { return $candidate }
  }
  return $null
}

$EsFiles = Get-DocFiles -Suffix '.es.md'
$EnFiles = Get-DocFiles -Suffix '.en.md'

# 1 y 2. Pares y composición.
foreach ($es in $EsFiles) {
  $en = $es -replace '\.es\.md$', '.en.md'
  if (-not (Test-Path -LiteralPath (Join-Path $Root $en))) { Write-CheckError "$es no tiene versión en inglés"; continue }
  $a = Get-Composition $es
  $b = Get-Composition $en
  foreach ($kind in @('heading', 'table', 'fence')) {
    if ($a[$kind] -ne $b[$kind]) { Write-CheckError "$es / ${en}: $kind $($a[$kind]) vs $($b[$kind])" }
  }
}
foreach ($en in $EnFiles) {
  $es = $en -replace '\.en\.md$', '.es.md'
  if (-not (Test-Path -LiteralPath (Join-Path $Root $es))) { Write-CheckError "$en no tiene fuente en español" }
}

# 3 y 4. Links y referencias §.
$LinkPattern = '\]\(([^)\s#]+)(#[^)]*)?\)'
$RefPattern = '(?:([\w./-]+?)\.md\S*\s+)?((?:§\d+(?:\.\d+)?(?:[–-]\d+)?(?:,\s*)?)+)'
$ChainPattern = '§(\d+(?:\.\d+)?)(?:[–-](\d+))?'
$MetaNames = @('README', 'AGENTS', 'CHANGELOG', 'VERSION')

foreach ($file in ($EsFiles + $EnFiles)) {
  $lang = if ($file.EndsWith('.es.md')) { 'es' } else { 'en' }
  $other = if ($lang -eq 'es') { 'en' } else { 'es' }
  $dir = $file.Substring(0, $file.LastIndexOf('/'))
  $inside = $false
  $number = 0
  foreach ($line in (Get-DocLines $file)) {
    $number++
    if ($line.StartsWith('```')) { $inside = -not $inside; continue }
    if ($inside) { continue }

    foreach ($m in [regex]::Matches($line, $LinkPattern)) {
      $target = $m.Groups[1].Value
      if ($target -match '^[a-z]+:') { continue }
      if (-not (Test-Path -LiteralPath (Join-Path (Join-Path $Root $dir) $target))) {
        Write-CheckError "${file}:$number link roto: $target"
      }
      if ($target.EndsWith(".$other.md")) { Write-CheckError "${file}:$number link a otro idioma: $target" }
    }

    foreach ($m in [regex]::Matches($line, $RefPattern)) {
      $name = $m.Groups[1].Value
      $targetFile = if ($m.Groups[1].Success) { Resolve-DocRef -From $file -Name $name -Lang $lang } else { $file }
      if (-not $targetFile) {
        if ($MetaNames -notcontains $name) { Write-CheckError "${file}:$number no se encuentra $name.md" }
        continue
      }
      $sections = Get-Sections $targetFile
      foreach ($c in [regex]::Matches($m.Groups[2].Value, $ChainPattern)) {
        foreach ($g in @($c.Groups[1], $c.Groups[2])) {
          if ($g.Success -and -not $sections.ContainsKey($g.Value)) {
            Write-CheckError "${file}:$number $targetFile no tiene la sección $($g.Value)"
          }
        }
      }
    }
  }
}

# 5. Límites de plantillas.
$Limits = @(
  @{ Dirs = @('backend/templates', 'frontend/templates', 'templates'); Prefix = 'AGENTS'; Max = 200 },
  @{ Dirs = @('backend/templates', 'frontend/templates'); Prefix = 'module-AGENTS'; Max = 150 }
)
foreach ($limit in $Limits) {
  foreach ($dir in $limit.Dirs) {
    Get-ChildItem -LiteralPath (Join-Path $Root $dir) -File |
      Where-Object { $_.Name.StartsWith($limit.Prefix) } |
      ForEach-Object {
        $count = [System.IO.File]::ReadAllLines($_.FullName).Count
        if ($count -gt $limit.Max) { Write-CheckError "$dir/$($_.Name) tiene $count líneas (máximo $($limit.Max))" }
      }
  }
}

# 6. Voseo en español.
$Voseo = '(?i)\b(vos|usá|hacé|poné|tenés|podés|querés|sabés|fijate|agregá|creá|corré|mirá|decí|abrí|configurá|ejecutá|revisá|copiá|completá|borrá|elegí|escribí|preguntá|evitá|probá|ubicá|leé|tené|andá|seguí|pensá|guardá|cambiá|movés|necesitás)\b'
foreach ($file in ($EsFiles + @('README.md', 'AGENTS.md', 'CHANGELOG.md'))) {
  if (-not (Test-Path -LiteralPath (Join-Path $Root $file))) { continue }
  $number = 0
  foreach ($line in (Get-DocLines $file)) {
    $number++
    if ($line -match $Voseo) { Write-CheckError "voseo: ${file}:${number}: $line" }
  }
}

if ($script:ErrorCount -gt 0) {
  Write-Host "check-playbook: $($script:ErrorCount) error(es)."
  exit 1
}
Write-Host "check-playbook: OK ($($EsFiles.Count) pares)."
