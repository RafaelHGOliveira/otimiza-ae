@echo off
setlocal enabledelayedexpansion
title Otimizador de Sistema v6 (limpeza + otimizacoes + debloat)
color 0E

:: Arquivo de log (Area de Trabalho)
set "LOG=%USERPROFILE%\Desktop\otimiza-log.txt"

:: ===================================================================
:: 1. Auto-elevacao: se relanca como Administrador automaticamente
:: ===================================================================
net session >nul 2>&1
if %errorLevel% neq 0 (
    echo Solicitando privilegios de Administrador...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

echo ================================================= > "%LOG%"
echo Otimizacao iniciada em %DATE% %TIME%             >> "%LOG%"
echo ================================================= >> "%LOG%"

echo ===================================================
echo   OTIMIZACAO v6 - Limpeza + Otimizacoes + Debloat
echo   Lixeira e Prefetch mantidos. Log: %LOG%
echo ===================================================
echo.
echo   [1] Somente LIMPEZA  - temporarios e caches
echo   [2] LIMPEZA + OTIMIZACOES  - tudo, recomendado
echo   [3] Somente OTIMIZACOES  - telemetria, GameDVR, servicos...
echo.
choice /c 123 /n /m "Escolha uma opcao [1/2/3]: "
set "OPT=%errorlevel%"
echo.

:: Mede espaco livre no C: ANTES (em bytes, seguro contra idioma)
for /f "usebackq delims=" %%a in (`powershell -NoProfile -Command "(Get-PSDrive C).Free"`) do set "BEFORE=%%a"
set "LAST=%BEFORE%"

if "%OPT%"=="3" goto TWEAKS

:: ===================================================================
:: [1/11] Temporarios: usuario atual, TODOS os perfis e sistema
:: ===================================================================
echo [1/11] Limpando temporarios (todos os perfis + sistema)...
del /q /f /s "%TEMP%\*" >nul 2>&1
for /d %%p in ("%TEMP%\*") do rmdir "%%p" /s /q >nul 2>&1
del /q /f /s "C:\Windows\Temp\*" >nul 2>&1
for /d %%p in ("C:\Windows\Temp\*") do rmdir "%%p" /s /q >nul 2>&1
for /d %%u in ("C:\Users\*") do (
    del /q /f /s "%%u\AppData\Local\Temp\*" >nul 2>&1
    for /d %%p in ("%%u\AppData\Local\Temp\*") do rmdir "%%p" /s /q >nul 2>&1
)
call :report "1 Temporarios"

:: ===================================================================
:: [2/11] Cache do Windows Update (SoftwareDistribution\Download)
:: ===================================================================
echo [2/11] Limpando cache do Windows Update...
net stop wuauserv >nul 2>&1
net stop bits >nul 2>&1
del /q /f /s "C:\Windows\SoftwareDistribution\Download\*" >nul 2>&1
for /d %%p in ("C:\Windows\SoftwareDistribution\Download\*") do rmdir "%%p" /s /q >nul 2>&1
net start wuauserv >nul 2>&1
net start bits >nul 2>&1
call :report "2 Windows Update"

:: ===================================================================
:: [3/11] Cache do Delivery Optimization (downloads P2P de updates)
:: ===================================================================
echo [3/11] Limpando cache do Delivery Optimization...
powershell -NoProfile -Command "Clear-DeliveryOptimizationCache -Force" >nul 2>&1
call :report "3 Delivery Optimization"

:: ===================================================================
:: [4/11] Cache de miniaturas e icones (regenera sozinho)
:: ===================================================================
echo [4/11] Limpando cache de miniaturas e icones...
for /d %%u in ("C:\Users\*") do (
    del /q /f "%%u\AppData\Local\Microsoft\Windows\Explorer\thumbcache_*.db" >nul 2>&1
    del /q /f "%%u\AppData\Local\Microsoft\Windows\Explorer\iconcache_*.db" >nul 2>&1
)
call :report "4 Miniaturas"

:: ===================================================================
:: [5/11] Cache de navegadores (Chrome, Edge, Firefox) + INetCache
::        Feche os navegadores antes; arquivos em uso sao pulados.
:: ===================================================================
echo [5/11] Limpando cache de navegadores (feche-os antes)...
for /d %%u in ("C:\Users\*") do (
    for /d %%p in ("%%u\AppData\Local\Google\Chrome\User Data\*") do (
        del /q /f /s "%%p\Cache\*" >nul 2>&1
        del /q /f /s "%%p\Code Cache\*" >nul 2>&1
        del /q /f /s "%%p\GPUCache\*" >nul 2>&1
    )
    for /d %%p in ("%%u\AppData\Local\Microsoft\Edge\User Data\*") do (
        del /q /f /s "%%p\Cache\*" >nul 2>&1
        del /q /f /s "%%p\Code Cache\*" >nul 2>&1
        del /q /f /s "%%p\GPUCache\*" >nul 2>&1
    )
    for /d %%p in ("%%u\AppData\Local\Mozilla\Firefox\Profiles\*") do del /q /f /s "%%p\cache2\*" >nul 2>&1
    del /q /f /s "%%u\AppData\Local\Microsoft\Windows\INetCache\*" >nul 2>&1
)
call :report "5 Navegadores"

:: ===================================================================
:: [6/11] Cache do Discord (Cache, Code Cache, GPUCache)
:: ===================================================================
echo [6/11] Limpando cache do Discord...
for /d %%u in ("C:\Users\*") do (
    del /q /f /s "%%u\AppData\Roaming\discord\Cache\*" >nul 2>&1
    del /q /f /s "%%u\AppData\Roaming\discord\Code Cache\*" >nul 2>&1
    del /q /f /s "%%u\AppData\Roaming\discord\GPUCache\*" >nul 2>&1
)
call :report "6 Discord"

:: ===================================================================
:: [7/11] Relatorios de erro e dumps de crash (WER + CrashDumps +
::        Minidump + MEMORY.DMP - este ultimo pode ter varios GB)
:: ===================================================================
echo [7/11] Limpando relatorios de erro e dumps de crash...
del /q /f /s "C:\ProgramData\Microsoft\Windows\WER\ReportQueue\*" >nul 2>&1
for /d %%p in ("C:\ProgramData\Microsoft\Windows\WER\ReportQueue\*") do rmdir "%%p" /s /q >nul 2>&1
del /q /f /s "C:\ProgramData\Microsoft\Windows\WER\ReportArchive\*" >nul 2>&1
for /d %%p in ("C:\ProgramData\Microsoft\Windows\WER\ReportArchive\*") do rmdir "%%p" /s /q >nul 2>&1
for /d %%u in ("C:\Users\*") do del /q /f /s "%%u\AppData\Local\CrashDumps\*" >nul 2>&1
del /q /f "C:\Windows\Minidump\*" >nul 2>&1
del /q /f "C:\Windows\MEMORY.DMP" >nul 2>&1
call :report "7 WER/Dumps"

:: ===================================================================
:: [8/11] Logs antigos do Windows (CBS pode crescer para GB)
:: ===================================================================
echo [8/11] Limpando logs antigos do Windows (CBS)...
del /q /f "C:\Windows\Logs\CBS\*.log" >nul 2>&1
del /q /f /s "C:\Windows\Logs\CBS\*.cab" >nul 2>&1
call :report "8 Logs CBS"

:: ===================================================================
:: [9/11] Caches de shader DirectX/NVIDIA (regeneram sozinhos;
::        primeiro carregamento de jogos pode demorar um pouco mais)
:: ===================================================================
echo [9/11] Limpando caches de shader DirectX/NVIDIA...
for /d %%u in ("C:\Users\*") do (
    del /q /f /s "%%u\AppData\Local\D3DSCache\*" >nul 2>&1
    del /q /f /s "%%u\AppData\Local\NVIDIA\DXCache\*" >nul 2>&1
    del /q /f /s "%%u\AppData\Local\NVIDIA\GLCache\*" >nul 2>&1
)
del /q /f /s "C:\ProgramData\NVIDIA Corporation\NV_Cache\*" >nul 2>&1
call :report "9 Shaders"

:: ===================================================================
:: [10/11] Rede: flush DNS e limpeza do cache ARP
:: ===================================================================
echo [10/11] Rede: flush DNS e limpeza do cache ARP...
ipconfig /flushdns >nul 2>&1
netsh interface ip delete arpcache >nul 2>&1

:: ===================================================================
:: [11/11] TRIM em todos os SSDs (mantem a velocidade de escrita)
:: ===================================================================
echo [11/11] Enviando TRIM aos SSDs...
defrag /C /L

if "%OPT%"=="2" goto TWEAKS
goto RESULT

:: ===================================================================
:: OTIMIZACOES (inspiradas no WinUtil do Chris Titus)
:: Ponto de restauracao criado antes de tudo.
:: Obs.: tweaks de usuario (HKCU) valem para o usuario que elevou.
:: ===================================================================
:TWEAKS
echo.
echo ===== OTIMIZACOES (estilo WinUtil) =====
echo. >> "%LOG%"
echo ===== OTIMIZACOES ===== >> "%LOG%"

:: -------------------------------------------------------------------
:: [T1] Ponto de restauracao (seguranca antes de mexer no sistema)
:: -------------------------------------------------------------------
echo [T1] Criando ponto de restauracao do sistema...
reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore" /v SystemRestorePointCreationFrequency /t REG_DWORD /d 0 /f >nul 2>&1
powershell -NoProfile -Command "Enable-ComputerRestore -Drive 'C:\'; Checkpoint-Computer -Description 'Otimiza AE v6' -RestorePointType 'MODIFY_SETTINGS'" >nul 2>&1
echo [T1] Ponto de restauracao solicitado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T2] Telemetria: servicos + tarefas agendadas + politica
:: -------------------------------------------------------------------
echo [T2] Desativando telemetria (servicos, tarefas e politica)...
sc stop DiagTrack >nul 2>&1
sc config DiagTrack start= disabled >nul 2>&1
sc stop dmwappushservice >nul 2>&1
sc config dmwappushservice start= disabled >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection" /v AllowTelemetry /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection" /v AllowTelemetry /t REG_DWORD /d 0 /f >nul 2>&1
for %%t in (
    "Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser"
    "Microsoft\Windows\Application Experience\ProgramDataUpdater"
    "Microsoft\Windows\Application Experience\StartupAppTask"
    "Microsoft\Windows\Autochk\Proxy"
    "Microsoft\Windows\Customer Experience Improvement Program\Consolidator"
    "Microsoft\Windows\Customer Experience Improvement Program\UsbCeip"
    "Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector"
    "Microsoft\Windows\Feedback\Siuf\DmClient"
    "Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload"
    "Microsoft\Windows\Windows Error Reporting\QueueReporting"
    "Microsoft\Windows\Maps\MapsUpdateTask"
    "Microsoft\Windows\Maps\MapsToastTask"
) do schtasks /Change /TN %%t /Disable >nul 2>&1
echo [T2] Telemetria desativada >> "%LOG%"

