<#
.SYNOPSIS
    Menu para usar as ferramentas do Kit de Suporte de TI.

.EXAMPLE
    .\Menu-Suporte.ps1
#>
#Requires -Version 5.1

$pastaScripts = Join-Path $PSScriptRoot 'scripts'

function Confirm-Acao([string]$Pergunta) {
    $resposta = Read-Host "$Pergunta (S/N)"
    return $resposta -match '^(s|sim)$'
}

do {
    Write-Host ''
    Write-Host '==========================================' -ForegroundColor Cyan
    Write-Host '         KIT DE SUPORTE DE TI' -ForegroundColor Cyan
    Write-Host '==========================================' -ForegroundColor Cyan
    Write-Host '  1. Diagnóstico da máquina (relatório HTML)'
    Write-Host '  2. Diagnóstico de rede'
    Write-Host '  3. Limpeza rápida de arquivos temporários'
    Write-Host '  4. Preparar máquina nova (instalar programas)'
    Write-Host '  0. Sair'
    Write-Host ''
    $opcao = Read-Host 'Escolha uma opção'

    switch ($opcao) {
        '1' { & (Join-Path $pastaScripts 'Diagnostico-Maquina.ps1') -Abrir }
        '2' { & (Join-Path $pastaScripts 'Diagnostico-Rede.ps1') -Exportar }
        '3' {
            & (Join-Path $pastaScripts 'Limpeza-Rapida.ps1') -WhatIf
            if (Confirm-Acao 'Deseja realizar a limpeza agora?') {
                & (Join-Path $pastaScripts 'Limpeza-Rapida.ps1') -Confirm:$false
            }
        }
        '4' {
            & (Join-Path $pastaScripts 'Preparar-Maquina.ps1') -WhatIf
            if (Confirm-Acao 'Deseja instalar os programas agora?') {
                & (Join-Path $pastaScripts 'Preparar-Maquina.ps1') -Confirm:$false
            }
        }
        '0' { Write-Host 'Até mais!' -ForegroundColor Cyan }
        default { Write-Host 'Opção inválida.' -ForegroundColor Yellow }
    }

    if ($opcao -ne '0') { $null = Read-Host 'Pressione Enter para voltar ao menu' }
} while ($opcao -ne '0')
