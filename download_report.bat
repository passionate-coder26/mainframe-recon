@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0download_report.ps1" %*