:: -------------------------------------------------------------------
:: [T3] ID de publicidade (anuncios personalizados)
:: -------------------------------------------------------------------
echo [T3] Desativando ID de publicidade...
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\AdvertisingInfo" /v Enabled /t REG_DWORD /d 0 /f >nul 2>&1
echo [T3] ID de publicidade desativado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T4] Sugestoes, dicas e apps patrocinados do Windows
:: -------------------------------------------------------------------
echo [T4] Desativando sugestoes e apps patrocinados...
for %%v in (
    ContentDeliveryAllowed OemPreInstalledAppsEnabled PreInstalledAppsEnabled
    SilentInstalledAppsEnabled SystemPaneSuggestionsEnabled SoftLandingEnabled
    RotatingLockScreenOverlayEnabled SubscribedContent-310093Enabled
    SubscribedContent-338387Enabled SubscribedContent-338388Enabled
    SubscribedContent-338389Enabled SubscribedContent-338393Enabled
    SubscribedContent-353694Enabled SubscribedContent-353696Enabled
    SubscribedContent-353698Enabled
) do reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v %%v /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent" /v DisableWindowsConsumerFeatures /t REG_DWORD /d 1 /f >nul 2>&1
echo [T4] Sugestoes/apps patrocinados desativados >> "%LOG%"

