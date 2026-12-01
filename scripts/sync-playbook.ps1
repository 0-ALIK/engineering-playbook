[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$Target,

  [Parameter(Mandatory = $true)]
  [ValidateSet('nestjs', 'go', 'angular', 'react', 'react-native')]
  [string]$Stack,

  [ValidateSet('es', 'en')]
  [string]$Lang = 'es',

  [string]$PlaybookRoot = '',

  [switch]$Init,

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
    Placeholders  = 'AGENTS.md tiene placeholders sin completar:'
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
    Placeholders  = 'AGENTS.md has unfilled placeholders:'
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

[System.IO.File]::WriteAllText((Join-Path $DocsRoot 'VERSION.md'), $Version, $Utf8NoBom)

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

if (Test-Path -LiteralPath $AgentsPath) {
  $pending = Select-String -Path $AgentsPath -Pattern '\{\{' -Encoding UTF8
  if ($pending) {
    Write-Warning $Text.Placeholders
    $pending | ForEach-Object { Write-Warning ("  line {0}: {1}" -f $_.LineNumber, $_.Line.Trim()) }
  }
}

Write-Host $Text.Synced -ForegroundColor Green
