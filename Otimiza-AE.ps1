<#
    Otimiza AE - Otimizador de Sistema para Windows 10/11
    Versao 7 (PowerShell)

    Limpeza de disco + otimizacoes de sistema + debloat opcional.
    Inspirado no WinUtil (github.com/christitustech/winutil).

    Uso:
        .\Otimiza-AE.ps1                          menu interativo
        .\Otimiza-AE.ps1 -Mode Clean -NoPrompt    so limpeza, sem perguntas
        .\Otimiza-AE.ps1 -Mode All -RemoveApps    tudo + debloat de apps
        .\Otimiza-AE.ps1 -Schedule Weekly         agenda limpeza semanal
        .\Otimiza-AE.ps1 -Schedule Remove         remove o agendamento

    Observacao: o arquivo e ASCII puro de proposito. Sem BOM, o PowerShell
    5.1 le .ps1 como ANSI e acentos virariam lixo no console.
#>

[CmdletBinding()]
param(
    # Clean = so limpeza | Tweaks = so otimizacoes | All = os dois
    [ValidateSet('Clean', 'Tweaks', 'All')]
    [string]$Mode,

    # Roda sem nenhuma pergunta. Remocoes so acontecem com os switches abaixo.
    [switch]$NoPrompt,

    [switch]$RemoveApps,
    [switch]$RemoveOneDrive,
    [switch]$RemoveEdge,

    # DNS: Cloudflare | Google | Quad9 | Auto (DHCP) | Skip (nao mexe)
    [ValidateSet('Cloudflare', 'Google', 'Quad9', 'Auto', 'Skip')]
    [string]$Dns,

    # Prefere IPv4 sobre IPv6 e desativa Teredo
    [switch]$PreferIPv4,

    # Cria (ou remove) a tarefa de limpeza automatica e sai
    [ValidateSet('Daily', 'Weekly', 'Monthly', 'Startup', 'Remove')]
    [string]$Schedule,

    # Horario da tarefa agendada, formato HH:mm (ignorado em Startup)
    [string]$ScheduleTime = '12:00'
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference    = 'SilentlyContinue'

$script:LogPath   = Join-Path ([Environment]::GetFolderPath('Desktop')) 'otimiza-log.txt'
$script:StartFree = 0
$script:LastFree  = 0

# ===================================================================
# Infraestrutura
# ===================================================================

function Write-Log {
    param([string]$Message)
    Add-Content -Path $script:LogPath -Value $Message -Encoding UTF8
}

function Write-Step {
    param([string]$Message)
    Write-Host "  $Message" -ForegroundColor Cyan
}

function Write-Title {
    param([string]$Message)
    Write-Host ''
    Write-Host ('=' * 60) -ForegroundColor DarkYellow
    Write-Host "  $Message" -ForegroundColor Yellow
    Write-Host ('=' * 60) -ForegroundColor DarkYellow
}

function Confirm-Action {
    <# Pergunta S/N. Com -NoPrompt devolve o padrao sem perguntar nada. #>
    param(
        [string]$Question,
        [bool]$Default = $false
    )
    if ($NoPrompt) { return $Default }

    $hint = if ($Default) { '[S/n]' } else { '[s/N]' }
    while ($true) {
        $answer = (Read-Host "  $Question $hint").Trim().ToLower()
        if ($answer -eq '')                  { return $Default }
        if ($answer -in @('s', 'sim', 'y'))  { return $true }
        if ($answer -in @('n', 'nao', 'no')) { return $false }
        Write-Host '  Responda S ou N.' -ForegroundColor DarkGray
    }
}

function Get-FreeSpace {
    return (Get-PSDrive C -ErrorAction SilentlyContinue).Free
}

function Start-SpaceMeasure {
    $script:StartFree = Get-FreeSpace
    $script:LastFree  = $script:StartFree
}

function Complete-Step {
    <# Mede quanto foi liberado desde a etapa anterior. #>
    param([string]$Name)

    $now   = Get-FreeSpace
    $delta = [math]::Round(($now - $script:LastFree) / 1MB, 1)
    Write-Host ("        liberado nesta etapa: {0} MB" -f $delta) -ForegroundColor DarkGray
    Write-Log  ("[{0}] liberado: {1} MB" -f $Name, $delta)
    $script:LastFree = $now
}

function Clear-FolderContents {
    <# Apaga o conteudo da pasta mas mantem a pasta. Arquivos em uso sao pulados. #>
    param([string[]]$Path)

    foreach ($p in $Path) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Set-Reg {
    param(
        [string]$Path,
        [string]$Name,
        $Value,
        [ValidateSet('DWord', 'String', 'ExpandString', 'QWord', 'Binary')]
        [string]$Type = 'DWord'
    )
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force -ErrorAction SilentlyContinue | Out-Null
    }
    New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force -ErrorAction SilentlyContinue | Out-Null
}

function Get-UserProfilePath {
    <# Todos os perfis reais de C:\Users (ignora Public, Default etc). #>
    Get-ChildItem 'C:\Users' -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notin @('Public', 'Default', 'Default User', 'All Users') } |
        Select-Object -ExpandProperty FullName
}

# ===================================================================
# Deteccao de hardware
# ===================================================================

function Test-Laptop {
    $portableChassis = @(8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32)
    $chassis = (Get-CimInstance -ClassName Win32_SystemEnclosure -ErrorAction SilentlyContinue).ChassisTypes
    foreach ($c in $chassis) {
        if ($portableChassis -contains [int]$c) { return $true }
    }
    # Fallback: presenca de bateria
    return [bool](Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue)
}

function Test-OnBattery {
    $battery = Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $battery) { return $false }
    # BatteryStatus 1 = descarregando (na bateria); 2 = ligado na tomada
    return ($battery.BatteryStatus -eq 1)
}

# ===================================================================
# LIMPEZA
# ===================================================================

