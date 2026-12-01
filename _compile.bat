@echo off
rem Project: Tiko Editor
rem File: _compile.bat
rem Purpose: Build the native FreeBASIC application on Windows.
rem Responsibilities: locate the repository and compile src/tiko.bas with omaGUI.
rem This script intentionally does not package the legacy Windows application.

setlocal
cd /d "%~dp0"
if not exist bin mkdir bin
fbc -O 2 -i "src\omaGUI-main" "src\tiko.bas" -x "bin\tiko.exe"
if errorlevel 1 exit /b %ERRORLEVEL%

if not exist "bin\assets\fonts" mkdir "bin\assets\fonts"
if errorlevel 1 exit /b 1
copy /Y "src\Images\app.png" "bin\assets\app.png"
if errorlevel 1 exit /b 1
copy /Y "src\Images\app.bmp" "bin\assets\app.bmp"
if errorlevel 1 exit /b 1
if not exist "bin\LICENSES" mkdir "bin\LICENSES"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\assets\fonts\cascadia_mono.ogf" "bin\assets\fonts\"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\assets\fonts\cascadia_mono_9.ogf" "bin\assets\fonts\"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\assets\fonts\terminal_spleen_8x16.ogf" "bin\assets\fonts\"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\assets\fonts\noto_sans_cjk_sc.ogf" "bin\assets\fonts\"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\assets\fonts\noto_sans_ui.ogf" "bin\assets\fonts\"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\assets\fonts\noto_sans_ui_bold.ogf" "bin\assets\fonts\"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\LICENSES\Cascadia-Mono-OFL.txt" "bin\LICENSES\"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\LICENSES\Spleen-BSD-2-Clause.txt" "bin\LICENSES\"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\LICENSES\Noto-CJK-OFL.txt" "bin\LICENSES\"
if errorlevel 1 exit /b 1
copy /Y "src\omaGUI-main\LICENSES\Noto-Sans-OFL.txt" "bin\LICENSES\"
if errorlevel 1 exit /b 1

rem end of _compile.bat
