@echo off
setlocal enabledelayedexpansion
title Otimizador de Sistema v5 (limpeza ampla + otimizacoes estilo WinUtil)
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
echo   OTIMIZACAO v5 - Limpeza ampla + tweaks (sem DISM)
echo   Lixeira e Prefetch mantidos. Log: %LOG%
echo ===================================================
echo.
echo   [1] Somente LIMPEZA  - temporarios e caches
echo   [2] LIMPEZA + OTIMIZACOES  - tudo, recomendado
echo   [3] Somente OTIMIZACOES  - telemetria, GameDVR, sugestoes...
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
::        Agora inclui Code Cache e GPUCache (estilo WinUtil).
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
:: Todas reversiveis; ponto de restauracao criado antes.
:: Obs.: tweaks de usuario (HKCU) valem para o usuario que elevou.
:: ===================================================================
:TWEAKS
echo.
echo ===== OTIMIZACOES (estilo WinUtil) =====
echo. >> "%LOG%"
echo ===== OTIMIZACOES ===== >> "%LOG%"

:: -------------------------------------------------------------------
:: [T1/8] Ponto de restauracao (seguranca antes de mexer no sistema)
:: -------------------------------------------------------------------
echo [T1/8] Criando ponto de restauracao do sistema...
reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore" /v SystemRestorePointCreationFrequency /t REG_DWORD /d 0 /f >nul 2>&1
powershell -NoProfile -Command "Enable-ComputerRestore -Drive 'C:\'; Checkpoint-Computer -Description 'Otimiza AE v5' -RestorePointType 'MODIFY_SETTINGS'" >nul 2>&1
echo [T1] Ponto de restauracao solicitado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T2/8] Telemetria: servicos DiagTrack/dmwappushservice + tarefas
::        agendadas de coleta de dados + politica AllowTelemetry
:: -------------------------------------------------------------------
echo [T2/8] Desativando telemetria (servicos, tarefas e politica)...
sc stop DiagTrack >nul 2>&1
sc config DiagTrack start= disabled >nul 2>&1
sc stop dmwappushservice >nul 2>&1
sc config dmwappushservice start= disabled >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection" /v AllowTelemetry /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection" /v AllowTelemetry /t REG_DWORD /d 0 /f >nul 2>&1
schtasks /Change /TN "Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser" /Disable >nul 2>&1
schtasks /Change /TN "Microsoft\Windows\Application Experience\ProgramDataUpdater" /Disable >nul 2>&1
schtasks /Change /TN "Microsoft\Windows\Autochk\Proxy" /Disable >nul 2>&1
schtasks /Change /TN "Microsoft\Windows\Customer Experience Improvement Program\Consolidator" /Disable >nul 2>&1
schtasks /Change /TN "Microsoft\Windows\Customer Experience Improvement Program\UsbCeip" /Disable >nul 2>&1
schtasks /Change /TN "Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector" /Disable >nul 2>&1
schtasks /Change /TN "Microsoft\Windows\Feedback\Siuf\DmClient" /Disable >nul 2>&1
schtasks /Change /TN "Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload" /Disable >nul 2>&1
echo [T2] Telemetria desativada >> "%LOG%"

:: -------------------------------------------------------------------
:: [T3/8] ID de publicidade (anuncios personalizados)
:: -------------------------------------------------------------------
echo [T3/8] Desativando ID de publicidade...
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\AdvertisingInfo" /v Enabled /t REG_DWORD /d 0 /f >nul 2>&1
echo [T3] ID de publicidade desativado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T4/8] Sugestoes, dicas e apps patrocinados do Windows
::        (ContentDeliveryManager - "Consumer Features" do WinUtil)
:: -------------------------------------------------------------------
echo [T4/8] Desativando sugestoes e apps patrocinados...
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v ContentDeliveryAllowed /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v OemPreInstalledAppsEnabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v PreInstalledAppsEnabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SilentInstalledAppsEnabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-338387Enabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-338388Enabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-338389Enabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-353698Enabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SystemPaneSuggestionsEnabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent" /v DisableWindowsConsumerFeatures /t REG_DWORD /d 1 /f >nul 2>&1
echo [T4] Sugestoes/apps patrocinados desativados >> "%LOG%"

:: -------------------------------------------------------------------
:: [T5/8] Historico de Atividades (Timeline - envio para a Microsoft)
:: -------------------------------------------------------------------
echo [T5/8] Desativando Historico de Atividades...
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v PublishUserActivities /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v UploadUserActivities /t REG_DWORD /d 0 /f >nul 2>&1
echo [T5] Historico de Atividades desativado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T6/8] GameDVR / Game Bar em segundo plano (melhora FPS em jogos)
:: -------------------------------------------------------------------
echo [T6/8] Desativando GameDVR (gravacao em segundo plano)...
reg add "HKCU\System\GameConfigStore" /v GameDVR_Enabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR" /v AppCaptureEnabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR" /v AllowGameDVR /t REG_DWORD /d 0 /f >nul 2>&1
echo [T6] GameDVR desativado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T7/8] Bing/sugestoes web na busca do Menu Iniciar
:: -------------------------------------------------------------------
echo [T7/8] Desativando Bing na busca do Menu Iniciar...
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Search" /v BingSearchEnabled /t REG_DWORD /d 0 /f >nul 2>&1
reg add "HKCU\SOFTWARE\Policies\Microsoft\Windows\Explorer" /v DisableSearchBoxSuggestions /t REG_DWORD /d 1 /f >nul 2>&1
echo [T7] Bing na busca desativado >> "%LOG%"

:: -------------------------------------------------------------------
:: [T8/8] "Finalizar tarefa" no clique direito da barra (Win11)
:: -------------------------------------------------------------------
echo [T8/8] Ativando "Finalizar tarefa" no clique direito da barra...
reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings" /v TaskbarEndTask /t REG_DWORD /d 1 /f >nul 2>&1
echo [T8] Finalizar tarefa ativado >> "%LOG%"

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
