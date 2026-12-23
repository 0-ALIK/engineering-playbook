[CmdletBinding(DefaultParameterSetName = 'Sync')]
param(
  [Parameter(Mandatory = $true)]
  [string]$Target,

  [Parameter(Mandatory = $true, ParameterSetName = 'Sync')]
  [ValidateSet('nestjs', 'go', 'angular', 'react', 'react-native')]
  [string]$Stack,

  [ValidateSet('es', 'en')]
  [string]$Lang = 'es',

  [string]$PlaybookRoot = '',

  [Parameter(ParameterSetName = 'Sync')]
  [switch]$Init,

  # Copia las plantillas MCP (solo nestjs). Por defecto no se copian.
  [Parameter(ParameterSetName = 'Sync')]
  [switch]$Mcp,

  # Crea solo el AGENTS.md raíz de un monorepo; cada parte se sincroniza aparte.
  [Parameter(Mandatory = $true, ParameterSetName = 'Monorepo')]
  [switch]$InitMonorepo,

  [switch]$Force
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

if ([string]::IsNullOrWhiteSpace($PlaybookRoot)) {
  $scriptDir = if ($PSScriptRoot) {
    $PSScriptRoot
  } else {
    Split-Path -Parent $MyInvocation.MyCommand.Path
  }
  $PlaybookRoot = Split-Path -Parent $scriptDir
}

if (-not (Test-Path -LiteralPath $PlaybookRoot)) {
  throw "No existe el playbook en $PlaybookRoot"
}
$PlaybookRoot = (Resolve-Path -LiteralPath $PlaybookRoot).Path

function Write-PlaceholderWarning {
  param([Parameter(Mandatory = $true)][string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) { return }
  $pending = Select-String -Path $Path -Pattern '\{\{' -Encoding UTF8
  if ($pending) {
    if ($Lang -eq 'es') { Write-Warning 'AGENTS.md tiene placeholders sin completar:' }
    else { Write-Warning 'AGENTS.md has unfilled placeholders:' }
    $LineLabel = if ($Lang -eq 'es') { 'línea' } else { 'line' }
    $pending | ForEach-Object { Write-Warning ("  {0} {1}: {2}" -f $LineLabel, $_.LineNumber, $_.Line.Trim()) }
  }
}

if ($InitMonorepo) {
  $MonorepoTemplate = Join-Path $PlaybookRoot "templates/AGENTS.monorepo.$Lang.md"
  if (-not (Test-Path -LiteralPath $MonorepoTemplate)) { throw "No existe $MonorepoTemplate" }
  if (-not (Test-Path -LiteralPath $Target)) {
    New-Item -ItemType Directory -Path $Target -Force | Out-Null
  }
  $RootAgents = Join-Path (Resolve-Path -LiteralPath $Target).Path 'AGENTS.md'
  if ((Test-Path -LiteralPath $RootAgents) -and -not $Force) {
    throw "AGENTS.md ya existe en $Target; usar -Force para reemplazarlo."
  }
  $content = [System.IO.File]::ReadAllText($MonorepoTemplate, [System.Text.Encoding]::UTF8)
  [System.IO.File]::WriteAllText($RootAgents, $content, $Utf8NoBom)
  if ($Lang -eq 'es') {
    Write-Host "AGENTS.md de monorepo creado en $Target. Sincronizar cada parte con -Target <parte> -Stack <stack> -Init." -ForegroundColor Yellow
  } else {
    Write-Host "Monorepo AGENTS.md created in $Target. Sync each part with -Target <part> -Stack <stack> -Init." -ForegroundColor Yellow
  }
  Write-PlaceholderWarning -Path $RootAgents
  return
}

$SideByStack = @{
  'nestjs'       = 'backend'
  'go'           = 'backend'
  'angular'      = 'frontend'
  'react'        = 'frontend'
  'react-native' = 'frontend'
}
$Side = $SideByStack[$Stack]
$Example = if ($Stack -eq 'go') {
  'module-posts-go'
} elseif ($Side -eq 'backend') {
  'module-posts'
} else {
  'module-projects'
}
$AgentTemplate = if ($Stack -eq 'go') { 'AGENTS.go' } else { 'AGENTS' }
$ModuleTemplate = if ($Stack -eq 'go') { 'module-AGENTS.go' } else { 'module-AGENTS' }

$BaseDir = Join-Path $PlaybookRoot 'base'
$SideDir = Join-Path $PlaybookRoot $Side
if (-not (Test-Path -LiteralPath $BaseDir) -or -not (Test-Path -LiteralPath $SideDir)) {
  throw "El playbook no tiene la estructura esperada (base/ y $Side/)"
}

function Assert-Bilingual {
  param([Parameter(Mandatory = $true)][string]$Directory)
  Get-ChildItem -LiteralPath $Directory -File -Filter '*.es.md' | ForEach-Object {
    $en = $_.FullName -replace '\.es\.md$', '.en.md'
    if (-not (Test-Path -LiteralPath $en)) { throw "Missing English translation: $($_.Name)" }
  }
  Get-ChildItem -LiteralPath $Directory -File -Filter '*.en.md' | ForEach-Object {
    $es = $_.FullName -replace '\.en\.md$', '.es.md'
    if (-not (Test-Path -LiteralPath $es)) { throw "Missing Spanish source: $($_.Name)" }
  }
}

Assert-Bilingual -Directory $BaseDir
foreach ($sub in @('conventions', 'templates', 'examples', 'ports')) {
  Assert-Bilingual -Directory (Join-Path $SideDir $sub)
}

if (-not (Test-Path -LiteralPath $Target)) {
  New-Item -ItemType Directory -Path $Target -Force | Out-Null
}
$Target = (Resolve-Path -LiteralPath $Target).Path

$DocsRoot = Join-Path $Target 'docs/playbook'
$ConventionsDest = Join-Path $DocsRoot 'conventions'
$PortsDest = Join-Path $DocsRoot 'ports'
$ExamplesDest = Join-Path $DocsRoot 'examples'
$TemplatesDest = Join-Path $DocsRoot 'templates'

$PrevCommit = ''
$VersionPath = Join-Path $DocsRoot 'VERSION.md'
if (Test-Path -LiteralPath $VersionPath) {
  $match = Select-String -Path $VersionPath -Pattern '^- Commit: (.+)$' -Encoding UTF8 | Select-Object -First 1
  if ($match) { $PrevCommit = $match.Matches[0].Groups[1].Value.Trim() }
}

foreach ($dir in @($ConventionsDest, $PortsDest, $ExamplesDest, $TemplatesDest)) {
  if (Test-Path -LiteralPath $dir) {
    Remove-Item -LiteralPath $dir -Recurse -Force
  }
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
}

function Copy-LangDocs {
  param(
    [Parameter(Mandatory = $true)][string]$SourceDir,
    [Parameter(Mandatory = $true)][string]$DestinationDir
  )
  Get-ChildItem -LiteralPath $SourceDir -File -Filter "*.$Lang.md" | ForEach-Object {
    $destName = $_.Name -replace "\.$Lang\.md$", '.md'
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $DestinationDir $destName) -Force
  }
}

Copy-LangDocs -SourceDir $BaseDir -DestinationDir $ConventionsDest
Copy-LangDocs -SourceDir (Join-Path $SideDir 'conventions') -DestinationDir $ConventionsDest
Copy-Item -LiteralPath (Join-Path $SideDir "ports/$Stack.$Lang.md") -Destination (Join-Path $PortsDest "$Stack.md") -Force
Copy-Item -LiteralPath (Join-Path $SideDir "examples/$Example.$Lang.md") -Destination (Join-Path $ExamplesDest "$Example.md") -Force
Copy-Item -LiteralPath (Join-Path $SideDir "templates/$ModuleTemplate.$Lang.md") -Destination (Join-Path $TemplatesDest 'module-AGENTS.md') -Force

if ($Mcp) {
  if ($Stack -eq 'nestjs') {
    Get-ChildItem -LiteralPath (Join-Path $SideDir 'templates') -File -Filter "mcp-*.$Lang.md" | ForEach-Object {
      $destName = $_.Name -replace "\.$Lang\.md$", '.md'
      Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $TemplatesDest $destName) -Force
    }
  } elseif ($Stack -eq 'go') {
    if ($Lang -eq 'es') { Write-Warning 'Las plantillas MCP son TypeScript; en Go seguir docs/playbook/ports/go.md §13.' }
    else { Write-Warning 'MCP templates are TypeScript; in Go follow docs/playbook/ports/go.md §13.' }
  } else {
    if ($Lang -eq 'es') { Write-Warning 'MCP solo aplica a backend; se ignora -Mcp.' }
    else { Write-Warning 'MCP only applies to backend; -Mcp is ignored.' }
  }
}

