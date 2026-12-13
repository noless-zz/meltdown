@echo off
rem Opens the skin workbench window (#2199, SKN-5): double-click it in Explorer.
rem pythonw (or the launcher's pyw) runs it without a console window behind it.
cd /d "%~dp0.."
where pyw >nul 2>nul && (start "" pyw -3 tools\skin_window.py & exit /b 0)
where pythonw >nul 2>nul && (start "" pythonw tools\skin_window.py & exit /b 0)
echo Missing required tool: Python 3 (install it from python.org and tick "Add to PATH")
pause
