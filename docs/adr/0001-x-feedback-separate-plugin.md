# 0001: Feedback suppression is its own plugin, with frozen notches and Push

- Date: 2026-11-23   Status: accepted

## Context
The Dynamic EQ plugin works well, and the programmer wants it left alone. The native Notch Feedback
Controller is either always adapting or bypassed: there is no "keep what you found" state. 16 mics, one
instance each, so DSP per instance counts.

## Decision
A separate plugin, `Vivo~X Feedback`:
- Audio: Input -> embedded `equalizer_parametric` (N bands = "Feedback Notches" property, 1-12, default 6)
  -> Output.
- Detection: a hidden `rta_bandpass` at 241 bands (1/24 octave) on the processed output. A peak counts as
  feedback when it stands "Sensitivity" dB above its neighbours, is above "Detect Floor", and stays in
  the same place for the "Detect Time".
- Action: a new notch at -6 dB, 1/10 octave wide, or 3 dB deeper on an existing notch within 1/12 octave,
  down to "Max Notch Depth" (default -18 dB). When every notch is in use, the shallowest one is reused.
- **Evaluate** on: detect and adjust. Off: the notches stay exactly where they are (they are plugin controls,
  saved with the design). **Clear** empties them.
- A display RTA with Pre/Post, as in Dynamic EQ.
- **Push** writes the notches to a script-accessible Dynamic EQ or native Parametric EQ, picked by Code Name
  from a list:
  - It overwrites the target from band 1. The target's remaining bands are switched off (Dynamic EQ) or
    bypassed (PEQ).
  - On a Dynamic EQ band the dynamics are made neutral: Ratio 1:1, Threshold at maximum.
  - The notches that were written are then cleared here (a move); any that did not fit stay here.

## Rejected options
- Building it into Dynamic EQ: risks a plugin that works.
- The native Notch Feedback Controller: it cannot freeze.
- Detecting with the 1/3-octave display RTA: too coarse to place a narrow notch.
- Push only into unused target bands: the programmer chose overwrite, because pushing is a deliberate act.

## Consequences
Two plugins to maintain. The PEQ control names and the RTA level units are confirmed only through Debug
Print (`rms` and `frequency` are known from the Dynamic EQ test). Sustained pure tones (a sine test signal,
a held note) can look like feedback, so leave Evaluate off during line checks.
