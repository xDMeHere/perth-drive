@echo off
rem Runs Perth Drive as a server with no window of the game. Friends join with the code it prints. Close this window to stop.
cd /d "%~dp0"
if exist "PerthDrive.exe" (
  "PerthDrive.exe" --headless -- --server --router
  pause
  exit /b
)
for %%G in (Godot_v4.8*console.exe Godot_v4.8*win64.exe) do (
  "%%G" --headless --main-pack "PerthDrive.pck" -- --server --router
  pause
  exit /b
)
echo Perth Drive needs the free Godot 4.8 program in this folder.
echo Open READ ME FIRST.txt and follow step 1.
pause
