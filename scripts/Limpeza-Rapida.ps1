<#
.SYNOPSIS
    Libera espaço em disco removendo arquivos temporários com segurança.

.DESCRIPTION
    Limpa a pasta de temporários do usuário e, quando executado como
    administrador, a pasta de temporários do Windows. Só remove arquivos mais
    antigos que o número de dias definido, ignora arquivos em uso e mostra
    quanto espaço foi liberado.

    Use -WhatIf para simular a limpeza sem apagar nada.

.PARAMETER DiasMinimos
    Só remove arquivos sem alteração há pelo menos esse número de dias. Padrão: 2.

.PARAMETER IncluirLixeira
    Também esvazia a Lixeira.

.EXAMPLE
    .\Limpeza-Rapida.ps1 -WhatIf
    Mostra o que seria removido, sem apagar nada.

.EXAMPLE
    .\Limpeza-Rapida.ps1 -IncluirLixeira
#>
#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [ValidateRange(0, 365)]
    [int]$DiasMinimos = 2,
    [switch]$IncluirLixeira
)

$ErrorActionPreference = 'Stop'

function Get-EspacoLivreGB {
    $disco = New-Object System.IO.DriveInfo $env:SystemDrive
    [math]::Round($disco.AvailableFreeSpace / 1GB, 2)
}

$identidade = [Security.Principal.WindowsIdentity]::GetCurrent()
$ehAdmin = ([Security.Principal.WindowsPrincipal]$identidade).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

$pastas = @(
    [pscustomobject]@{ Nome = 'Temporários do usuário'; Caminho = $env:TEMP;                              PrecisaAdmin = $false }
    [pscustomobject]@{ Nome = 'Temporários do Windows'; Caminho = (Join-Path $env:SystemRoot 'Temp');   PrecisaAdmin = $true }
)

Write-Host ''
Write-Host '=== Limpeza rápida ===' -ForegroundColor Cyan
if ($WhatIfPreference) { Write-Host 'Modo simulação: nenhum arquivo será removido.' -ForegroundColor Yellow }
Write-Host ''

$livreAntes = Get-EspacoLivreGB
$limite = (Get-Date).AddDays(-$DiasMinimos)
$totalMB = 0

foreach ($p in $pastas) {
    if ($p.PrecisaAdmin -and -not $ehAdmin) {
        Write-Host "  [PULADO] $($p.Nome): execute como administrador para limpar esta pasta." -ForegroundColor Yellow
        continue
    }
    if (-not (Test-Path -LiteralPath $p.Caminho)) { continue }

    $arquivos = @(Get-ChildItem -LiteralPath $p.Caminho -Recurse -File -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $limite })

    if ($arquivos.Count -eq 0) {
        Write-Host "  [OK]     $($p.Nome): nada para limpar." -ForegroundColor Green
        continue
    }

    $somaBytes = ($arquivos | Measure-Object -Property Length -Sum).Sum
    $tamanhoMB = [math]::Round($somaBytes / 1MB, 1)

    $descricao = 'Remover {0} arquivos ({1} MB)' -f $arquivos.Count, $tamanhoMB
    if ($PSCmdlet.ShouldProcess($p.Caminho, $descricao)) {
        $removidos = 0
        $emUso = 0
        foreach ($a in $arquivos) {
            try {
                Remove-Item -LiteralPath $a.FullName -Force -ErrorAction Stop
                $removidos++
                $totalMB += $a.Length / 1MB
            } catch {
                $emUso++
            }
        }
        Write-Host "  [LIMPO]  $($p.Nome): $removidos arquivos removidos, $emUso em uso (ignorados)." -ForegroundColor Green
    } else {
        Write-Host ('  [SIMUL.] {0}: {1} arquivos ({2} MB) seriam removidos.' -f $p.Nome, $arquivos.Count, $tamanhoMB)
    }
}

if ($IncluirLixeira) {
    if (Get-Command Clear-RecycleBin -ErrorAction SilentlyContinue) {
        if ($PSCmdlet.ShouldProcess('Lixeira', 'Esvaziar')) {
            Clear-RecycleBin -Force -ErrorAction SilentlyContinue
            Write-Host '  [LIMPO]  Lixeira esvaziada.' -ForegroundColor Green
        }
    } else {
        Write-Host '  [PULADO] Lixeira: comando Clear-RecycleBin indisponível nesta versão do PowerShell.' -ForegroundColor Yellow
    }
}

Write-Host ''
if ($WhatIfPreference) {
    Write-Host 'Simulação concluída. Rode sem -WhatIf para limpar de verdade.' -ForegroundColor Cyan
} else {
    $livreDepois = Get-EspacoLivreGB
    Write-Host ("Arquivos removidos: {0} MB" -f [math]::Round($totalMB, 1)) -ForegroundColor Cyan
    Write-Host ("Espaço livre em {0}: {1} GB antes, {2} GB depois" -f $env:SystemDrive, $livreAntes, $livreDepois) -ForegroundColor Cyan
}
