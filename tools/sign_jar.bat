@echo off
rem Signs WTAGarouVisuals.jar for ZombieBuddy and checks the result.
rem Double-click it, or run it from any folder. Run it after every jar rebuild.
rem It does the same thing as:  py tools\sign_jar_zbs.py sign
setlocal

rem Move to the mod folder (the folder above tools\), wherever this was started from.
pushd "%~dp0.." || (echo Could not find the mod folder. & goto :end)

rem Use the py launcher if there is one, otherwise python.
set "PYCMD="
where py >nul 2>nul && set "PYCMD=py"
if not defined PYCMD (
    where python >nul 2>nul && set "PYCMD=python"
)
if not defined PYCMD (
    echo Python was not found. Install it from python.org, then try again.
    set "RC=1"
    goto :done
)

echo Signing the jar...
%PYCMD% tools\sign_jar_zbs.py sign
if errorlevel 1 (
    echo.
    echo SIGNING FAILED. See the message above.
    set "RC=1"
    goto :done
)

echo.
echo Checking the signature...
%PYCMD% tools\sign_jar_zbs.py verify
if errorlevel 1 (
    echo.
    echo CHECK FAILED. See the message above.
    set "RC=1"
    goto :done
)

echo.
echo Signed and checked. Now copy the mod into your Zomboid mods folder if you have not yet.
set "RC=0"

:done
popd

:end
echo.
pause
exit /b %RC%
