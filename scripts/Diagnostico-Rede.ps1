<#
.SYNOPSIS
    Diagnostica a conexão de rede em etapas e aponta onde está o problema.

.DESCRIPTION
    Segue o mesmo roteiro que um técnico de suporte usa ao atender um chamado
    de "estou sem internet":
      1. Existe um adaptador de rede conectado?
      2. O computador recebeu um endereço IP válido (DHCP)?
      3. O roteador (gateway) responde?
      4. Existe acesso à internet por IP?
      5. O DNS está resolvendo nomes?
      6. Um site abre de verdade (HTTPS)?
    No final, mostra um diagnóstico em linguagem simples e a próxima ação sugerida.

.PARAMETER Site
    Site usado nos testes de DNS e HTTPS. Padrão: www.google.com

.PARAMETER IpExterno
    IP público usado no teste de acesso à internet. Padrão: 8.8.8.8

.PARAMETER Exportar
    Salva o resultado em um arquivo de texto na pasta de relatórios.

.PARAMETER Pasta
    Pasta onde o arquivo é salvo quando -Exportar é usado.

.EXAMPLE
    .\Diagnostico-Rede.ps1

.EXAMPLE
    .\Diagnostico-Rede.ps1 -Site www.microsoft.com -Exportar
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Site = 'www.google.com',
    [string]$IpExterno = '8.8.8.8',
    [switch]$Exportar,
    [string]$Pasta
)

$ErrorActionPreference = 'Stop'
$raizScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $Pasta) { $Pasta = Join-Path $raizScript '..\relatorios' }
$testes = New-Object System.Collections.Generic.List[object]

function Add-Resultado([string]$Etapa, [bool]$Ok, [string]$Detalhe) {
    $testes.Add([pscustomobject]@{ Etapa = $Etapa; Ok = $Ok; Detalhe = $Detalhe })
    if ($Ok) { Write-Host ('  [OK]    {0,-22} {1}' -f $Etapa, $Detalhe) -ForegroundColor Green }
    else     { Write-Host ('  [FALHA] {0,-22} {1}' -f $Etapa, $Detalhe) -ForegroundColor Red }
}

function Test-Ping([string]$Destino) {
    try { [bool](Test-Connection -ComputerName $Destino -Count 2 -Quiet -ErrorAction Stop) }
    catch { $false }
}

Write-Host ''
Write-Host '=== Diagnóstico de rede ===' -ForegroundColor Cyan
Write-Host ''

# 1. Adaptador conectado (prefere o que tem gateway, ou seja, o que dá saída para a rede)
$conectados = @(Get-NetIPConfiguration -ErrorAction SilentlyContinue |
    Where-Object { $_.NetAdapter.Status -eq 'Up' })
$config = $conectados | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1
if (-not $config) { $config = $conectados | Select-Object -First 1 }

$adaptadorOk = [bool]$config
$detalhe = if ($adaptadorOk) { "$($config.InterfaceAlias) conectado" }
           else { 'Nenhum adaptador conectado (cabo desconectado ou Wi-Fi desligado)' }
Add-Resultado 'Adaptador de rede' $adaptadorOk $detalhe

# 2. Endereço IP
$ip = $null
if ($config) { $ip = ($config.IPv4Address | Select-Object -First 1).IPAddress }
$ipOk = [bool]$ip -and -not $ip.StartsWith('169.254.')
$detalhe = if ($ipOk) { "IP $ip" }
           elseif ($ip) { "IP automático ${ip}: o computador não recebeu IP do roteador (DHCP)" }
           else { 'Sem endereço IPv4' }
Add-Resultado 'Endereço IP' $ipOk $detalhe

# 3. Gateway (roteador)
$gateway = $null
if ($config -and $config.IPv4DefaultGateway) { $gateway = $config.IPv4DefaultGateway.NextHop }
$gatewayOk = [bool]$gateway -and (Test-Ping $gateway)
$detalhe = if (-not $gateway) { 'Nenhum gateway configurado' }
           elseif ($gatewayOk) { "Roteador $gateway respondendo" }
           else { "Roteador $gateway não respondeu ao ping" }
Add-Resultado 'Gateway (roteador)' $gatewayOk $detalhe

# 4. Internet por IP
$internetOk = Test-Ping $IpExterno
$detalhe = if ($internetOk) { "$IpExterno respondendo" } else { "$IpExterno não respondeu" }
Add-Resultado 'Internet (por IP)' $internetOk $detalhe

