# Vivo~X Feedback (Q-SYS plugin)

Feedback suppressor with a hold-able result: **Evaluate** on = detect and notch feedback; off = freeze the notches.
Includes an RTA and **Push** to a Code Name EQ (Vivo~Dynamic EQ or native Parametric EQ with Script Access).

- Version: 1.0.0.0 (`XFeedback.qplug`)
- Install: copy `XFeedback.qplug` to `Documents\QSC\Q-Sys Designer\Plugins\XFeedback\`
- Notches 1-12 (default 6), deepen in 3 dB steps to Max Notch Depth; hidden 1/24-octave detector.
- Push moves the notches (overwrites all bands on the target, then clears them here).
- Tests: `py <qsys-kit>\tools\run_test.py tests\XFeedback_test.lua`; `tests\tick_cost.lua` measures tick cost.
- Not yet verified in Designer: native PEQ script control names, Push into another plugin.
- Decisions: `docs/adr/`.
