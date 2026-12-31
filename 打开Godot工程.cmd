@echo off
pushd "%~dp0"
start "" "engine\Godot_v4.8-stable_win64.exe" --editor --path "%~dp0game"
popd