# 5. DNS
$servidoresDns = ''
if ($config) {
    $servidoresDns = (($config.DNSServer | Where-Object { $_.AddressFamily -eq 2 }).ServerAddresses) -join ', '
}
$dnsOk = $false
try {
    $resposta = Resolve-DnsName -Name $Site -Type A -DnsOnly -QuickTimeout -ErrorAction Stop |
        Where-Object { $_.IPAddress } | Select-Object -First 1
    $dnsOk = [bool]$resposta
    $detalhe = "$Site -> $($resposta.IPAddress) (servidores: $servidoresDns)"
} catch {
    $detalhe = "Não foi possível resolver $Site (servidores: $servidoresDns)"
}
Add-Resultado 'DNS' $dnsOk $detalhe

# 6. Acesso a um site (HTTPS)
$httpOk = $false
try {
    $inicio = Get-Date
    $resp = Invoke-WebRequest -Uri "https://$Site" -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop
    $ms = [math]::Round(((Get-Date) - $inicio).TotalMilliseconds)
    $httpOk = $resp.StatusCode -lt 400
    $detalhe = "https://$Site respondeu (HTTP $($resp.StatusCode)) em $ms ms"
} catch {
    $detalhe = "https://$Site não abriu: $($_.Exception.Message)"
}
Add-Resultado 'Acesso ao site' $httpOk $detalhe

# ---------------------------------------------------------------- diagnóstico final
if (-not $adaptadorOk) {
    $diagnostico = 'Sem conexão de rede.'
    $sugestao    = 'Verifique se o cabo de rede está conectado ou se o Wi-Fi está ligado e conectado à rede certa.'
} elseif (-not $ipOk) {
    $diagnostico = 'O computador não recebeu um endereço IP do roteador.'
    $sugestao    = 'Rode "ipconfig /release" e "ipconfig /renew". Se continuar, reinicie o roteador ou verifique o servidor DHCP.'
} elseif (-not $internetOk -and -not $gatewayOk) {
    $diagnostico = 'Não há comunicação com o roteador.'
    $sugestao    = 'Verifique o cabo ou o sinal do Wi-Fi e se o roteador está ligado.'
} elseif (-not $internetOk) {
    $diagnostico = 'A rede local funciona, mas não há acesso à internet.'
    $sugestao    = 'Verifique o modem ou o roteador. Se outros computadores também estiverem sem internet, acione o provedor.'
} elseif (-not $dnsOk) {
    $diagnostico = 'A internet funciona, mas o DNS não está resolvendo nomes de sites.'
    $sugestao    = 'Rode "ipconfig /flushdns" ou configure um DNS alternativo (ex.: 8.8.8.8 ou 1.1.1.1).'
} elseif (-not $httpOk) {
    $diagnostico = 'Os nomes são resolvidos, mas o site não abriu.'
    $sugestao    = 'Pode ser bloqueio de firewall ou proxy, ou instabilidade no próprio site. Teste outro site.'
} else {
    $diagnostico = 'Conexão funcionando normalmente.'
    $sugestao    = 'Se o usuário ainda tiver problemas, eles provavelmente estão no sistema ou no site específico, e não na rede.'
}

$observacao = $null
if ($internetOk -and -not $gatewayOk -and $gateway) {
    $observacao = 'O roteador não respondeu ao ping, mas a internet funciona. Alguns roteadores bloqueiam ping, então isso pode ser normal.'
}

Write-Host ''
Write-Host "Diagnóstico: $diagnostico" -ForegroundColor Cyan
Write-Host "Sugestão:    $sugestao"
if ($observacao) { Write-Host "Observação:  $observacao" -ForegroundColor Yellow }

if ($Exportar) {
    $linhas = @(
        "Diagnóstico de rede - $env:COMPUTERNAME - $(Get-Date -Format 'dd/MM/yyyy HH:mm')"
        ''
    )
    $linhas += $testes | ForEach-Object {
        '{0,-7} {1,-22} {2}' -f $(if ($_.Ok) { '[OK]' } else { '[FALHA]' }), $_.Etapa, $_.Detalhe
    }
    $linhas += ''
    $linhas += "Diagnóstico: $diagnostico"
    $linhas += "Sugestão:    $sugestao"
    if ($observacao) { $linhas += "Observação:  $observacao" }

    $null = New-Item -ItemType Directory -Path $Pasta -Force
    $arquivo = Join-Path (Resolve-Path $Pasta) ("rede_{0}_{1}.txt" -f $env:COMPUTERNAME, (Get-Date -Format 'yyyyMMdd_HHmm'))
    $linhas | Out-File -LiteralPath $arquivo -Encoding UTF8
    Write-Host ''
    Write-Host "Resultado salvo em: $arquivo" -ForegroundColor Cyan
}