:: -------------------------------------------------------------------
:: [T5] Historico de Atividades (Timeline - envio para a Microsoft)
:: -------------------------------------------------------------------
echo [T5] Desativando Historico de Atividades...
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v PublishUserActivities /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v UploadUserActivities /t REG_DWORD /d 0 /f >nul 2>&1
echo [T5] Historico de Atividades desativado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T6] GameDVR / gravacao em segundo plano (melhora FPS em jogos)
:: -------------------------------------------------------------------
echo [T6] Desativando GameDVR (gravacao em segundo plano)...
reg add "HKCU\System\GameConfigStore" /v GameDVR_Enabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\System\GameConfigStore" /v GameDVR_FSEBehaviorMode /t REG_DWORD /d 2 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR" /v AppCaptureEnabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR" /v AllowGameDVR /t REG_DWORD /d 0 /f >nul 2>&1
echo [T6] GameDVR desativado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T7] Bing/Cortana/sugestoes web na busca do Menu Iniciar
:: -------------------------------------------------------------------
echo [T7] Desativando Bing e Cortana na busca...
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Search" /v BingSearchEnabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Search" /v CortanaConsent /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Policies\Microsoft\Windows\Explorer" /v DisableSearchBoxSuggestions /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" /v AllowCortana /t REG_DWORD /d 0 /f >nul 2>&1
echo [T7] Bing/Cortana desativados >> "%LOG%"