function Invoke-Cleanup {
    Write-Title 'LIMPEZA DE DISCO'
    Write-Log ''
    Write-Log '===== LIMPEZA ====='

    $profiles = @(Get-UserProfilePath)

    # --- 1. Temporarios: usuario atual, todos os perfis e sistema -----
    Write-Step '[1/9] Temporarios (todos os perfis + sistema)...'
    $tempPaths = @($env:TEMP, 'C:\Windows\Temp')
    $tempPaths += $profiles | ForEach-Object { Join-Path $_ 'AppData\Local\Temp' }
    Clear-FolderContents -Path $tempPaths
    Complete-Step '1 Temporarios'

    # --- 2. Cache do Windows Update -----------------------------------
    Write-Step '[2/9] Cache do Windows Update...'
    $wuServices = @('wuauserv', 'bits')
    foreach ($s in $wuServices) { Stop-Service -Name $s -Force -ErrorAction SilentlyContinue }
    Clear-FolderContents -Path 'C:\Windows\SoftwareDistribution\Download'
    foreach ($s in $wuServices) { Start-Service -Name $s -ErrorAction SilentlyContinue }
    Complete-Step '2 Windows Update'

    # --- 3. Delivery Optimization -------------------------------------
    Write-Step '[3/9] Cache do Delivery Optimization...'
    Clear-DeliveryOptimizationCache -Force -ErrorAction SilentlyContinue
    Complete-Step '3 Delivery Optimization'

    # --- 4. Miniaturas e icones (regeneram sozinhos) ------------------
    Write-Step '[4/9] Cache de miniaturas e icones...'
    foreach ($p in $profiles) {
        $explorer = Join-Path $p 'AppData\Local\Microsoft\Windows\Explorer'
        Get-ChildItem -LiteralPath $explorer -Filter '*cache_*.db' -Force -ErrorAction SilentlyContinue |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
    Complete-Step '4 Miniaturas'

    # --- 5. Navegadores (feche-os antes) ------------------------------
    Write-Step '[5/9] Cache de navegadores (feche-os antes)...'
    $browserRoots = @(
        'AppData\Local\Google\Chrome\User Data',
        'AppData\Local\Microsoft\Edge\User Data',
        'AppData\Local\BraveSoftware\Brave-Browser\User Data',
        'AppData\Local\Vivaldi\User Data',
        'AppData\Local\Opera Software\Opera Stable'
    )
    $chromiumCaches = @('Cache', 'Code Cache', 'GPUCache', 'Service Worker\CacheStorage')

    foreach ($p in $profiles) {
        foreach ($root in $browserRoots) {
            $full = Join-Path $p $root
            if (-not (Test-Path -LiteralPath $full)) { continue }
            # Cada subpasta e um perfil do navegador (Default, Profile 1...)
            Get-ChildItem -LiteralPath $full -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
                foreach ($c in $chromiumCaches) {
                    Clear-FolderContents -Path (Join-Path $_.FullName $c)
                }
            }
        }
        $firefox = Join-Path $p 'AppData\Local\Mozilla\Firefox\Profiles'
        Get-ChildItem -LiteralPath $firefox -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
            Clear-FolderContents -Path (Join-Path $_.FullName 'cache2')
        }
        Clear-FolderContents -Path (Join-Path $p 'AppData\Local\Microsoft\Windows\INetCache')
    }
    Complete-Step '5 Navegadores'

    # --- 6. Apps Electron (Discord, Teams, Slack, Spotify) ------------
    Write-Step '[6/9] Cache de Discord, Teams, Slack e Spotify...'
    $electronApps = @(
        'AppData\Roaming\discord',
        'AppData\Roaming\Slack',
        'AppData\Roaming\Microsoft\Teams',
        'AppData\Local\Spotify'
    )
    foreach ($p in $profiles) {
        foreach ($app in $electronApps) {
            $base = Join-Path $p $app
            if (-not (Test-Path -LiteralPath $base)) { continue }
            Clear-FolderContents -Path @(
                (Join-Path $base 'Cache'),
                (Join-Path $base 'Code Cache'),
                (Join-Path $base 'GPUCache'),
                (Join-Path $base 'Data')
            )
        }
    }
    Complete-Step '6 Apps Electron'

    # --- 7. Relatorios de erro e dumps de crash -----------------------
    # MEMORY.DMP sozinho pode ter varios GB apos uma tela azul.
    Write-Step '[7/9] Relatorios de erro e dumps de crash...'
    Clear-FolderContents -Path @(
        'C:\ProgramData\Microsoft\Windows\WER\ReportQueue',
        'C:\ProgramData\Microsoft\Windows\WER\ReportArchive',
        'C:\Windows\Minidump'
    )
    foreach ($p in $profiles) {
        Clear-FolderContents -Path (Join-Path $p 'AppData\Local\CrashDumps')
    }
    Remove-Item 'C:\Windows\MEMORY.DMP' -Force -ErrorAction SilentlyContinue
    Complete-Step '7 WER/Dumps'

    # --- 8. Logs antigos do Windows (CBS cresce para GB) --------------
    Write-Step '[8/9] Logs antigos do Windows (CBS)...'
    Get-ChildItem 'C:\Windows\Logs\CBS' -Include '*.log', '*.cab' -Recurse -Force -ErrorAction SilentlyContinue |
        Remove-Item -Force -ErrorAction SilentlyContinue
    Complete-Step '8 Logs CBS'

    # --- 9. Shaders DirectX/NVIDIA (regeneram sozinhos) ---------------
    # O primeiro carregamento de jogos fica um pouco mais lento.
    Write-Step '[9/9] Caches de shader DirectX/NVIDIA...'
    foreach ($p in $profiles) {
        Clear-FolderContents -Path @(
            (Join-Path $p 'AppData\Local\D3DSCache'),
            (Join-Path $p 'AppData\Local\NVIDIA\DXCache'),
            (Join-Path $p 'AppData\Local\NVIDIA\GLCache')
        )
    }
    Clear-FolderContents -Path 'C:\ProgramData\NVIDIA Corporation\NV_Cache'
    Complete-Step '9 Shaders'

    # --- Rede e SSD (nao liberam espaco, ficam fora da contagem) ------
    Write-Step 'Rede: flush DNS e limpeza do cache ARP...'
    ipconfig /flushdns | Out-Null
    netsh interface ip delete arpcache | Out-Null
    Write-Log '[Rede] DNS e ARP limpos'

    Write-Step 'Enviando TRIM aos SSDs (pode demorar)...'
    defrag /C /L | Out-Null
    Write-Log '[SSD] TRIM enviado'
}

# ===================================================================
# OTIMIZACOES
# ===================================================================

