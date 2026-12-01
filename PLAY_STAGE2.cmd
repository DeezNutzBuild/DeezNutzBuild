@echo off
rem Same as PLAY_FRAMEGEN.cmd mode 0 (Series S, DLSS Quality, no frame generation),
rem with stage 2 of the submitting thread's rework on: dirty memory taken ahead of
rem time on the asking thread (VICTORY_STAGE2=1). Stage 1 stays off (it did not help).
rem Its ms are on the log's "stage 2" line every second, on or off. ASCII only.
setlocal
set "VICTORY_STAGE2=1"
call "%~dp0PLAY_FRAMEGEN.cmd" 0
