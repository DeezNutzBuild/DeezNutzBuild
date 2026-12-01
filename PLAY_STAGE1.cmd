@echo off
rem Same as PLAY_FRAMEGEN.cmd mode 0 (Series S, DLSS Quality, no frame generation),
rem with stage 1 of the submitting thread's rework on: uploads to copies in the
rem card's memory over the copy queue (VICTORY_STAGE1=1). PLAY_FRAMEGEN.cmd: off.
rem Its ms are on the log's "stage 1" line every second, on or off. ASCII only.
setlocal
set "VICTORY_STAGE1=1"
call "%~dp0PLAY_FRAMEGEN.cmd" 0
