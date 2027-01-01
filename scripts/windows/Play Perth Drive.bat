@echo off
cd /d "%~dp0"
if exist "PerthDrive.exe" (
  start "" "PerthDrive.exe"
  exit /b
)
for %%G in (Godot_v4.8*win64.exe) do (
  start "" "%%G" --main-pack "PerthDrive.pck"
  exit /b
)
echo Perth Drive needs the free Godot 4.8 program in this folder.
echo Open READ ME FIRST.txt and follow step 1.
pause
