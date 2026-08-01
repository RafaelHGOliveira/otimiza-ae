# Otimiza AE

Otimizador de sistema para **Windows 10 e 11**: limpeza de disco, ajustes de privacidade e desempenho, e remoção opcional de bloatware.

Inspirado no [WinUtil](https://github.com/christitustech/winutil) do Chris Titus, mas em um script único, em português e sem interface gráfica.

---

## Como usar

1. Baixe o repositório inteiro (**Code → Download ZIP**) e extraia.
2. Dê dois cliques em **`otimiza ae.bat`**.
3. Aceite o aviso do Windows (o script pede privilégios de administrador sozinho).
4. Escolha uma opção no menu.

> O `.bat` é só um lançador — ele existe para contornar a política de execução do PowerShell, que por padrão bloqueia arquivos `.ps1`. A lógica toda está em `Otimiza-AE.ps1`.
>
> **Baixe a pasta inteira.** Só o `.bat` não funciona.

### Menu

| Opção | O que faz |
|---|---|
| **1** | Somente limpeza — temporários e caches |
| **2** | Limpeza + otimizações — recomendado |
| **3** | Somente otimizações — telemetria, serviços, rede, debloat |
| **4** | Agendar limpeza automática |
| **5** | Sair |

Um **log detalhado por etapa** é salvo em `otimiza-log.txt` na sua Área de Trabalho, mostrando quanto cada passo liberou.

---

## O que ele faz

### Limpeza

Nenhum destes apaga dados seus — todos regeneram sozinhos ou são descartáveis.

- **Temporários** de todos os perfis de usuário e do sistema
- **Cache do Windows Update** e do **Delivery Optimization**
- **Miniaturas e ícones** (`thumbcache` / `iconcache`)
- **Navegadores**: Chrome, Edge, Firefox, Brave, Vivaldi, Opera — inclui `Cache`, `Code Cache`, `GPUCache` e `Service Worker`
- **Apps Electron**: Discord, Slack, Teams, Spotify
- **Dumps de crash**: WER, CrashDumps, Minidump e `MEMORY.DMP` — este último sozinho pode ter vários GB depois de uma tela azul
- **Logs do CBS**, que crescem sem limite
- **Caches de shader** DirectX e NVIDIA
- **Rede**: flush de DNS e limpeza do cache ARP
- **TRIM** em todos os SSDs

A **Lixeira** e o **Prefetch** são mantidos de propósito.

### Otimizações

Um **ponto de restauração** é criado antes de qualquer alteração.

| Ajuste | Efeito |
|---|---|
| Telemetria | Desativa DiagTrack, dmwappushservice, 12 tarefas agendadas de coleta e a política `AllowTelemetry` |
| ID de publicidade e sugestões | Remove anúncios personalizados e apps patrocinados que se instalam sozinhos |
| Histórico de Atividades | Para o envio da Timeline para a Microsoft |
| GameDVR | Desliga a gravação em segundo plano — ganho real de FPS |
| Bing e Cortana | Busca do Menu Iniciar fica local e mais rápida |
| Copilot e Recall | Desativados via política |
| Widgets, Notícias e Chat | Somem da barra de tarefas |
| Apps em segundo plano | Economiza RAM e CPU |
| Localização | Serviço desativado |
| Wi-Fi Sense e P2P | Para o upload de updates para outras máquinas |
| Hibernação | Libera o `hiberfil.sys` (~40% do tamanho da sua RAM) |
| Plano de energia | Ultimate Performance |
| ~27 serviços | Passam para **Manual** — nunca "Desativado", então o Windows liga sozinho se algo precisar |
| Interface | Extensões de arquivo visíveis, precisão do ponteiro desligada, boot com status detalhado, "Finalizar tarefa" no clique direito da barra |

### Rede

- **DNS rápido**: Cloudflare (`1.1.1.1`), Google (`8.8.8.8`), Quad9 (`9.9.9.9`), voltar para automático (DHCP) ou não mexer. Aplicado só em adaptadores físicos ativos — VPNs e adaptadores virtuais são ignorados.
- **Preferir IPv4 sobre IPv6 + desativar Teredo** (opcional). Ajuda em conexões com IPv6 mal configurado.

### Debloat

Cada item pergunta **separadamente** antes de remover, porque um ponto de restauração não desfaz remoção de aplicativo com segurança.

- **Apps da Microsoft**: Bing (Notícias/Tempo/Finanças), Xbox App, Skype, Solitaire, Mapas, Clipchamp, Teams, Your Phone, Groove, Filmes, Office Hub, 3D Viewer, Feedback Hub e afins.
  Ficam: Loja, Calculadora, Fotos, Paint, Notepad, Terminal, Ferramenta de Captura, **Xbox Identity Provider** e **Game Pass**.
- **OneDrive**
- **Microsoft Edge** — o WebView2 é mantido, vários programas dependem dele.

---

## Detecção de notebook

O script identifica se a máquina é notebook (pelo tipo de chassi e pela presença de bateria) e ajusta o comportamento:

| Situação | Plano de energia | Hibernação |
|---|---|---|
| Desktop | Ultimate Performance | Desligada |
| Notebook na tomada | Pergunta antes | Pergunta antes |
| Notebook na bateria | **Não altera** | Pergunta antes |

O plano de energia continua valendo depois que o cabo sai, então em notebook a escolha é sempre sua.

---

## Agendamento automático

A opção **[4]** cria uma tarefa no Agendador do Windows que roda **só a limpeza**, em silêncio, sem janelas nem perguntas.

Frequências: **diário**, **semanal**, **mensal** ou **sempre que ligar o PC**. Você escolhe o horário, o dia da semana ou o dia do mês.

A tarefa usa `LogonType S4U` — nenhuma senha é salva e ela roda mesmo sem você estar logado. Ela também **não inicia com o notebook na bateria**.

> A tarefa aponta para o caminho onde o script está hoje. Se você mover a pasta, recrie o agendamento.

Para remover: opção **[4] → [5]**, ou `.\Otimiza-AE.ps1 -Schedule Remove`.

---

## Uso pela linha de comando

Para automação, o script aceita parâmetros e roda sem nenhuma interação:

```powershell
# Só limpeza, sem perguntas
.\Otimiza-AE.ps1 -Mode Clean -NoPrompt

# Tudo, incluindo debloat de apps, com DNS da Cloudflare
.\Otimiza-AE.ps1 -Mode All -NoPrompt -RemoveApps -Dns Cloudflare

# Agendar limpeza semanal às 03:00
.\Otimiza-AE.ps1 -Schedule Weekly -ScheduleTime 03:00
```

| Parâmetro | Valores |
|---|---|
| `-Mode` | `Clean`, `Tweaks`, `All` |
| `-NoPrompt` | Roda sem perguntar nada |
| `-Dns` | `Cloudflare`, `Google`, `Quad9`, `Auto`, `Skip` |
| `-PreferIPv4` | Prefere IPv4 e desativa Teredo |
| `-RemoveApps` | Remove apps da Microsoft |
| `-RemoveOneDrive` | Desinstala o OneDrive |
| `-RemoveEdge` | Desinstala o Edge |
| `-Schedule` | `Daily`, `Weekly`, `Monthly`, `Startup`, `Remove` |
| `-ScheduleTime` | Horário no formato `HH:mm` |

Com `-NoPrompt`, **nada é removido** a menos que você passe os switches `-RemoveApps`, `-RemoveOneDrive` ou `-RemoveEdge` explicitamente.

---

## Avisos

- **Feche os navegadores** antes de rodar a limpeza. Arquivos em uso são pulados em silêncio, então o cache deles não seria limpo.
- **Algumas otimizações só valem 100% depois de reiniciar.**
- **Desligar a hibernação** também desliga a Inicialização Rápida — o boot pode ficar um pouco mais lento.
- **Desativar o Teredo** quebra o chat de party do Xbox.
- **Limpar os shaders** faz o primeiro carregamento de cada jogo demorar um pouco mais, uma vez.
- **Remover o Edge** só se desfaz reinstalando, e updates do Windows costumam trazê-lo de volta.
- Os ajustes de usuário (`HKCU`) valem para a conta que aceitou a elevação.

---

## Reverter

- **Ajustes do sistema**: use o ponto de restauração criado no início da execução (Painel de Controle → Recuperação → Abrir Restauração do Sistema).
- **Apps removidos**: reinstale pela Microsoft Store.
- **DNS**: rode de novo e escolha a opção `Automático (DHCP)`.
- **Agendamento**: opção `[4] → [5]`.

---

## Requisitos

- Windows 10 ou 11
- Privilégios de administrador (o script se eleva sozinho)
- PowerShell 5.1, que já vem no Windows

---

## Licença

Uso livre. Sem nenhuma garantia — leia o que o script faz antes de rodar.
