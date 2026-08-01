@echo off
:: ===================================================================
:: Otimiza AE - lancador
::
:: A logica toda vive em Otimiza-AE.ps1. Este .bat existe so para
:: manter o duplo-clique funcionando e contornar a politica de
:: execucao do PowerShell, que por padrao bloqueia scripts .ps1.
:: ===================================================================

set "PS1=%~dp0Otimiza-AE.ps1"

if not exist "%PS1%" (
    echo.
    echo   ERRO: Otimiza-AE.ps1 nao encontrado em:
    echo   %~dp0
    echo.
    echo   Baixe o repositorio inteiro, nao so este arquivo.
    echo.
    pause
    exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
