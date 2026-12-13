@echo off
chcp 65001 >nul
title ShellMods 管理器 - 本地网页服务
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0server.ps1" %*
if errorlevel 1 pause
