# Constants read as raw views (`VICTORY_RAW_CONSTANTS`)

Design note, 2026-11-30. Restore point before this work:
`C:\Users\Ben08\Downloads\deeznutzbuild-backup-20261130-stable` (`RESTORE.ps1`).

## Why

In the busy city the view heap's 262,144 dynamic slots run out several times a frame
(docs/findings.md, "Busy city"): draws wait for flights to land, and some are refused their
tables. 95 % of the dynamic slots go to tables made afresh because they hold constant-buffer
views (some 10,000 tables and 74,000 slots a frame at 6,000 draws). They are made afresh
because a host constant-buffer view must begin on 256 bytes and the console's begin on 16, so
each list copies the constants to an aligned place of its own and points a table of its own at
them. Only 8 % of the title's constant views are 256-byte aligned.

A raw buffer view may begin on any 16 bytes. Measured: every constant view in those tables
(13,500-14,500 a frame) lies 16-byte aligned in a host copy of title memory that holds it, at a
16-byte aligned host address. Read as raw bytes, through a raw view of the host copy made in the
title's own slot, as tables' buffer views are already read, a constant-buffer table needs no
slots of its own and no copy per list.

## What changes, with the switch on

Translator (`victory-shader`, part of the shader cache key):

- `smem`: `s_buffer_load_dword*` through a table's or the heap's constant-buffer descriptor reads
  the view as raw bytes (`rawBufferLoad`, the path a table's SRV takes), not `cbufferLoadLegacy`.
- The per-lane read of a constant buffer (a dynamically indexed array, 16-byte rows) likewise.
- Root constant-buffer views (`root_cbv_handle`) are root descriptors, not heap slots: unchanged.

Host (`victory-gpu`):

- A title slot that holds a constant view (`View::Constant(address, size)`) is made as a raw view
  of the host copy holding `[address, address + size)`, size rounded up to whole dwords, not as a
  constant-buffer view; null if no host copy holds it, as other buffer views.
- Tables are no longer made afresh for holding constant views (`group.has_cbv`); tables past the
  title slots the host heap holds still are, with their constant entries made as raw views too.
- A draw that reads a constant view brings its bytes in the host copy up to date as it does a
  buffer view's (`readable`), in place of the copy per list (`defer_constants`).

## What must stay true

- What a draw reads of its constants is title memory as the draw's submission sends it: the host
  copy is refreshed at the submission, as for every buffer a draw reads. The per-list copy was
  taken at the same point (`defer_constants`: at the submission), so the bytes are the same.
- A title that writes constants the card has not read yet waits on its fences, which we signal
  after the flights land, as it does for vertex and other buffers read from host copies.
- The constant-buffer path stays for the switch off, unchanged; translations of each form are
  cached apart (`VICTORY_RAW_CONSTANTS` is in `shader_cache::KEYED`).

## Where it is

- Translator: `emit::raw_constants` / `with_raw_constants` (mod.rs); `lower.rs`
  `constants_handle`, `raw_dword`, `constant_dword`, used by `smem` (scalar loads, and the
  heap-picked branch) and by the per-lane constant read in `buffer`.
- Cache key: `VICTORY_RAW_CONSTANTS` in `shader_cache::KEYED`.
- Host: `descriptor/host.rs` `view_elements`, `buffer_range`, `make_twinned` (through
  `buffer_srv`), `null_for`, `make_listed`, `constant_raw_bytes`; `draw.rs` `State::tables`
  (no fresh table for constants; constant entries of fresh tables made as buffer views).
- Tests: `valu_tests::raw_constants_read_what_constant_buffer_views_read_by_scalar_loads`,
  `raw_constants_read_bytes_and_halfwords_per_lane` (on the card, both forms);
  `descriptor::host` `raw_constants_make_a_raw_view_where_a_constant_view_cannot_begin`.
- Preload with it: `play-foxhound.ps1 -PreloadOnly -More @{ VICTORY_RAW_CONSTANTS = '1' }`.

## How it is checked

- Card tests: a translated program reads constants through both forms from the same bytes and
  gets the same values, scalar and per-lane, at offsets that are 16- and not 256-byte aligned.
- The `fresh_stats` lines (diagnostics build): fresh tables and slots a frame, on and off.
- Bench on and off (fps, card busy %: raw reads may cost the card more than constant reads), and a
  drive through the city on and off (frames over 50 and 100 ms, slot waits, refused tables).
- On by default only if the city is smoother and the card's time does not grow past what it saves.

## Status (2026-11-30)

On in the launchers' settings (`scripts/play-foxhound.ps1`, so `PLAY_FRAMEGEN` and the benches):
`VICTORY_RAW_CONSTANTS = '1'`. The code's default (`emit::raw_constants`) stays off, so the
shaders already preloaded with the switch set are the ones served; making the code default on
would change the translator's source hash and need a full preload. Measurements: docs/findings.md.
To turn it off: set it to '0' there (and preload again, or the first start compiles shaders).
