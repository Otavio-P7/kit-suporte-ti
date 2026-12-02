<#
.SYNOPSIS
    Prepara um computador novo instalando a lista padrão de programas (onboarding).

.DESCRIPTION
    Lê a lista de programas do arquivo config\apps.json e instala com o
    winget os que ainda não estão no computador. Programas já instalados são
    pulados. Cada passo é registrado em um log na pasta de relatórios.

    Use -WhatIf para ver o que seria instalado sem instalar nada.

.PARAMETER Lista
    Arquivo JSON com a lista de programas ("nome" e "id" do winget).

.PARAMETER Pasta
    Pasta onde o log é salvo.

.EXAMPLE
    .\Preparar-Maquina.ps1 -WhatIf

.EXAMPLE
    .\Preparar-Maquina.ps1 -Lista ..\config\apps-financeiro.json
#>
#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Lista,
    [string]$Pasta
)

$ErrorActionPreference = 'Stop'
$raizScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $Pasta) { $Pasta = Join-Path $raizScript '..\relatorios' }
if (-not $Lista) { $Lista = Join-Path $raizScript '..\config\apps.json' }

Write-Host ''
Write-Host '=== Preparação de máquina ===' -ForegroundColor Cyan
if ($WhatIfPreference) { Write-Host 'Modo simulação: nenhum programa será instalado.' -ForegroundColor Yellow }
Write-Host ''

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Host 'O winget não foi encontrado. Instale o "Instalador de Aplicativo" pela Microsoft Store e tente de novo.' -ForegroundColor Red
    exit 1
}

if (-not (Test-Path -LiteralPath $Lista)) {
    Write-Host "Lista de programas não encontrada: $Lista" -ForegroundColor Red
    exit 1
}

# O ForEach-Object "desembrulha" o array: no PowerShell 5.1 o ConvertFrom-Json
# devolve a lista inteira como um único objeto.
$apps = @(Get-Content -LiteralPath $Lista -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })

$null = New-Item -ItemType Directory -Path $Pasta -Force -WhatIf:$false
$log = Join-Path (Resolve-Path $Pasta) ("preparacao_{0}_{1}.log" -f $env:COMPUTERNAME, (Get-Date -Format 'yyyyMMdd_HHmm'))

function Write-Log([string]$Mensagem, [string]$Cor = 'Gray') {
    $linha = '[{0:HH:mm:ss}] {1}' -f (Get-Date), $Mensagem
    Write-Host $linha -ForegroundColor $Cor
    Add-Content -LiteralPath $log -Value $linha -Encoding UTF8 -WhatIf:$false
}

Write-Log "Iniciando preparação de $env:COMPUTERNAME com $($apps.Count) programas da lista."

function Test-Instalado($App) {
    # Procura pelo ID do winget e, se não achar, pelo nome. Programas instalados
    # fora do winget (ex.: baixados do site) muitas vezes só aparecem pelo nome.
    $null = & winget list --id $App.id --exact --accept-source-agreements 2>$null
    if ($LASTEXITCODE -eq 0) { return $true }
    $null = & winget list --name $App.nome --accept-source-agreements 2>$null
    return ($LASTEXITCODE -eq 0)
}

$resumo = foreach ($app in $apps) {
    if (Test-Instalado $app) {
        Write-Log "$($app.nome): já instalado." 'DarkGray'
        [pscustomobject]@{ Programa = $app.nome; Resultado = 'Já instalado' }
        continue
    }

    if ($PSCmdlet.ShouldProcess($app.nome, 'Instalar via winget')) {
        Write-Log "Instalando $($app.nome)..." 'Cyan'
        $null = & winget install --id $app.id --exact --silent --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -eq 0) {
            Write-Log "$($app.nome): instalado com sucesso." 'Green'
            [pscustomobject]@{ Programa = $app.nome; Resultado = 'Instalado' }
        } else {
            Write-Log "$($app.nome): falha na instalação (código $LASTEXITCODE)." 'Red'
            [pscustomobject]@{ Programa = $app.nome; Resultado = "Falhou (código $LASTEXITCODE)" }
        }
    } else {
        [pscustomobject]@{ Programa = $app.nome; Resultado = 'Seria instalado' }
    }
}

Write-Host ''
$resumo | Format-Table -AutoSize | Out-String | Write-Host
Write-Log 'Preparação concluída.'
Write-Host "Log salvo em: $log" -ForegroundColor Cyan