# Los documentos se copian sin el sufijo de idioma; los links internos también.
Get-ChildItem -LiteralPath $DocsRoot -Recurse -File -Filter '*.md' | ForEach-Object {
  $content = [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8)
  $content = $content -replace "\.$Lang\.md", '.md'
  [System.IO.File]::WriteAllText($_.FullName, $content, $Utf8NoBom)
}

$Commit = 'uncommitted'
$Origin = 'local'
if (Test-Path -LiteralPath (Join-Path $PlaybookRoot '.git')) {
  try {
    $Commit = (git -C $PlaybookRoot rev-parse --short HEAD 2>$null)
    $Remote = (git -C $PlaybookRoot remote get-url origin 2>$null)
    if ($Remote) { $Origin = $Remote }
  } catch {
    # Sin git o sin remoto: se mantienen los valores por defecto.
  }
}
if ([string]::IsNullOrWhiteSpace($Commit)) { $Commit = 'uncommitted' }

$Date = Get-Date -Format 'yyyy-MM-dd'

if ($Lang -eq 'es') {
  $Text = @{
    AgentsCreated = "AGENTS.md creado desde $Side/templates/$AgentTemplate.es.md. Completar los {{placeholders}}."
    NoAgents      = 'No existe AGENTS.md. Usar -Init para crearlo desde la plantilla.'
    Synced        = "Playbook $Side sincronizado en $DocsRoot (stack: $Stack, idioma: $Lang)."
  }
  $Version = @"
# Playbook

- Lado: $Side
- Stack: $Stack
- Idioma: $Lang
- Origen: $Origin
- Commit: $Commit
- Sincronizado: $Date
- Ejemplo: $Example.md

Copia gestionada. No editar a mano: se regenera con ``scripts/sync-playbook`` del repositorio del
playbook. Si hay cambios locales en estos archivos, se pierden en la próxima sincronización.
"@
} else {
  $Text = @{
    AgentsCreated = "AGENTS.md created from $Side/templates/$AgentTemplate.en.md. Fill in the {{placeholders}}."
    NoAgents      = 'AGENTS.md not found. Use -Init to create it from the template.'
    Synced        = "Playbook $Side synced to $DocsRoot (stack: $Stack, language: $Lang)."
  }
  $Version = @"
# Playbook

- Side: $Side
- Stack: $Stack
- Language: $Lang
- Source: $Origin
- Commit: $Commit
- Synced: $Date
- Example: $Example.md

Managed copy. Do not edit by hand: it is regenerated with ``scripts/sync-playbook`` from the
playbook repository. Local changes to these files are lost on the next sync.
"@
}

