@echo off
rem SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
rem SPDX-License-Identifier: LicenseRef-Solarity-AI-Use
rem Installs or updates the Claude usage widget for this Windows user (no admin rights needed).
rem Double-click this file in the unzipped folder. Running it again updates the widget and keeps your settings.
title Claude usage widget installer
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0claude-usage-widget\install.ps1"
set "rc=%errorlevel%"
echo.
pause
rem Scripts get the installer's real result (0 = installed); pause alone would hide a failed install.
exit /b %rc%