function New-SystemRestorePoint {
    Write-Step '[T1] Criando ponto de restauracao...'
    # Por padrao o Windows so cria 1 ponto a cada 24h; zerar libera este.
    Set-Reg -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' `
            -Name 'SystemRestorePointCreationFrequency' -Value 0
    Enable-ComputerRestore -Drive 'C:\' -ErrorAction SilentlyContinue
    Checkpoint-Computer -Description 'Otimiza AE v7' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction SilentlyContinue
    Write-Log '[T1] Ponto de restauracao solicitado'
}

function Disable-Telemetry {
    Write-Step '[T2] Telemetria: servicos, tarefas agendadas e politica...'

    foreach ($svc in @('DiagTrack', 'dmwappushservice')) {
        Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue
        Set-Service  -Name $svc -StartupType Disabled -ErrorAction SilentlyContinue
    }

    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' -Name 'AllowTelemetry' -Value 0
    Set-Reg -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection' -Name 'AllowTelemetry' -Value 0

    $tasks = @(
        '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
        '\Microsoft\Windows\Application Experience\ProgramDataUpdater',
        '\Microsoft\Windows\Application Experience\StartupAppTask',
        '\Microsoft\Windows\Autochk\Proxy',
        '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator',
        '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip',
        '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector',
        '\Microsoft\Windows\Feedback\Siuf\DmClient',
        '\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload',
        '\Microsoft\Windows\Windows Error Reporting\QueueReporting',
        '\Microsoft\Windows\Maps\MapsUpdateTask',
        '\Microsoft\Windows\Maps\MapsToastTask'
    )
    foreach ($t in $tasks) {
        $name = Split-Path $t -Leaf
        $path = Split-Path $t -Parent
        Disable-ScheduledTask -TaskName $name -TaskPath "$path\" -ErrorAction SilentlyContinue | Out-Null
    }
    Write-Log '[T2] Telemetria desativada'
}

function Disable-AdsAndSuggestions {
    Write-Step '[T3] ID de publicidade, sugestoes e apps patrocinados...'

    Set-Reg -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\AdvertisingInfo' -Name 'Enabled' -Value 0

    $cdm = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    $cdmValues = @(
        'ContentDeliveryAllowed', 'OemPreInstalledAppsEnabled', 'PreInstalledAppsEnabled',
        'SilentInstalledAppsEnabled', 'SystemPaneSuggestionsEnabled', 'SoftLandingEnabled',
        'RotatingLockScreenOverlayEnabled', 'SubscribedContent-310093Enabled',
        'SubscribedContent-338387Enabled', 'SubscribedContent-338388Enabled',
        'SubscribedContent-338389Enabled', 'SubscribedContent-338393Enabled',
        'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled',
        'SubscribedContent-353698Enabled'
    )
    foreach ($v in $cdmValues) { Set-Reg -Path $cdm -Name $v -Value 0 }

    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' -Name 'DisableWindowsConsumerFeatures' -Value 1
    Write-Log '[T3] Publicidade e sugestoes desativadas'
}

function Disable-ActivityHistory {
    Write-Step '[T4] Historico de Atividades (Timeline)...'
    $p = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
    Set-Reg -Path $p -Name 'PublishUserActivities' -Value 0
    Set-Reg -Path $p -Name 'UploadUserActivities'  -Value 0
    Write-Log '[T4] Historico de Atividades desativado'
}

function Disable-GameDVR {
    Write-Step '[T5] GameDVR / gravacao em segundo plano...'
    Set-Reg -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_Enabled' -Value 0
    Set-Reg -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_FSEBehaviorMode' -Value 2
    Set-Reg -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'AppCaptureEnabled' -Value 0
    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' -Name 'AllowGameDVR' -Value 0
    Write-Log '[T5] GameDVR desativado'
}

function Disable-SearchBloat {
    Write-Step '[T6] Bing, Cortana e sugestoes web na busca...'
    Set-Reg -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Search' -Name 'BingSearchEnabled' -Value 0
    Set-Reg -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Search' -Name 'CortanaConsent' -Value 0
    Set-Reg -Path 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\Explorer' -Name 'DisableSearchBoxSuggestions' -Value 1
    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' -Name 'AllowCortana' -Value 0
    Write-Log '[T6] Bing/Cortana desativados'
}

function Disable-CopilotAndRecall {
    Write-Step '[T7] Copilot e Recall...'
    Set-Reg -Path 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' -Name 'TurnOffWindowsCopilot' -Value 1
    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' -Name 'TurnOffWindowsCopilot' -Value 1
    Set-Reg -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'ShowCopilotButton' -Value 0
    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'DisableAIDataAnalysis' -Value 1
    Write-Log '[T7] Copilot/Recall desativados'
}

function Disable-WidgetsAndChat {
    Write-Step '[T8] Widgets, Noticias e Interesses e botao de Chat...'
    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' -Name 'AllowNewsAndInterests' -Value 0
    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds' -Name 'EnableFeeds' -Value 0
    $adv = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Set-Reg -Path $adv -Name 'TaskbarDa' -Value 0
    Set-Reg -Path $adv -Name 'TaskbarMn' -Value 0
    Write-Log '[T8] Widgets/Noticias/Chat desativados'
}

function Disable-BackgroundAppsAndLocation {
    Write-Step '[T9] Apps em segundo plano e servico de localizacao...'
    Set-Reg -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' -Name 'GlobalUserDisabled' -Value 1
    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' -Name 'LetAppsRunInBackground' -Value 2

    Set-Reg -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' `
            -Name 'Value' -Value 'Deny' -Type String
    Set-Reg -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\lfsvc\Service\Configuration' -Name 'Status' -Value 0
    Set-Service -Name 'lfsvc' -StartupType Manual -ErrorAction SilentlyContinue
    Write-Log '[T9] Apps em segundo plano e localizacao desativados'
}

function Disable-WifiSenseAndP2P {
    Write-Step '[T10] Wi-Fi Sense e upload P2P de updates...'
    Set-Reg -Path 'HKLM:\SOFTWARE\Microsoft\PolicyManager\default\WiFi\AllowWiFiHotSpotReporting' -Name 'value' -Value 0
    Set-Reg -Path 'HKLM:\SOFTWARE\Microsoft\PolicyManager\default\WiFi\AllowAutoConnectToWiFiSenseHotspots' -Name 'value' -Value 0
    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' -Name 'DODownloadMode' -Value 0
    Write-Log '[T10] Wi-Fi Sense e P2P desativados'
}

