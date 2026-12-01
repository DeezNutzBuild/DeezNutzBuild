@echo off
rem Same as PLAY_FRAMEGEN.cmd mode 0 (Series S, DLSS Quality, no frame generation),
rem with the title allowed two frames ahead of the thread that prepares submissions
rem (VICTORY_SUBMIT_FRAMES=2, VICTORY_SUBMIT_DEPTH=128; PLAY_FRAMEGEN.cmd: one, 64).
rem Busy scenes left that thread idle 15-20 ms a frame waiting for the title, and the
rem title waiting for it at presents. About one frame more input latency. ASCII only.
setlocal
set "VICTORY_SUBMIT_FRAMES=2"
set "VICTORY_SUBMIT_DEPTH=128"
call "%~dp0PLAY_FRAMEGEN.cmd" 0
