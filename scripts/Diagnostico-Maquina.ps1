<#
.SYNOPSIS
    Gera um relatório de diagnóstico do computador em HTML.

.DESCRIPTION
    Coleta informações de sistema operacional, hardware, memória, discos,
    bateria e atualizações do Windows. Aponta alertas comuns no dia a dia do
    suporte (pouco espaço em disco, memória alta, muito tempo sem reiniciar,
    disco com falha, atualizações atrasadas) e salva tudo em um relatório HTML
    pronto para ser anexado a um chamado.

.PARAMETER Pasta
    Pasta onde o relatório será salvo. Padrão: pasta "relatorios" do projeto.

.PARAMETER Abrir
    Abre o relatório no navegador ao final.

.PARAMETER Anonimo
    Oculta o nome do computador, o usuário e o número de série (útil para prints).

.EXAMPLE
    .\Diagnostico-Maquina.ps1 -Abrir

.EXAMPLE
    .\Diagnostico-Maquina.ps1 -Anonimo -Pasta C:\Temp
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Pasta,
    [switch]$Abrir,
    [switch]$Anonimo
)

$ErrorActionPreference = 'Stop'
$raizScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $Pasta) { $Pasta = Join-Path $raizScript '..\relatorios' }

function ConvertTo-GB([double]$Bytes) { [math]::Round($Bytes / 1GB, 1) }
function ConvertTo-HtmlSeguro([object]$Texto) { [System.Net.WebUtility]::HtmlEncode([string]$Texto) }

Write-Host ''
Write-Host '=== Diagnóstico da máquina ===' -ForegroundColor Cyan
Write-Host 'Coletando informações...' -ForegroundColor Gray

# ---------------------------------------------------------------- coleta
$so      = Get-CimInstance Win32_OperatingSystem
$pc      = Get-CimInstance Win32_ComputerSystem
$cpu     = Get-CimInstance Win32_Processor | Select-Object -First 1
$bios    = Get-CimInstance Win32_BIOS
$gpus    = @(Get-CimInstance Win32_VideoController)
$discos  = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3')
$bateria = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1

$nomePc  = if ($Anonimo) { 'PC-EXEMPLO' } else { $env:COMPUTERNAME }
$usuario = if ($Anonimo) { 'usuario' }    else { $env:USERNAME }
$serie   = if ($Anonimo) { 'XXXXXXXX' }   else { $bios.SerialNumber }

$memTotal    = ConvertTo-GB $pc.TotalPhysicalMemory
$memLivre    = ConvertTo-GB ($so.FreePhysicalMemory * 1KB)
$memUsoPct   = [math]::Round((1 - ($memLivre / $memTotal)) * 100)
$tempoLigado = (Get-Date) - $so.LastBootUpTime

$alertas = New-Object System.Collections.Generic.List[string]

# ---------------------------------------------------------------- análises
$infoDiscos = foreach ($d in $discos) {
    $livrePct = if ($d.Size) { [math]::Round($d.FreeSpace / $d.Size * 100) } else { 0 }
    if ($livrePct -lt 15) {
        $alertas.Add("Disco $($d.DeviceID) com pouco espaço livre ($livrePct%). Sugestão: rodar a Limpeza-Rapida.ps1 e revisar arquivos grandes.")
    }
    [pscustomobject]@{
        Unidade  = $d.DeviceID
        TotalGB  = ConvertTo-GB $d.Size
        LivreGB  = ConvertTo-GB $d.FreeSpace
        LivrePct = $livrePct
    }
}

$discosFisicos = @()
try {
    $traducaoSaude = @{ 'Healthy' = 'Saudável'; 'Warning' = 'Atenção'; 'Unhealthy' = 'Com falha' }
    $discosFisicos = @(Get-PhysicalDisk | ForEach-Object {
        $saude = [string]$_.HealthStatus
        [pscustomobject]@{
            Nome      = $_.FriendlyName
            Tipo      = [string]$_.MediaType
            Saudavel  = ($saude -eq 'Healthy')
            Saude     = $(if ($traducaoSaude.ContainsKey($saude)) { $traducaoSaude[$saude] } else { $saude })
            TotalGB   = ConvertTo-GB $_.Size
        }
    })
    foreach ($f in $discosFisicos) {
        if (-not $f.Saudavel) {
            $alertas.Add("Disco físico '$($f.Nome)' com status '$($f.Saude)'. Sugestão: fazer backup e avaliar a troca do disco.")
        }
    }
} catch {
    Write-Verbose "Não foi possível ler a saúde dos discos físicos: $_"
}