function Disable-Hibernation {
    Write-Step '[T11] Hibernacao (libera o hiberfil.sys)...'

    if (Test-Laptop) {
        # Em notebook a hibernacao e util: salva a sessao quando a bateria acaba.
        $answer = Confirm-Action -Question 'Notebook detectado. Desligar a hibernacao mesmo assim?' -Default $false
        if (-not $answer) {
            Write-Host '        pulado - hibernacao mantida (notebook)' -ForegroundColor DarkGray
            Write-Log '[T11] Hibernacao mantida (notebook)'
            return
        }
    }

    powercfg /hibernate off | Out-Null
    Write-Host '        hibernacao desligada - a Inicializacao Rapida tambem sai' -ForegroundColor DarkGray
    Write-Log '[T11] Hibernacao desligada'
}

function Set-PerformancePowerPlan {
    <#
        Desktop           -> Ultimate Performance
        Notebook na bateria -> nao mexe (autonomia importa mais)
        Notebook na tomada  -> pergunta, porque o plano continua valendo
                               depois que o cabo sai
    #>
    Write-Step '[T12] Plano de energia...'

    $isLaptop = Test-Laptop

    if ($isLaptop) {
        if (Test-OnBattery) {
            Write-Host '        notebook na bateria - plano de energia nao alterado' -ForegroundColor DarkGray
            Write-Log '[T12] Plano de energia: pulado (notebook na bateria)'
            return
        }

        Write-Host '        notebook na tomada. O plano continua ativo quando o cabo sair,' -ForegroundColor DarkGray
        Write-Host '        o que reduz bastante a autonomia da bateria.' -ForegroundColor DarkGray
        $answer = Confirm-Action -Question 'Aplicar plano de alto desempenho mesmo assim?' -Default $false
        if (-not $answer) {
            Write-Host '        pulado - plano atual mantido' -ForegroundColor DarkGray
            Write-Log '[T12] Plano de energia: pulado (escolha do usuario)'
            return
        }
    }

    # O GUID fica guardado para nao criar um plano duplicado a cada execucao.
    $markerPath = 'HKLM:\SOFTWARE\OtimizaAE'
    $guid = (Get-ItemProperty -LiteralPath $markerPath -Name 'UltimatePlan' -ErrorAction SilentlyContinue).UltimatePlan

    if (-not $guid) {
        $output = powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>$null
        $match  = [regex]::Match(($output -join ' '), '[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}')
        if ($match.Success) {
            $guid = $match.Value
            Set-Reg -Path $markerPath -Name 'UltimatePlan' -Value $guid -Type String
        }
    }

    if ($guid) {
        powercfg /setactive $guid | Out-Null
        Write-Host '        Ultimate Performance ativado' -ForegroundColor DarkGray
        Write-Log '[T12] Plano Ultimate Performance ativado'
    } else {
        # Home antigo nao tem Ultimate Performance; Alto Desempenho tem GUID fixo.
        powercfg /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c | Out-Null
        Write-Host '        Alto Desempenho ativado (Ultimate indisponivel)' -ForegroundColor DarkGray
        Write-Log '[T12] Plano Alto Desempenho ativado'
    }
}

function Set-ManualServices {
    <# Manual, nunca Disabled: se algo precisar, o Windows liga o servico sozinho. #>
    Write-Step '[T13] Servicos desnecessarios para Manual...'

    $services = @(
        'Fax', 'RemoteRegistry', 'RetailDemo', 'MapsBroker', 'PhoneSvc', 'WpcMonSvc',
        'WMPNetworkSvc', 'SharedAccess', 'RemoteAccess', 'WerSvc', 'PcaSvc',
        'XblAuthManager', 'XblGameSave', 'XboxGipSvc', 'XboxNetApiSvc',
        'WalletService', 'MessagingService', 'PrintNotify', 'SEMgrSvc',
        'ScDeviceEnum', 'SCardSvr', 'SCPolicySvc', 'TabletInputService',
        'icssvc', 'lltdsvc', 'CscService', 'diagsvc'
    )
    $count = 0
    foreach ($s in $services) {
        if (Get-Service -Name $s -ErrorAction SilentlyContinue) {
            Set-Service -Name $s -StartupType Manual -ErrorAction SilentlyContinue
            $count++
        }
    }
    Write-Host "        $count servicos ajustados" -ForegroundColor DarkGray
    Write-Log "[T13] $count servicos ajustados para Manual"
}

function Set-InterfaceTweaks {
    Write-Step '[T14] Interface: extensoes, ponteiro, boot detalhado...'
    Set-Reg -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings' -Name 'TaskbarEndTask' -Value 1
    Set-Reg -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'HideFileExt' -Value 0
    # Precisao do ponteiro off: movimento do mouse vira 1:1, melhor para mira.
    foreach ($v in @('MouseSpeed', 'MouseThreshold1', 'MouseThreshold2')) {
        Set-Reg -Path 'HKCU:\Control Panel\Mouse' -Name $v -Value '0' -Type String
    }
    Set-Reg -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name 'VerboseStatus' -Value 1
    Write-Log '[T14] Ajustes de interface aplicados'
}

# ===================================================================
# REDE
# ===================================================================

