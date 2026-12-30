@echo off
rem Builds and runs the test, then glock17_store.asi (Visual Studio 2022, VISE headers: MIT). Output folder = first argument.
call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
set SRC=%~dp0
cd /d %1 || exit /b 1
set F=/nologo /std:c++20 /O2 /MT /W4 /EHsc /I D:\ClaudeTemp\vise-lecture\main\sdk\include
cl %F% "%SRC%test.cpp" /Fe:glock17_store_test.exe || exit /b 1
.\glock17_store_test.exe || exit /b 1
cl %F% /LD "%SRC%glock17_store.cpp" /Fe:glock17_store.asi /link /DLL || exit /b 1