:: -------------------------------------------------------------------
:: [T8] Copilot e Recall (analise de conteudo por IA)
:: -------------------------------------------------------------------
echo [T8] Desativando Copilot e Recall...
reg add "HKCU\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot" /v TurnOffWindowsCopilot /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot" /v TurnOffWindowsCopilot /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v ShowCopilotButton /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" /v DisableAIDataAnalysis /t REG_DWORD /d 1 /f >nul 2>&1
echo [T8] Copilot/Recall desativados >> "%LOG%"

:: -------------------------------------------------------------------
:: [T9] Widgets, Noticias e Interesses, botao de Chat da barra
:: -------------------------------------------------------------------
echo [T9] Desativando Widgets, Noticias e botao de Chat...
reg add "HKLM\SOFTWARE\Policies\Microsoft\Dsh" /v AllowNewsAndInterests /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds" /v EnableFeeds /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v TaskbarDa /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v TaskbarMn /t REG_DWORD /d 0 /f >nul 2>&1
echo [T9] Widgets/Noticias/Chat desativados >> "%LOG%"

:: -------------------------------------------------------------------
:: [T10] Apps em segundo plano (economiza RAM e CPU)
:: -------------------------------------------------------------------
echo [T10] Desativando apps em segundo plano...
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" /v GlobalUserDisabled /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" /v LetAppsRunInBackground /t REG_DWORD /d 2 /f >nul 2>&1
echo [T10] Apps em segundo plano desativados >> "%LOG%"