function Set-FastDns {
    Write-Step '[T15] Servidores DNS...'

    $servers = @{
        Cloudflare = @('1.1.1.1', '1.0.0.1', '2606:4700:4700::1111', '2606:4700:4700::1001')
        Google     = @('8.8.8.8', '8.8.4.4', '2001:4860:4860::8888', '2001:4860:4860::8844')
        Quad9      = @('9.9.9.9', '149.112.112.112', '2620:fe::fe', '2620:fe::9')
    }

    $choice = $Dns
    if (-not $choice) {
        if ($NoPrompt) { $choice = 'Skip' }
        else {
            Write-Host ''
            Write-Host '        1) Cloudflare  1.1.1.1     - normalmente o mais rapido' -ForegroundColor Gray
            Write-Host '        2) Google      8.8.8.8     - o mais estavel' -ForegroundColor Gray
            Write-Host '        3) Quad9       9.9.9.9     - bloqueia dominios maliciosos' -ForegroundColor Gray
            Write-Host '        4) Automatico  (DHCP)      - volta ao DNS da operadora' -ForegroundColor Gray
            Write-Host '        5) Nao mexer' -ForegroundColor Gray
            $map = @{ '1' = 'Cloudflare'; '2' = 'Google'; '3' = 'Quad9'; '4' = 'Auto'; '5' = 'Skip' }
            while (-not $choice) {
                $answer = (Read-Host '        Escolha [1-5]').Trim()
                $choice = $map[$answer]
                if (-not $choice) { Write-Host '        Opcao invalida.' -ForegroundColor DarkGray }
            }
        }
    }

    if ($choice -eq 'Skip') {
        Write-Host '        DNS nao alterado' -ForegroundColor DarkGray
        Write-Log '[T15] DNS: nao alterado'
        return
    }

    # Só adaptadores fisicos ativos: ignora VPN, Hyper-V, loopback etc.
    $adapters = Get-NetAdapter -Physical -ErrorAction SilentlyContinue |
        Where-Object { $_.Status -eq 'Up' }

    if (-not $adapters) {
        Write-Host '        nenhum adaptador de rede ativo encontrado' -ForegroundColor DarkGray
        Write-Log '[T15] DNS: nenhum adaptador ativo'
        return
    }

    foreach ($a in $adapters) {
        if ($choice -eq 'Auto') {
            Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ResetServerAddresses -ErrorAction SilentlyContinue
        } else {
            Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses $servers[$choice] -ErrorAction SilentlyContinue
        }
        Write-Host "        $($a.Name): $choice" -ForegroundColor DarkGray
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    Write-Log "[T15] DNS definido como $choice em $($adapters.Count) adaptador(es)"
}

function Set-IPv4Preference {
    <#
        DisabledComponents e um bitmask:
          0x08 = desativa Teredo
          0x20 = prefere IPv4 sobre IPv6
        O IPv6 continua funcionando - so deixa de ser a primeira escolha.
    #>
    Write-Step '[T16] Preferencia IPv4 e Teredo...'

    $apply = $PreferIPv4
    if (-not $apply -and -not $NoPrompt) {
        Write-Host '        Preferir IPv4 ajuda em conexoes com IPv6 mal configurado,' -ForegroundColor DarkGray
        Write-Host '        mas desativar o Teredo quebra o chat de party do Xbox.' -ForegroundColor DarkGray
        $apply = Confirm-Action -Question 'Preferir IPv4 e desativar o Teredo?' -Default $false
    }

    if (-not $apply) {
        Write-Host '        pulado - configuracao de IPv6 mantida' -ForegroundColor DarkGray
        Write-Log '[T16] IPv4/Teredo: nao alterado'
        return
    }

    Set-Reg -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters' -Name 'DisabledComponents' -Value 0x28
    netsh interface teredo set state disabled | Out-Null
    Write-Host '        aplicado - exige reiniciar' -ForegroundColor DarkGray
    Write-Log '[T16] IPv4 preferido e Teredo desativado'
}

# ===================================================================
# DEBLOAT
# ===================================================================

function Remove-BloatApps {
    $apps = @(
        'Microsoft.3DBuilder', 'Microsoft.549981C3F5F10', 'Microsoft.BingFinance',
        'Microsoft.BingNews', 'Microsoft.BingSports', 'Microsoft.BingWeather',
        'Microsoft.BingSearch', 'Microsoft.GetHelp', 'Microsoft.Getstarted',
        'Microsoft.Messaging', 'Microsoft.Microsoft3DViewer', 'Microsoft.MicrosoftOfficeHub',
        'Microsoft.MicrosoftSolitaireCollection', 'Microsoft.MixedReality.Portal',
        'Microsoft.NetworkSpeedTest', 'Microsoft.News', 'Microsoft.Office.Lens',
        'Microsoft.Office.Sway', 'Microsoft.OneConnect', 'Microsoft.People',
        'Microsoft.Print3D', 'Microsoft.SkypeApp', 'Microsoft.Todos',
        'Microsoft.WindowsAlarms', 'Microsoft.WindowsFeedbackHub', 'Microsoft.WindowsMaps',
        'Microsoft.WindowsSoundRecorder', 'Microsoft.XboxApp', 'Microsoft.XboxGameOverlay',
        'Microsoft.XboxSpeechToTextOverlay', 'Microsoft.YourPhone', 'Microsoft.ZuneMusic',
        'Microsoft.ZuneVideo', 'Microsoft.PowerAutomateDesktop', 'Microsoft.Windows.DevHome',
        'Microsoft.OutlookForWindows', 'Microsoft.Copilot', 'MicrosoftTeams', 'MSTeams',
        'Clipchamp.Clipchamp', 'MicrosoftCorporationII.QuickAssist'
    )

    Write-Host ''
    Write-Host '  Remove apps da Microsoft: Bing (Noticias/Tempo/Financas), Xbox App,' -ForegroundColor Gray
    Write-Host '  Skype, Solitaire, Mapas, Clipchamp, Teams, Your Phone, Groove,' -ForegroundColor Gray
    Write-Host '  Filmes, Office Hub, 3D Viewer, Feedback Hub e afins.' -ForegroundColor Gray
    Write-Host '  Ficam: Loja, Calculadora, Fotos, Paint, Notepad, Terminal, Captura,' -ForegroundColor Gray
    Write-Host '  Xbox Identity Provider e Game Pass.' -ForegroundColor Gray
    Write-Host '  Um ponto de restauracao NAO desfaz isso com seguranca.' -ForegroundColor DarkYellow

    $go = $RemoveApps
    if (-not $go) { $go = Confirm-Action -Question 'Remover esses apps?' -Default $false }
    if (-not $go) {
        Write-Host '        pulado' -ForegroundColor DarkGray
        Write-Log '[D1] Debloat de apps: pulado'
        return
    }

    Write-Host '        removendo, pode levar alguns minutos...' -ForegroundColor DarkGray
    $removed = 0
    $provisioned = Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue

    foreach ($app in $apps) {
        $pkg = Get-AppxPackage -Name $app -AllUsers -ErrorAction SilentlyContinue
        if ($pkg) {
            $pkg | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue
            $removed++
        }
        # Provisionado: impede a reinstalacao em novos perfis de usuario
        $provisioned | Where-Object { $_.DisplayName -eq $app } | ForEach-Object {
            Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction SilentlyContinue | Out-Null
        }
    }
    Write-Host "        $removed apps removidos" -ForegroundColor DarkGray
    Write-Log "[D1] $removed apps de bloatware removidos"
}

function Remove-OneDriveApp {
    Write-Host ''
    $go = $RemoveOneDrive
    if (-not $go) { $go = Confirm-Action -Question 'Desinstalar o OneDrive?' -Default $false }
    if (-not $go) {
        Write-Host '        OneDrive mantido' -ForegroundColor DarkGray
        Write-Log '[D2] OneDrive: mantido'
        return
    }

    Stop-Process -Name 'OneDrive' -Force -ErrorAction SilentlyContinue
    foreach ($setup in @("$env:SystemRoot\SysWOW64\OneDriveSetup.exe", "$env:SystemRoot\System32\OneDriveSetup.exe")) {
        if (Test-Path -LiteralPath $setup) {
            Start-Process -FilePath $setup -ArgumentList '/uninstall' -Wait -ErrorAction SilentlyContinue
        }
    }
    Set-Reg -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive' -Name 'DisableFileSyncNGSC' -Value 1
    Write-Host '        OneDrive desinstalado' -ForegroundColor DarkGray
    Write-Log '[D2] OneDrive desinstalado'
}

function Remove-EdgeBrowser {
    Write-Host ''
    Write-Host '  Remover o Edge so se desfaz reinstalando, e updates do Windows' -ForegroundColor DarkYellow
    Write-Host '  costumam trazer ele de volta. O WebView2 e mantido: varios' -ForegroundColor DarkYellow
    Write-Host '  programas dependem dele.' -ForegroundColor DarkYellow

    $go = $RemoveEdge
    if (-not $go) { $go = Confirm-Action -Question 'Desinstalar o Microsoft Edge?' -Default $false }
    if (-not $go) {
        Write-Host '        Edge mantido' -ForegroundColor DarkGray
        Write-Log '[D3] Edge: mantido'
        return
    }

    Stop-Process -Name 'msedge' -Force -ErrorAction SilentlyContinue
    $setups = Get-ChildItem 'C:\Program Files (x86)\Microsoft\Edge\Application' -Filter 'setup.exe' -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.DirectoryName -like '*\Installer' }

    if (-not $setups) {
        Write-Host '        instalador do Edge nao encontrado - nada a remover' -ForegroundColor DarkGray
        Write-Log '[D3] Edge: instalador nao encontrado'
        return
    }

    foreach ($s in $setups) {
        Start-Process -FilePath $s.FullName `
            -ArgumentList '--uninstall', '--system-level', '--verbose-logging', '--force-uninstall' `
            -Wait -ErrorAction SilentlyContinue
    }
    Write-Host '        Edge desinstalado' -ForegroundColor DarkGray
    Write-Log '[D3] Edge desinstalado'
}

