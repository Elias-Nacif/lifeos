@echo off
rem ======================================================================
rem  Gera o instalador do LifeOS no seu computador.
rem  Requisitos: Flutter (stable), Visual Studio 2022 com "Desenvolvimento
rem  para desktop com C++" e Inno Setup 6 (https://jrsoftware.org/isdl.php).
rem  Uso: clique duas vezes neste arquivo, ou rode no PowerShell:
rem       .\scripts\gerar-instalador.bat
rem ======================================================================
setlocal
cd /d "%~dp0\.."

echo.
echo [1/6] Arquivos da plataforma Windows...
if not exist windows\runner (
  call flutter create --platforms=windows --org br.com.lifeos --project-name lifeos . || goto :erro
  copy /Y assets\app_icon.ico windows\runner\resources\app_icon.ico >nul
  powershell -NoProfile -Command "(Get-Content windows\runner\main.cpp) -replace 'L\"lifeos\"', 'L\"LifeOS\"' | Set-Content windows\runner\main.cpp"
)

echo [2/6] Dependencias...
call flutter pub get || goto :erro

echo [3/6] Codigo do banco (Drift)...
call dart run build_runner build --delete-conflicting-outputs || goto :erro

echo [4/6] Compilando versao Release (alguns minutos)...
call flutter build windows --release || goto :erro

echo [5/6] Runtime do Visual C++...
for %%D in (msvcp140.dll vcruntime140.dll vcruntime140_1.dll) do (
  if exist "%WINDIR%\System32\%%D" copy /Y "%WINDIR%\System32\%%D" build\windows\x64\runner\Release\ >nul
)

echo [6/6] Instalador (Inno Setup)...
set "ISCC=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
if not exist "%ISCC%" (
  echo.
  echo Inno Setup 6 nao encontrado. Instale em https://jrsoftware.org/isdl.php
  echo O app ja esta pronto em build\windows\x64\runner\Release\lifeos.exe
  goto :fim
)
"%ISCC%" installer\lifeos.iss || goto :erro

echo.
echo Pronto! Instalador em installer\Output\
explorer installer\Output
goto :fim

:erro
echo.
echo *** Algo deu errado. Copie as mensagens acima e envie para correcao. ***

:fim
pause
endlocal
