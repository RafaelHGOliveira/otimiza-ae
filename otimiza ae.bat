@echo off
setlocal enabledelayedexpansion
title Otimizador de Sistema v4 (sem DISM - limpeza ampla)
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
echo   OTIMIZACAO v4 - Limpeza ampla (sem DISM)
echo   Lixeira e Prefetch mantidos. Log: %LOG%
echo ===================================================
echo.

:: Mede espaco livre no C: ANTES (em bytes, seguro contra idioma)
for /f "usebackq delims=" %%a in (`powershell -NoProfile -Command "(Get-PSDrive C).Free"`) do set "BEFORE=%%a"
set "LAST=%BEFORE%"

:: ===================================================================
:: [1/10] Temporarios: usuario atual, TODOS os perfis e sistema
:: ===================================================================
echo [1/10] Limpando temporarios (todos os perfis + sistema)...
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
:: [2/10] Cache do Windows Update (SoftwareDistribution\Download)
:: ===================================================================
echo [2/10] Limpando cache do Windows Update...
net stop wuauserv >nul 2>&1
net stop bits >nul 2>&1
del /q /f /s "C:\Windows\SoftwareDistribution\Download\*" >nul 2>&1
for /d %%p in ("C:\Windows\SoftwareDistribution\Download\*") do rmdir "%%p" /s /q >nul 2>&1
net start wuauserv >nul 2>&1
net start bits >nul 2>&1
call :report "2 Windows Update"

:: ===================================================================
:: [3/10] Cache do Delivery Optimization (downloads P2P de updates)
::        (corrigido: era Delete-, o certo e Clear-)
:: ===================================================================
echo [3/10] Limpando cache do Delivery Optimization...
powershell -NoProfile -Command "Clear-DeliveryOptimizationCache -Force" >nul 2>&1
call :report "3 Delivery Optimization"

:: ===================================================================
:: [4/10] Cache de miniaturas e icones (regenera sozinho)
:: ===================================================================
echo [4/10] Limpando cache de miniaturas e icones...
for /d %%u in ("C:\Users\*") do (
    del /q /f "%%u\AppData\Local\Microsoft\Windows\Explorer\thumbcache_*.db" >nul 2>&1
    del /q /f "%%u\AppData\Local\Microsoft\Windows\Explorer\iconcache_*.db" >nul 2>&1
)
call :report "4 Miniaturas"

:: ===================================================================
:: [5/10] Cache de navegadores (Chrome, Edge, Firefox)
::        Feche os navegadores antes; arquivos em uso sao pulados.
:: ===================================================================
echo [5/10] Limpando cache de navegadores (feche-os antes)...
for /d %%u in ("C:\Users\*") do (
    for /d %%p in ("%%u\AppData\Local\Google\Chrome\User Data\*") do del /q /f /s "%%p\Cache\*" >nul 2>&1
    for /d %%p in ("%%u\AppData\Local\Microsoft\Edge\User Data\*") do del /q /f /s "%%p\Cache\*" >nul 2>&1
    for /d %%p in ("%%u\AppData\Local\Mozilla\Firefox\Profiles\*") do del /q /f /s "%%p\cache2\*" >nul 2>&1
)
call :report "5 Navegadores"

:: ===================================================================
:: [6/10] Cache do Discord (Cache, Code Cache, GPUCache)
:: ===================================================================
echo [6/10] Limpando cache do Discord...
for /d %%u in ("C:\Users\*") do (
    del /q /f /s "%%u\AppData\Roaming\discord\Cache\*" >nul 2>&1
    del /q /f /s "%%u\AppData\Roaming\discord\Code Cache\*" >nul 2>&1
    del /q /f /s "%%u\AppData\Roaming\discord\GPUCache\*" >nul 2>&1
)
call :report "6 Discord"

:: ===================================================================
:: [7/10] Relatorios de erro e dumps de crash (WER + CrashDumps)
:: ===================================================================
echo [7/10] Limpando relatorios de erro e dumps de crash...
del /q /f /s "C:\ProgramData\Microsoft\Windows\WER\ReportQueue\*" >nul 2>&1
for /d %%p in ("C:\ProgramData\Microsoft\Windows\WER\ReportQueue\*") do rmdir "%%p" /s /q >nul 2>&1
del /q /f /s "C:\ProgramData\Microsoft\Windows\WER\ReportArchive\*" >nul 2>&1
for /d %%p in ("C:\ProgramData\Microsoft\Windows\WER\ReportArchive\*") do rmdir "%%p" /s /q >nul 2>&1
for /d %%u in ("C:\Users\*") do del /q /f /s "%%u\AppData\Local\CrashDumps\*" >nul 2>&1
call :report "7 WER/Dumps"

:: ===================================================================
:: [8/10] Logs antigos do Windows (CBS pode crescer para GB)
:: ===================================================================
echo [8/10] Limpando logs antigos do Windows (CBS)...
del /q /f "C:\Windows\Logs\CBS\*.log" >nul 2>&1
del /q /f /s "C:\Windows\Logs\CBS\*.cab" >nul 2>&1
call :report "8 Logs CBS"

:: ===================================================================
:: [9/10] Rede: flush DNS e reset da tabela ARP
:: ===================================================================
echo [9/10] Rede: flush DNS e reset da tabela ARP...
ipconfig /flushdns >nul 2>&1
arp -d >nul 2>&1

:: ===================================================================
:: [10/10] TRIM em todos os SSDs (mantem a velocidade de escrita)
:: ===================================================================
echo [10/10] Enviando TRIM aos SSDs...
defrag /C /L

:: ===================================================================
:: Resultado: espaco total liberado
:: ===================================================================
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