# ===================================================================
# AGENDAMENTO
#
# Registrado via XML porque New-ScheduledTaskTrigger nao tem opcao
# mensal - o modulo ScheduledTasks so expoe diario, semanal, logon e
# boot. Com XML da para usar ScheduleByMonth de verdade e ainda
# controlar o principal (S4U: roda sem senha e sem exigir login).
# ===================================================================

$script:TaskName = 'Otimiza AE - Limpeza automatica'

function Get-TriggerXml {
    param(
        [string]$Frequency,
        [datetime]$Time,
        [string]$WeekDay  = 'Sunday',
        [int]$MonthDay    = 1
    )

    # Data de inicio: hoje no horario escolhido. O Agendador ajusta
    # sozinho para a proxima ocorrencia valida.
    $start = (Get-Date -Hour $Time.Hour -Minute $Time.Minute -Second 0).ToString('yyyy-MM-ddTHH:mm:ss')

    switch ($Frequency) {
        'Daily' {
            @"
    <CalendarTrigger>
      <StartBoundary>$start</StartBoundary>
      <Enabled>true</Enabled>
      <ScheduleByDay><DaysInterval>1</DaysInterval></ScheduleByDay>
    </CalendarTrigger>
"@
        }
        'Weekly' {
            @"
    <CalendarTrigger>
      <StartBoundary>$start</StartBoundary>
      <Enabled>true</Enabled>
      <ScheduleByWeek>
        <DaysOfWeek><$WeekDay /></DaysOfWeek>
        <WeeksInterval>1</WeeksInterval>
      </ScheduleByWeek>
    </CalendarTrigger>
"@
        }
        'Monthly' {
            $months = @(
                'January', 'February', 'March', 'April', 'May', 'June',
                'July', 'August', 'September', 'October', 'November', 'December'
            ) | ForEach-Object { "          <$_ />" }
            @"
    <CalendarTrigger>
      <StartBoundary>$start</StartBoundary>
      <Enabled>true</Enabled>
      <ScheduleByMonth>
        <DaysOfMonth><Day>$MonthDay</Day></DaysOfMonth>
        <Months>
$($months -join "`n")
        </Months>
      </ScheduleByMonth>
    </CalendarTrigger>
"@
        }
        'Startup' {
            # 3 minutos de atraso para nao competir com o resto do boot
            @"
    <BootTrigger>
      <Enabled>true</Enabled>
      <Delay>PT3M</Delay>
    </BootTrigger>
"@
        }
    }
}