[System.IO.File]::WriteAllText((Join-Path $DocsRoot 'VERSION.md'), $Version + "`n", $Utf8NoBom)

$AgentsPath = Join-Path $Target 'AGENTS.md'
$agentsExists = Test-Path -LiteralPath $AgentsPath

if ($Init -and ((-not $agentsExists) -or $Force)) {
  $TemplatePath = Join-Path $SideDir "templates/$AgentTemplate.$Lang.md"
  Copy-Item -LiteralPath $TemplatePath -Destination $AgentsPath -Force
  $content = [System.IO.File]::ReadAllText($AgentsPath, [System.Text.Encoding]::UTF8)
  $content = $content -replace '\{\{port\}\}', $Stack
  [System.IO.File]::WriteAllText($AgentsPath, $content, $Utf8NoBom)
  Write-Host $Text.AgentsCreated -ForegroundColor Yellow
} elseif (-not $agentsExists) {
  Write-Warning $Text.NoAgents
}

Write-PlaceholderWarning -Path $AgentsPath

# Novedades del playbook desde la sincronización anterior: líneas agregadas a CHANGELOG.md.
if ($PrevCommit -and $PrevCommit -ne 'uncommitted' -and $PrevCommit -ne $Commit) {
  $changes = $null
  try { $changes = git -C $PlaybookRoot diff --unified=0 $PrevCommit HEAD -- CHANGELOG.md 2>$null } catch { $changes = $null }
  if ($LASTEXITCODE -ne 0 -or $null -eq $changes) {
    if ($LASTEXITCODE -ne 0) {
      if ($Lang -eq 'es') { Write-Warning "No se pudo comparar con $PrevCommit; revisar CHANGELOG.md a mano." }
      else { Write-Warning "Could not compare with $PrevCommit; review CHANGELOG.md by hand." }
    }
  } else {
    $added = @($changes | Where-Object { $_ -match '^\+' -and $_ -notmatch '^\+\+\+' } | ForEach-Object { $_.Substring(1) })
    if ($added.Count -gt 0) {
      if ($Lang -eq 'es') { Write-Host "Cambios del playbook desde $PrevCommit (CHANGELOG.md):" -ForegroundColor Cyan }
      else { Write-Host "Playbook changes since $PrevCommit (CHANGELOG.md):" -ForegroundColor Cyan }
      $added | ForEach-Object { Write-Host $_ }
      if ($added -match 'BREAKING') {
        if ($Lang -eq 'es') { Write-Warning 'Hay cambios BREAKING; revisar código y AGENTS.md del proyecto.' }
        else { Write-Warning "There are BREAKING changes; review the project's code and AGENTS.md." }
      }
    }
  }
}

Write-Host $Text.Synced -ForegroundColor Green