:: -------------------------------------------------------------------
:: [T11] Servico de localizacao
:: -------------------------------------------------------------------
echo [T11] Desativando servico de localizacao...
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location" /v Value /t REG_SZ /d Deny /f >nul 2>&1
reg add "HKLM\SYSTEM\CurrentControlSet\Services\lfsvc\Service\Configuration" /v Status /t REG_DWORD /d 0 /f >nul 2>&1
sc config lfsvc start= demand >nul 2>&1
echo [T11] Localizacao desativada >> "%LOG%"

:: -------------------------------------------------------------------
:: [T12] Wi-Fi Sense e upload P2P do Delivery Optimization
:: -------------------------------------------------------------------
echo [T12] Desativando Wi-Fi Sense e upload P2P de updates...
reg add "HKLM\SOFTWARE\Microsoft\PolicyManager\default\WiFi\AllowWiFiHotSpotReporting" /v value /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Microsoft\PolicyManager\default\WiFi\AllowAutoConnectToWiFiSenseHotspots" /v value /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" /v DODownloadMode /t REG_DWORD /d 0 /f >nul 2>&1
echo [T12] Wi-Fi Sense e P2P desativados >> "%LOG%"

:: -------------------------------------------------------------------
:: [T13] Hibernacao desligada - libera o hiberfil.sys (GBs, ~40%% da RAM)
::       ATENCAO: desliga tambem a Inicializacao Rapida.
:: -------------------------------------------------------------------
echo [T13] Desligando hibernacao (libera hiberfil.sys)...
powercfg /hibernate off >nul 2>&1
echo [T13] Hibernacao desligada >> "%LOG%"

:: -------------------------------------------------------------------
:: [T14] Plano de energia Desempenho Maximo (Ultimate Performance)
::       Guarda o GUID no registro para nao duplicar o plano a cada uso.
:: -------------------------------------------------------------------
echo [T14] Ativando plano de energia de desempenho maximo...
set "UPGUID="
for /f "tokens=3" %%g in ('reg query "HKLM\SOFTWARE\OtimizaAE" /v UltimatePlan 2^>nul ^| find "UltimatePlan"') do set "UPGUID=%%g"
if not defined UPGUID (
    for /f "delims=" %%g in ('powershell -NoProfile -Command "$o = powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>$null; [regex]::Match(($o -join ' '), '[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}').Value"') do set "UPGUID=%%g"
    if defined UPGUID reg add "HKLM\SOFTWARE\OtimizaAE" /v UltimatePlan /t REG_SZ /d "!UPGUID!" /f >nul 2>&1
)
if defined UPGUID (
    powercfg /setactive !UPGUID! >nul 2>&1
) else (
    powercfg /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c >nul 2>&1
)
echo [T14] Plano de energia ajustado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T15] Servicos desnecessarios para Manual (iniciam so quando usados)
::       Nenhum e "disabled": se algo precisar, o Windows liga sozinho.
:: -------------------------------------------------------------------
echo [T15] Colocando servicos desnecessarios em Manual...
for %%s in (
    Fax RemoteRegistry RetailDemo MapsBroker PhoneSvc WpcMonSvc
    WMPNetworkSvc SharedAccess RemoteAccess WerSvc PcaSvc
    XblAuthManager XblGameSave XboxGipSvc XboxNetApiSvc
    WalletService MessagingService PrintNotify SEMgrSvc
    ScDeviceEnum SCardSvr SCPolicySvc TabletInputService
    icssvc lltdsvc CscService diagsvc dmwappushservice
) do sc config %%s start= demand >nul 2>&1
echo [T15] Servicos ajustados para Manual >> "%LOG%"

:: -------------------------------------------------------------------
:: [T16] Ajustes de interface e usabilidade
:: -------------------------------------------------------------------
echo [T16] Ajustes de interface (extensoes, ponteiro, boot detalhado)...
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings" /v TaskbarEndTask /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v HideFileExt /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\Control Panel\Mouse" /v MouseSpeed /t REG_SZ /d 0 /f >nul 2>&1
reg add "HKCU\Control Panel\Mouse" /v MouseThreshold1 /t REG_SZ /d 0 /f >nul 2>&1
reg add "HKCU\Control Panel\Mouse" /v MouseThreshold2 /t REG_SZ /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" /v VerboseStatus /t REG_DWORD /d 1 /f >nul 2>&1
echo [T16] Interface ajustada >> "%LOG%"