function Register-CleanupSchedule {
    param(
        [string]$Frequency,
        [datetime]$Time,
        [string]$WeekDay = 'Sunday',
        [int]$MonthDay   = 1
    )

    $triggerXml = Get-TriggerXml -Frequency $Frequency -Time $Time -WeekDay $WeekDay -MonthDay $MonthDay
    $sid        = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value
    $scriptPath = [System.Security.SecurityElement]::Escape($PSCommandPath)
    # -WindowStyle Hidden e redundante com S4U (a tarefa roda fora da
    # sessao interativa), mas garante silencio se alguem trocar o
    # principal para Interactive depois.
    $arguments  = [System.Security.SecurityElement]::Escape(
        "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Mode Clean -NoPrompt"
    )

    # StopIfGoingOnBatteries fica false: a limpeza e curta e nao vale
    # abortar no meio, mas nao iniciamos na bateria de proposito.
    $xml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Description>Limpeza automatica de temporarios e caches (Otimiza AE)</Description>
    <URI>\$($script:TaskName)</URI>
  </RegistrationInfo>
  <Triggers>
$triggerXml
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>$sid</UserId>
      <LogonType>S4U</LogonType>
      <RunLevel>HighestAvailable</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>true</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <IdleSettings>
      <StopOnIdleEnd>false</StopOnIdleEnd>
      <RestartOnIdle>false</RestartOnIdle>
    </IdleSettings>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <RunOnlyIfIdle>false</RunOnlyIfIdle>
    <WakeToRun>false</WakeToRun>
    <ExecutionTimeLimit>PT2H</ExecutionTimeLimit>
    <Priority>7</Priority>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>powershell.exe</Command>
      <Arguments>$arguments</Arguments>
    </Exec>
  </Actions>
</Task>
"@

    try {
        Register-ScheduledTask -TaskName $script:TaskName -Xml $xml -Force -ErrorAction Stop | Out-Null
    } catch {
        Write-Host ''
        Write-Host "  Falha ao criar a tarefa: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log "[Agendamento] FALHA: $($_.Exception.Message)"
        return $false
    }

    $quando = switch ($Frequency) {
        'Daily'   { "todo dia as $($Time.ToString('HH:mm'))" }
        'Weekly'  { "toda semana ($WeekDay) as $($Time.ToString('HH:mm'))" }
        'Monthly' { "todo dia $MonthDay do mes as $($Time.ToString('HH:mm'))" }
        'Startup' { '3 minutos apos ligar o PC' }
    }

    Write-Host ''
    Write-Host "  Agendamento criado: $quando" -ForegroundColor Green
    Write-Host '  Roda so a LIMPEZA, sem janelas nem perguntas.' -ForegroundColor Gray
    Write-Host '  Nao inicia com o notebook na bateria.' -ForegroundColor Gray
    Write-Host ''
    Write-Host '  IMPORTANTE: a tarefa aponta para este arquivo em' -ForegroundColor DarkYellow
    Write-Host "  $PSCommandPath" -ForegroundColor DarkYellow
    Write-Host '  Se voce mover a pasta, recrie o agendamento.' -ForegroundColor DarkYellow
    Write-Log "[Agendamento] Criado: $quando"
    return $true
}

function Unregister-CleanupSchedule {
    $task = Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue
    if (-not $task) {
        Write-Host ''
        Write-Host '  Nao existe agendamento para remover.' -ForegroundColor Gray
        return
    }
    Unregister-ScheduledTask -TaskName $script:TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host ''
    Write-Host '  Agendamento removido.' -ForegroundColor Green
    Write-Log '[Agendamento] Removido'
}

function Show-ScheduleStatus {
    $task = Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue
    if (-not $task) { return }

    $info = Get-ScheduledTaskInfo -TaskName $script:TaskName -ErrorAction SilentlyContinue
    $next = if ($info -and $info.NextRunTime) { $info.NextRunTime.ToString('dd/MM/yyyy HH:mm') } else { 'ao ligar o PC' }
    Write-Host "   Limpeza automatica: ATIVA (proxima: $next)" -ForegroundColor Green
}

function Invoke-ScheduleMenu {
    Write-Title 'AGENDAR LIMPEZA AUTOMATICA'

    $existing = Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue
    if ($existing) {
        Write-Host '  Ja existe um agendamento ativo. Criar um novo substitui o atual.' -ForegroundColor Gray
    }

    Write-Host ''
    Write-Host '   [1] Diario' -ForegroundColor White
    Write-Host '   [2] Semanal' -ForegroundColor White
    Write-Host '   [3] Mensal' -ForegroundColor White
    Write-Host '   [4] Sempre que ligar o PC' -ForegroundColor White
    Write-Host '   [5] Remover o agendamento' -ForegroundColor White
    Write-Host '   [6] Voltar' -ForegroundColor White
    Write-Host ''

    $map = @{ '1' = 'Daily'; '2' = 'Weekly'; '3' = 'Monthly'; '4' = 'Startup'; '5' = 'Remove'; '6' = 'Back' }
    $frequency = $null
    while (-not $frequency) {
        $answer = (Read-Host '   Escolha [1-6]').Trim()
        $frequency = $map[$answer]
        if (-not $frequency) { Write-Host '   Opcao invalida.' -ForegroundColor DarkGray }
    }

    if ($frequency -eq 'Back')   { return }
    if ($frequency -eq 'Remove') { Unregister-CleanupSchedule; return }

    # --- Horario (nao se aplica a Startup) ----------------------------
    $time = [datetime]'12:00'
    if ($frequency -ne 'Startup') {
        while ($true) {
            $answer = (Read-Host '   Horario no formato HH:mm (ENTER para 12:00)').Trim()
            if ($answer -eq '') { break }
            $parsed = [datetime]::MinValue
            if ([datetime]::TryParseExact($answer, 'HH:mm', $null, 'None', [ref]$parsed)) {
                $time = $parsed
                break
            }
            Write-Host '   Horario invalido. Exemplo: 14:30' -ForegroundColor DarkGray
        }
    }

    # --- Dia da semana ------------------------------------------------
    $weekDay = 'Sunday'
    if ($frequency -eq 'Weekly') {
        $days = @{
            '1' = @('Monday', 'segunda'); '2' = @('Tuesday', 'terca'); '3' = @('Wednesday', 'quarta')
            '4' = @('Thursday', 'quinta'); '5' = @('Friday', 'sexta'); '6' = @('Saturday', 'sabado')
            '7' = @('Sunday', 'domingo')
        }
        Write-Host '   1) segunda  2) terca  3) quarta  4) quinta  5) sexta  6) sabado  7) domingo' -ForegroundColor Gray
        while ($true) {
            $answer = (Read-Host '   Dia da semana (ENTER para domingo)').Trim()
            if ($answer -eq '') { break }
            if ($days.ContainsKey($answer)) { $weekDay = $days[$answer][0]; break }
            Write-Host '   Opcao invalida.' -ForegroundColor DarkGray
        }
    }

    # --- Dia do mes ---------------------------------------------------
    # Limitado a 28 para nao pular fevereiro.
    $monthDay = 1
    if ($frequency -eq 'Monthly') {
        while ($true) {
            $answer = (Read-Host '   Dia do mes, 1 a 28 (ENTER para 1)').Trim()
            if ($answer -eq '') { break }
            $n = 0
            if ([int]::TryParse($answer, [ref]$n) -and $n -ge 1 -and $n -le 28) { $monthDay = $n; break }
            Write-Host '   Informe um numero entre 1 e 28.' -ForegroundColor DarkGray
        }
    }

    Register-CleanupSchedule -Frequency $frequency -Time $time -WeekDay $weekDay -MonthDay $monthDay | Out-Null
}

