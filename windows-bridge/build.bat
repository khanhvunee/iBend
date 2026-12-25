@echo off
setlocal
set GCC=C:\MinGW\bin\gcc.exe
if not exist "%GCC%" (
    echo [ERROR] MinGW gcc.exe not found at %GCC%
    exit /b 1
)
"%GCC%" -O3 -Wall -Wextra "%~dp0iBendBridge.c" -o "%~dp0iBendBridge.exe" -lws2_32 -lwinmm
if errorlevel 1 (
    echo [ERROR] Build failed!
    exit /b 1
)
echo [OK] Built "%~dp0iBendBridge.exe"
