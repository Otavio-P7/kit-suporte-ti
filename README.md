# 🛠️ Kit de Suporte de TI

Scripts em **PowerShell** que automatizam tarefas comuns do dia a dia de **Help Desk / Service Desk**: diagnóstico de computadores, diagnóstico de rede, limpeza de arquivos temporários e preparação de máquinas para novos colaboradores (onboarding).

## 💡 Por que criei este projeto

Boa parte dos chamados de suporte começa com perguntas que se repetem: *"o computador está lento"*, *"estou sem internet"*, *"o disco está cheio"*, *"precisamos preparar a máquina do novo colaborador"*.

Em vez de fazer essas verificações manualmente a cada atendimento, este kit segue o mesmo roteiro de um técnico de suporte, de forma rápida e padronizada, e gera relatórios que podem ser anexados ao chamado. A ideia é a mesma que apliquei em experiências anteriores, quando criei formulários e guias padronizados para reduzir retrabalho: **padronizar o atendimento para resolver mais rápido e com menos erros**.

## 🧰 Ferramentas

| Script | O que faz |
|---|---|
| `scripts/Diagnostico-Maquina.ps1` | Coleta sistema operacional, modelo, número de série, processador, memória, discos, saúde dos discos físicos, bateria e últimas atualizações. Aponta alertas e gera um **relatório HTML**. |
| `scripts/Diagnostico-Rede.ps1` | Testa a conexão em 6 etapas (adaptador → IP/DHCP → gateway → internet → DNS → HTTPS) e informa **onde está o problema** e a **próxima ação sugerida**. |
| `scripts/Limpeza-Rapida.ps1` | Remove arquivos temporários antigos com segurança, ignora arquivos em uso e mostra o espaço liberado. Aceita `-WhatIf` para simular. |
| `scripts/Preparar-Maquina.ps1` | Instala com o **winget** a lista padrão de programas definida em `config/apps.json`, pula os que já estão instalados e registra tudo em log. Aceita `-WhatIf`. |
| `Menu-Suporte.ps1` | Menu interativo para usar todas as ferramentas. |

## 🔎 Alertas que o diagnóstico identifica

- Disco com menos de 15% de espaço livre
- Disco físico com status de saúde diferente de "Saudável"
- Memória RAM acima de 85% de uso
- Computador ligado há 7 dias ou mais sem reiniciar
- Última atualização do Windows instalada há mais de 45 dias

Cada alerta vem com uma **sugestão de ação**, como um técnico registraria no chamado.

## 🌐 Lógica do diagnóstico de rede

| Etapa que falhou | Diagnóstico | Sugestão |
|---|---|---|
| Adaptador | Sem conexão de rede | Verificar cabo ou Wi-Fi |
| Endereço IP (169.254.x.x) | Não recebeu IP do roteador | `ipconfig /release` e `/renew`, verificar DHCP |
| Gateway e internet | Sem comunicação com o roteador | Verificar cabo, Wi-Fi e roteador |
| Internet | Rede local ok, sem internet | Verificar modem ou acionar o provedor |
| DNS | Internet ok, nomes não resolvem | `ipconfig /flushdns` ou DNS alternativo |
| HTTPS | Site não abre | Verificar firewall, proxy ou o próprio site |

## ▶️ Como usar

**Requisitos:** Windows 10 ou 11 e PowerShell 5.1 ou superior (já vem com o Windows). O `Preparar-Maquina.ps1` precisa do **winget** (Instalador de Aplicativo da Microsoft Store).

1. Baixe ou clone o repositório:
   ```powershell
   git clone https://github.com/Otavio-P7/kit-suporte-ti.git
   cd kit-suporte-ti
   ```
2. Libere a execução de scripts **apenas nesta janela** do PowerShell:
   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
   ```
3. Abra o menu:
   ```powershell
   .\Menu-Suporte.ps1
   ```

Ou rode cada script diretamente:

```powershell
.\scripts\Diagnostico-Maquina.ps1 -Abrir          # gera e abre o relatório HTML
.\scripts\Diagnostico-Maquina.ps1 -Anonimo        # oculta nome do PC, usuário e nº de série
.\scripts\Diagnostico-Rede.ps1 -Exportar          # salva o resultado em .txt
.\scripts\Limpeza-Rapida.ps1 -WhatIf              # simula a limpeza
.\scripts\Limpeza-Rapida.ps1 -IncluirLixeira      # limpa e esvazia a Lixeira
.\scripts\Preparar-Maquina.ps1 -WhatIf            # mostra o que seria instalado
```

Todos os scripts têm ajuda integrada:

```powershell
Get-Help .\scripts\Diagnostico-Rede.ps1 -Detailed
```

> Para limpar também a pasta de temporários do Windows, abra o PowerShell **como administrador**.

## 📸 Exemplo de relatório

![Exemplo de relatório de diagnóstico](docs/exemplo-relatorio.png)

## 🗂️ Estrutura

```
kit-suporte-ti/
├── Menu-Suporte.ps1
├── scripts/
│   ├── Diagnostico-Maquina.ps1
│   ├── Diagnostico-Rede.ps1
│   ├── Limpeza-Rapida.ps1
│   └── Preparar-Maquina.ps1
├── config/
│   └── apps.json            # lista de programas do onboarding
├── docs/
│   └── exemplo-relatorio.png
└── relatorios/              # criada automaticamente (ignorada pelo Git)
```

## 🧠 Conceitos aplicados

PowerShell · consultas WMI/CIM (`Get-CimInstance`) · diagnóstico de rede (TCP/IP, DHCP, gateway, DNS, HTTP) · `ShouldProcess` e `-WhatIf` para execução segura · winget · geração de relatórios HTML · logs · ajuda integrada (comment-based help) · boas práticas de Service Desk (padronização, registro e evidências para chamados).

## 🚀 Próximas evoluções

- [ ] Exportar o diagnóstico da máquina também em CSV para controle de inventário
- [ ] Verificar status do antivírus e do firewall
- [ ] Listas de programas por setor (ex.: `apps-financeiro.json`)
- [ ] Coleta remota de diagnóstico em vários computadores da rede

## 👤 Autor

**Otavio Felipe Pizzetti**: estudante de Análise e Desenvolvimento de Sistemas, com foco em Suporte Técnico e Service Desk.
[LinkedIn](https://www.linkedin.com/in/otavio-felipe-pizzetti) · [GitHub](https://github.com/Otavio-P7)