# ===================================================================
# Orquestracao
# ===================================================================

function Invoke-Tweaks {
    Write-Title 'OTIMIZACOES'
    Write-Log ''
    Write-Log '===== OTIMIZACOES ====='

    New-SystemRestorePoint
    Disable-Telemetry
    Disable-AdsAndSuggestions
    Disable-ActivityHistory
    Disable-GameDVR
    Disable-SearchBloat
    Disable-CopilotAndRecall
    Disable-WidgetsAndChat
    Disable-BackgroundAppsAndLocation
    Disable-WifiSenseAndP2P
    Disable-Hibernation
    Set-PerformancePowerPlan
    Set-ManualServices
    Set-InterfaceTweaks

    Write-Title 'REDE'
    Set-FastDns
    Set-IPv4Preference

    Write-Title 'DEBLOAT (remocao de apps)'
    Remove-BloatApps
    Remove-OneDriveApp
    Remove-EdgeBrowser

    Write-Host ''
    Write-Step 'Reiniciando o Explorer para aplicar os ajustes de interface...'
    Stop-Process -Name 'explorer' -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1
    if (-not (Get-Process -Name 'explorer' -ErrorAction SilentlyContinue)) {
        Start-Process 'explorer.exe'
    }
}

function Show-Menu {
    Write-Host ''
    Write-Host '   [1] Somente LIMPEZA      - temporarios e caches' -ForegroundColor White
    Write-Host '   [2] LIMPEZA + OTIMIZACOES - tudo, recomendado' -ForegroundColor White
    Write-Host '   [3] Somente OTIMIZACOES   - telemetria, servicos, rede, debloat' -ForegroundColor White
    Write-Host '   [4] AGENDAR limpeza automatica' -ForegroundColor White
    Write-Host '   [5] Sair' -ForegroundColor White
    Write-Host ''
    $map = @{ '1' = 'Clean'; '2' = 'All'; '3' = 'Tweaks'; '4' = 'Schedule'; '5' = 'Exit' }
    while ($true) {
        $answer = (Read-Host '   Escolha uma opcao [1-5]').Trim()
        if ($map.ContainsKey($answer)) { return $map[$answer] }
        Write-Host '   Opcao invalida.' -ForegroundColor DarkGray
    }
}

# ===================================================================
# Main
# ===================================================================

# --- Auto-elevacao: relanca como Administrador preservando os parametros
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Host 'Solicitando privilegios de Administrador...' -ForegroundColor Yellow

    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    foreach ($p in $PSBoundParameters.GetEnumerator()) {
        if ($p.Value -is [switch]) {
            if ($p.Value.IsPresent) { $argList += "-$($p.Key)" }
        } else {
            $argList += @("-$($p.Key)", "`"$($p.Value)`"")
        }
    }
    Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Verb RunAs
    exit
}

$host.UI.RawUI.WindowTitle = 'Otimizador de Sistema v7'

Set-Content -Path $script:LogPath -Value '=================================================' -Encoding UTF8
Write-Log ("Otimizacao iniciada em {0}" -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss'))
Write-Log '================================================='

Write-Host ''
Write-Host '===================================================' -ForegroundColor DarkYellow
Write-Host '   OTIMIZA AE v7 - Limpeza + Otimizacoes + Debloat ' -ForegroundColor Yellow
Write-Host '   Lixeira e Prefetch mantidos.' -ForegroundColor Gray
Write-Host "   Log: $($script:LogPath)" -ForegroundColor Gray
Write-Host '===================================================' -ForegroundColor DarkYellow

$machine = if (Test-Laptop) {
    if (Test-OnBattery) { 'Notebook (na bateria)' } else { 'Notebook (na tomada)' }
} else { 'Desktop' }
Write-Host "   Maquina detectada: $machine" -ForegroundColor Gray
Write-Log "Maquina detectada: $machine"
Show-ScheduleStatus

# --- Modo agendamento: cria/remove a tarefa e sai ------------------
if ($Schedule) {
    if ($Schedule -eq 'Remove') {
        Unregister-CleanupSchedule
    } else {
        $parsed = [datetime]::MinValue
        if (-not [datetime]::TryParseExact($ScheduleTime, 'HH:mm', $null, 'None', [ref]$parsed)) {
            Write-Host ''
            Write-Host "  -ScheduleTime invalido: '$ScheduleTime'. Use HH:mm, por exemplo 14:30." -ForegroundColor Red
            exit 1
        }
        Register-CleanupSchedule -Frequency $Schedule -Time $parsed | Out-Null
    }
    if (-not $NoPrompt) { Read-Host 'Pressione ENTER para sair' }
    exit
}

# Variavel separada de $Mode: o ValidateSet do parametro rejeitaria
# 'Schedule' e 'Exit', que so existem no menu.
$action = $Mode
if (-not $action) {
    if ($NoPrompt) { $action = 'Clean' } else { $action = Show-Menu }
}

if ($action -eq 'Exit') { exit }

if ($action -eq 'Schedule') {
    Invoke-ScheduleMenu
    Write-Host ''
    Read-Host 'Pressione ENTER para sair'
    exit
}

Start-SpaceMeasure

if ($action -in @('Clean', 'All'))  { Invoke-Cleanup }
if ($action -in @('Tweaks', 'All')) { Invoke-Tweaks }

$freed = [math]::Round(((Get-FreeSpace) - $script:StartFree) / 1MB)

Write-Log ''
Write-Log ("TOTAL liberado no C: {0} MB" -f $freed)
Write-Log ("Concluido em {0}" -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss'))

Write-Host ''
Write-Host '===================================================' -ForegroundColor DarkGreen
Write-Host '   CONCLUIDO!' -ForegroundColor Green
if ($action -ne 'Tweaks') {
    Write-Host ("   Espaco total liberado no C: {0} MB" -f $freed) -ForegroundColor Green
}
if ($action -ne 'Clean') {
    Write-Host '   Algumas otimizacoes so valem 100% apos REINICIAR.' -ForegroundColor Yellow
}
Write-Host "   Detalhes por etapa em: $($script:LogPath)" -ForegroundColor Gray
Write-Host '===================================================' -ForegroundColor DarkGreen
Write-Host ''

if (-not $NoPrompt) {
    Read-Host 'Pressione ENTER para sair'
}