:: ===================================================================
:: DEBLOAT - remocoes. Confirmacao separada porque um ponto de
:: restauracao NAO desfaz remocao de aplicativos com seguranca.
:: ===================================================================
echo.
echo ===== DEBLOAT (remocao de apps) =====
echo.
echo Vai remover apps da Microsoft: Bing (Noticias/Tempo/Financas),
echo Xbox App, Skype, Solitaire, Mapas, Clipchamp, Teams, Your Phone,
echo Groove, Filmes, Office Hub, 3D Viewer, Feedback Hub e afins.
echo Ficam: Loja, Calculadora, Fotos, Paint, Notepad, Terminal,
echo Ferramenta de Captura, Xbox Identity Provider e Game Pass.
echo.
choice /c SN /n /m "Remover esses apps? [S/N]: "
if errorlevel 2 (
    echo Debloat de apps ignorado.
    echo [T17] Debloat de apps: ignorado pelo usuario >> "%LOG%"
    goto SKIP_APPS
)
echo Removendo apps... isso leva alguns minutos.
powershell -NoProfile -Command "$apps=@('Microsoft.3DBuilder','Microsoft.549981C3F5F10','Microsoft.BingFinance','Microsoft.BingNews','Microsoft.BingSports','Microsoft.BingWeather','Microsoft.BingSearch','Microsoft.GetHelp','Microsoft.Getstarted','Microsoft.Messaging','Microsoft.Microsoft3DViewer','Microsoft.MicrosoftOfficeHub','Microsoft.MicrosoftSolitaireCollection','Microsoft.MixedReality.Portal','Microsoft.NetworkSpeedTest','Microsoft.News','Microsoft.Office.Lens','Microsoft.Office.Sway','Microsoft.OneConnect','Microsoft.People','Microsoft.Print3D','Microsoft.SkypeApp','Microsoft.Todos','Microsoft.WindowsAlarms','Microsoft.WindowsFeedbackHub','Microsoft.WindowsMaps','Microsoft.WindowsSoundRecorder','Microsoft.XboxApp','Microsoft.XboxGameOverlay','Microsoft.XboxSpeechToTextOverlay','Microsoft.YourPhone','Microsoft.ZuneMusic','Microsoft.ZuneVideo','Microsoft.PowerAutomateDesktop','Microsoft.Windows.DevHome','Microsoft.OutlookForWindows','Microsoft.Copilot','MicrosoftTeams','MSTeams','Clipchamp.Clipchamp','MicrosoftCorporationII.QuickAssist'); foreach($a in $apps){ Get-AppxPackage -Name $a -AllUsers -ErrorAction SilentlyContinue | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue; Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object DisplayName -eq $a | Remove-AppxProvisionedPackage -Online -AllUsers -ErrorAction SilentlyContinue }" >nul 2>&1
echo [T17] Apps de bloatware removidos >> "%LOG%"
:SKIP_APPS

:: -------------------------------------------------------------------
:: [T18] OneDrive
:: -------------------------------------------------------------------
echo.
choice /c SN /n /m "Desinstalar o OneDrive? [S/N]: "
if errorlevel 2 (
    echo OneDrive mantido.
    echo [T18] OneDrive: mantido pelo usuario >> "%LOG%"
    goto SKIP_ONEDRIVE
)
echo Desinstalando OneDrive...
taskkill /f /im OneDrive.exe >nul 2>&1
if exist "%SystemRoot%\SysWOW64\OneDriveSetup.exe" "%SystemRoot%\SysWOW64\OneDriveSetup.exe" /uninstall >nul 2>&1
if exist "%SystemRoot%\System32\OneDriveSetup.exe" "%SystemRoot%\System32\OneDriveSetup.exe" /uninstall >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive" /v DisableFileSyncNGSC /t REG_DWORD /d 1 /f >nul 2>&1
echo [T18] OneDrive desinstalado >> "%LOG%"
:SKIP_ONEDRIVE