if ($memUsoPct -ge 85) {
    $alertas.Add("Memória RAM com $memUsoPct% de uso. Sugestão: verificar no Gerenciador de Tarefas quais programas estão consumindo mais memória.")
}

if ($tempoLigado.TotalDays -ge 7) {
    $alertas.Add("Computador ligado há $($tempoLigado.Days) dias sem reiniciar. Sugestão: reiniciar para aplicar atualizações e liberar recursos.")
}

$atualizacoes = @()
try {
    $atualizacoes = @(Get-HotFix | Where-Object { $_.InstalledOn } |
        Sort-Object InstalledOn -Descending | Select-Object -First 5)
} catch {
    Write-Verbose "Não foi possível ler as atualizações instaladas: $_"
}
if ($atualizacoes.Count -gt 0) {
    $diasSemAtualizar = ((Get-Date) - $atualizacoes[0].InstalledOn).Days
    if ($diasSemAtualizar -gt 45) {
        $alertas.Add("Última atualização do Windows instalada há $diasSemAtualizar dias. Sugestão: rodar o Windows Update.")
    }
}

$textoBateria = 'Sem bateria (desktop)'
if ($bateria) {
    $textoBateria = "$($bateria.EstimatedChargeRemaining)% de carga"
}

# ---------------------------------------------------------------- resumo no console
$info = [ordered]@{
    'Computador'          = $nomePc
    'Usuário'             = $usuario
    'Fabricante / Modelo' = "$($pc.Manufacturer) $($pc.Model)"
    'Número de série'     = $serie
    'Sistema operacional' = "$($so.Caption) (build $($so.BuildNumber))"
    'Arquitetura'         = $so.OSArchitecture
    'Ligado há'           = '{0} dias e {1} h' -f $tempoLigado.Days, $tempoLigado.Hours
    'Processador'         = $cpu.Name.Trim()
    'Núcleos / Threads'   = "$($cpu.NumberOfCores) / $($cpu.NumberOfLogicalProcessors)"
    'Memória RAM'         = '{0} GB (em uso: {1}%)' -f $memTotal, $memUsoPct
    'Placa de vídeo'      = ($gpus.Name -join ', ')
    'Bateria'             = $textoBateria
}

Write-Host ''
foreach ($item in $info.GetEnumerator()) {
    Write-Host ('  {0,-20} {1}' -f ($item.Key + ':'), $item.Value)
}
Write-Host ''
foreach ($d in $infoDiscos) {
    Write-Host ('  Disco {0,-14} {1} GB livres de {2} GB ({3}%)' -f $d.Unidade, $d.LivreGB, $d.TotalGB, $d.LivrePct)
}
Write-Host ''
if ($alertas.Count -eq 0) {
    Write-Host '  Nenhum problema encontrado.' -ForegroundColor Green
} else {
    Write-Host "  $($alertas.Count) alerta(s):" -ForegroundColor Yellow
    foreach ($a in $alertas) { Write-Host "   - $a" -ForegroundColor Yellow }
}

# ---------------------------------------------------------------- relatório HTML
$linhasInfo = ($info.GetEnumerator() | ForEach-Object {
    "<tr><th>$(ConvertTo-HtmlSeguro $_.Key)</th><td>$(ConvertTo-HtmlSeguro $_.Value)</td></tr>"
}) -join "`n"

$linhasDiscos = ($infoDiscos | ForEach-Object {
    $cor = if ($_.LivrePct -lt 15) { '#d64545' } elseif ($_.LivrePct -lt 30) { '#e8a33d' } else { '#2f9e62' }
    $uso = 100 - $_.LivrePct
    "<tr><th>$(ConvertTo-HtmlSeguro $_.Unidade)</th><td>" + ('{0} GB livres de {1} GB ({2}%)' -f $_.LivreGB, $_.TotalGB, $_.LivrePct) +
    "<div class='barra'><div style='width:$uso%;background:$cor'></div></div></td></tr>"
}) -join "`n"