:: -------------------------------------------------------------------
:: [T19] Microsoft Edge
::       O WebView2 e MANTIDO: varios programas dependem dele.
::       Pode falhar em algumas versoes do Windows - e esperado.
:: -------------------------------------------------------------------
echo.
echo ATENCAO: remover o Edge pode ser desfeito so reinstalando o navegador,
echo e updates do Windows podem trazer ele de volta.
choice /c SN /n /m "Desinstalar o Microsoft Edge? [S/N]: "
if errorlevel 2 (
    echo Edge mantido.
    echo [T19] Edge: mantido pelo usuario >> "%LOG%"
    goto SKIP_EDGE
)
echo Desinstalando Edge...
taskkill /f /im msedge.exe >nul 2>&1
set "EDGEOK="
for /f "delims=" %%e in ('dir /b /s "C:\Program Files (x86)\Microsoft\Edge\Application\*\Installer\setup.exe" 2^>nul') do (
    "%%e" --uninstall --system-level --verbose-logging --force-uninstall >nul 2>&1
    set "EDGEOK=1"
)
if defined EDGEOK (
    echo [T19] Edge desinstalado >> "%LOG%"
) else (
    echo Instalador do Edge nao encontrado - nada a remover.
    echo [T19] Edge: instalador nao encontrado >> "%LOG%"
)
:SKIP_EDGE

:: -------------------------------------------------------------------
:: Reinicia o Explorer para aplicar os tweaks de interface
:: -------------------------------------------------------------------
echo.
echo Reiniciando o Explorer para aplicar os ajustes de interface...
taskkill /f /im explorer.exe >nul 2>&1
start "" explorer.exe

echo.
echo Otimizacoes aplicadas. Algumas exigem REINICIAR para valer 100%%.

if "%OPT%"=="3" goto DONE_NOSPACE

:: ===================================================================
:: Resultado: espaco total liberado
:: ===================================================================
:RESULT
for /f "usebackq delims=" %%a in (`powershell -NoProfile -Command "[math]::Round(((Get-PSDrive C).Free - %BEFORE%)/1MB)"`) do set "FREED=%%a"

echo. >> "%LOG%"
echo TOTAL liberado no C: !FREED! MB >> "%LOG%"
echo Concluido em %DATE% %TIME% >> "%LOG%"

echo.
echo ===================================================
echo     CONCLUIDO!  Espaco TOTAL liberado no C:  ^| !FREED! MB
echo     Detalhes por etapa salvos em: %LOG%
echo ===================================================
echo.
pause
endlocal
exit /b

:DONE_NOSPACE
echo Concluido em %DATE% %TIME% >> "%LOG%"
echo.
echo ===================================================
echo     CONCLUIDO!  Otimizacoes aplicadas.
echo     Detalhes salvos em: %LOG%
echo ===================================================
echo.
pause
endlocal
exit /b

:: ===================================================================
:: Subrotina: mede o espaco liberado desde a etapa anterior
:: ===================================================================
:report
for /f "usebackq tokens=1,2 delims=|" %%a in (`powershell -NoProfile -Command "$n=(Get-PSDrive C).Free; '{0}|{1}' -f $n,[math]::Round(($n - %LAST%)/1MB,1)"`) do (
    set "NOW=%%a"
    set "D=%%b"
)
echo        -^> liberado nesta etapa: !D! MB
echo [%~1] liberado: !D! MB >> "%LOG%"
set "LAST=!NOW!"
goto :eof