$linhasFisicos = ($discosFisicos | ForEach-Object {
    "<tr><th>$(ConvertTo-HtmlSeguro $_.Nome)</th><td>$(ConvertTo-HtmlSeguro $_.Tipo) · " + ('{0} GB' -f $_.TotalGB) + " · saúde: $(ConvertTo-HtmlSeguro $_.Saude)</td></tr>"
}) -join "`n"

$linhasAtualizacoes = ($atualizacoes | ForEach-Object {
    "<tr><th>$(ConvertTo-HtmlSeguro $_.HotFixID)</th><td>$($_.InstalledOn.ToString('dd/MM/yyyy')) · $(ConvertTo-HtmlSeguro $_.Description)</td></tr>"
}) -join "`n"

$blocoAlertas = if ($alertas.Count -eq 0) {
    "<div class='ok'>Nenhum problema encontrado.</div>"
} else {
    "<ul class='alertas'>" + (($alertas | ForEach-Object { "<li>$(ConvertTo-HtmlSeguro $_)</li>" }) -join '') + '</ul>'
}

$geradoEm = Get-Date -Format 'dd/MM/yyyy HH:mm'

$html = @"
<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<title>Diagnóstico - $(ConvertTo-HtmlSeguro $nomePc)</title>
<style>
  body { font-family: 'Segoe UI', Arial, sans-serif; background: #f3f6fa; color: #1f2933; margin: 0; padding: 32px; }
  .card { max-width: 860px; margin: 0 auto 18px auto; background: #fff; border-radius: 10px; padding: 22px 28px; box-shadow: 0 1px 4px rgba(0,0,0,.08); }
  h1 { margin: 0; color: #0c2a55; font-size: 24px; }
  .sub { color: #52606d; margin-top: 4px; }
  h2 { font-size: 16px; color: #0c2a55; margin: 0 0 12px 0; text-transform: uppercase; letter-spacing: .6px; }
  table { width: 100%; border-collapse: collapse; }
  th { text-align: left; width: 34%; color: #52606d; font-weight: 600; padding: 7px 0; vertical-align: top; }
  td { padding: 7px 0; }
  tr + tr th, tr + tr td { border-top: 1px solid #eef1f5; }
  .barra { background: #e6ebf1; border-radius: 6px; height: 8px; margin-top: 6px; overflow: hidden; }
  .barra div { height: 8px; }
  .ok { background: #e7f6ee; color: #1d6b43; padding: 12px 16px; border-radius: 8px; font-weight: 600; }
  ul.alertas { margin: 0; padding: 0; list-style: none; }
  ul.alertas li { background: #fff6e5; border-left: 4px solid #e8a33d; padding: 10px 14px; margin-bottom: 8px; border-radius: 4px; }
</style>
</head>
<body>
  <div class="card">
    <h1>Relatório de diagnóstico</h1>
    <div class="sub">$(ConvertTo-HtmlSeguro $nomePc) · gerado em $geradoEm</div>
  </div>
  <div class="card"><h2>Alertas</h2>$blocoAlertas</div>
  <div class="card"><h2>Sistema e hardware</h2><table>$linhasInfo</table></div>
  <div class="card"><h2>Armazenamento</h2><table>$linhasDiscos
$linhasFisicos</table></div>
  <div class="card"><h2>Últimas atualizações do Windows</h2><table>$linhasAtualizacoes</table></div>
</body>
</html>
"@

$null = New-Item -ItemType Directory -Path $Pasta -Force
$arquivo = Join-Path (Resolve-Path $Pasta) ("diagnostico_{0}_{1}.html" -f $nomePc, (Get-Date -Format 'yyyyMMdd_HHmm'))
$html | Out-File -LiteralPath $arquivo -Encoding UTF8

Write-Host ''
Write-Host "Relatório salvo em: $arquivo" -ForegroundColor Cyan

if ($Abrir) { Invoke-Item -LiteralPath $arquivo }
