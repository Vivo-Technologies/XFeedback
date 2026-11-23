-- Offline runtime test for XFeedback.qplug (run: py <KIT>\tools\run_test.py tests\XFeedback_test.lua)
-- Covers: init, FindPeaks (narrow peak yes, broad hump / below floor no), Evaluate off = frozen,
-- Evaluate on = notch after Detect Time, deepen in 3 dB steps to max, second notch, reuse shallowest,
-- Clear, Bypass, target scan, Push (move) to a Dynamic EQ and to a Parametric EQ. Real EzSVG.

NN, NC, NDET = 6, 1, 241

-- Like Q-SYS: Controls["<Comp>.<ctl>"] is nil unless it exists (registered in Embedded)
Embedded = {}
do
  local mt = getmetatable(Controls)
  local auto = mt.__index
  mt.__index = function(t, k)
    if type(k) == "string" and k:find("^%w+%.") then
      return Embedded[k]
    end
    return auto(t, k)
  end
end

Properties = {
  ["Channels"] = {Value = NC}, ["Feedback Notches"] = {Value = NN}, ["Max Notch Depth (dB)"] = {Value = -18},
  ["Sensitivity"] = {Value = "Medium"}, ["Detect Time"] = {Value = "0.6 s"}, ["Detect Floor (dB)"] = {Value = -60},
  ["RTA Resolution"] = {Value = "1/3 Octave"}, ["RTA Scale"] = {Value = "-80 to 0 dB"},
  ["Graph Refresh"] = {Value = "10 Hz"}, ["Debug Print"] = {Value = false},
}
Crypto = {Base64Encode = function(s) return s end}

-- embedded blocks: PEQ as a global, RTAs only as Controls["<Comp>.rms"] (the 10.5 shape)
local peqNames = {}
for n = 1, NN do
  for _, k in ipairs({"frequency", "gain", "bandwidth", "bypass", "type"}) do
    peqNames[#peqNames + 1] = k .. "." .. n
  end
end
peqNames[#peqNames + 1] = "bypass"
FbPeq = Mock.DefineComponent("FbPeq", peqNames)
local function Mixer(name, nIn)
  local t = {}
  for i = 1, nIn do
    t[#t + 1] = "input." .. i .. ".output.1.mute"; t[#t + 1] = "input." .. i .. ".output.1.gain"
    t[#t + 1] = "input." .. i .. ".gain"; t[#t + 1] = "input." .. i .. ".mute"
  end
  t[#t + 1] = "output.1.gain"; t[#t + 1] = "output.1.mute"
  _G[name] = Mock.DefineComponent(name, t)
end
Mixer("RtaSel", 2 * NC)
Mixer("DetSel", NC)
local det = Mock.NewControl("DetBP.rms")
det.Values = {}
for i = 1, NDET do det.Values[i] = -70 end
Embedded["DetBP.rms"] = det
local disp = Mock.NewControl("RtaBP.rms")
disp.Values = {}
for i = 1, 31 do disp.Values[i] = -80 end
Embedded["RtaBP.rms"] = disp

-- push targets (named components with Script Access)
local dynNames = {"Copy"}
for b = 1, 4 do
  for _, k in ipairs({"Band Enable", "Listen", "Frequency", "Bandwidth", "Gain", "Threshold", "Ratio", "Range"}) do
    dynNames[#dynNames + 1] = k .. " " .. b
  end
end
MicEq = Mock.DefineComponent("Mic3 DynEQ", dynNames)
for b = 1, 4 do MicEq["Band Enable " .. b].Boolean = true; MicEq["Ratio " .. b].Value = 3 end
local lobby = {}
for b = 1, 8 do
  for _, k in ipairs({"frequency", "gain", "bandwidth", "bypass", "type"}) do lobby[#lobby + 1] = k .. "." .. b end
end
LobbyPeq = Mock.DefineComponent("Lobby PEQ", lobby)
Mock.DefineComponent("Some Gain", {"gain", "mute"})
Mock.strict = true

-- notch control defaults
for n = 1, NN do
  Controls["Frequency " .. n].Value = 1000
  Controls["Gain " .. n].Value = 0
  Controls["Bandwidth " .. n].Value = 0.1
end

Mock.LoadScript("../XFeedback.qplug")

local function Tick(k) for _ = 1, (k or 1) do Mock.Advance(0.1) end end
local function Flat() for i = 1, NDET do det.Values[i] = -70 end end
local function Peak(i, lvl) det.Values[i - 1] = lvl - 10; det.Values[i] = lvl; det.Values[i + 1] = lvl - 8 end
local function Active()
  local t = {}
  for n = 1, NN do if Controls["Gain " .. n].Value < -0.05 then t[#t + 1] = n end end
  return t
end

-- init
AssertEq(#Problems, 0, "no start-up problems: " .. table.concat(Problems, " | "))
AssertEq(FbPeq["type.1"].Value, 1, "PEQ bands set to parametric")
AssertEq(FbPeq["bypass.3"].Boolean, true, "unused notch bypassed")
AssertEq(FbPeq["gain.3"].Value, 0, "unused notch at 0 dB")
AssertEq(Controls["Gain Value 1"].Legend, "off", "empty notch readout")
Assert(Controls.Graph.Legend:find("FROZEN") ~= nil, "starts frozen")
AssertEq(HoldTicks, 6, "0.6 s at 10 Hz = 6 ticks")
AssertEq(#Controls.Target.Choices, 2, "two EQ targets found (own blocks and the gain block excluded)")
Assert(Targets["Mic3 DynEQ  (Dynamic EQ, 4)"] ~= nil, "Dynamic EQ recognised")
Assert(Targets["Lobby PEQ  (PEQ, 8)"] ~= nil, "PEQ recognised with 8 bands")

-- FindPeaks (pure)
local freqs = Det.Freqs
Assert(math.abs(freqs[137] - 1000) < 1e-6, "detector bin 137 = 1 kHz")
local lv = {}
for i = 1, NDET do lv[i] = -70 end
lv[136], lv[137], lv[138] = -35, -25, -33
local pk = FindPeaks(lv, freqs, 12, -60)
AssertEq(#pk, 1, "one narrow peak found")
Assert(pk[1].f > 1000 and pk[1].f < 1004, "peak refined just above 1 kHz (" .. pk[1].f .. ")")
for i = 1, NDET do lv[i] = -70 end
for i = 100, 118 do lv[i] = -55 end           -- broad 3/4-octave hump: music/voice, not feedback
lv[109] = -54
AssertEq(#FindPeaks(lv, freqs, 12, -60), 0, "broad hump is not feedback")
for i = 1, NDET do lv[i] = -95 end
lv[137] = -65
AssertEq(#FindPeaks(lv, freqs, 12, -60), 0, "peak below the floor ignored")

-- Evaluate OFF: nothing changes however long feedback rings
Flat(); Peak(137, -25)
Tick(30)
AssertEq(#Active(), 0, "frozen: no notch while Evaluate is off")

-- Evaluate ON: a notch after the detect time
Mock.Press(Controls.Evaluate, true)
Tick(5)
AssertEq(#Active(), 0, "not yet: 5 of 6 ticks")
Assert(Controls.Graph.Legend:find("EVALUATING") ~= nil, "graph says EVALUATING")
Tick(1)
AssertEq(#Active(), 1, "notch placed after 6 ticks")
local f1 = Controls["Frequency 1"].Value
Assert(f1 > 1000 and f1 < 1004, "notch 1 at the feedback frequency (" .. f1 .. ")")
AssertEq(Controls["Gain 1"].Value, -6, "first cut -6 dB")
AssertEq(Controls["Bandwidth 1"].Value, 0.1, "1/10 octave wide")
AssertEq(FbPeq["frequency.1"].Value, f1, "PEQ band 1 frequency")
AssertEq(FbPeq["gain.1"].Value, -6, "PEQ band 1 gain")
AssertEq(FbPeq["bypass.1"].Boolean, false, "PEQ band 1 active")
AssertEq(Controls["Gain Value 1"].Legend, "-6.0 dB", "readout")

-- still ringing: deepen 3 dB per hit after the 1 s settle + detect time, down to -18
Tick(16)
AssertEq(Controls["Gain 1"].Value, -9, "deepened to -9")
AssertEq(#Active(), 1, "same notch deepened, not a new one")
Tick(16 * 3)
AssertEq(Controls["Gain 1"].Value, -18, "deepened to max -18")
Tick(32)
AssertEq(Controls["Gain 1"].Value, -18, "stays at max depth")

-- feedback stops; a second frequency starts
Flat(); Peak(170, -30)           -- ~2.6 kHz
Tick(6)
AssertEq(#Active(), 2, "second notch")
Assert(Controls["Frequency 2"].Value > 2400 and Controls["Frequency 2"].Value < 2800, "notch 2 near 2.6 kHz")

-- Evaluate OFF again: notches stay exactly, even with feedback present
local keepF, keepG = Controls["Frequency 2"].Value, Controls["Gain 2"].Value
Mock.Press(Controls.Evaluate, false)
Flat(); Peak(80, -20)
Tick(40)
AssertEq(#Active(), 2, "frozen: no new notch")
AssertEq(Controls["Frequency 2"].Value, keepF, "frozen: frequency kept")
AssertEq(Controls["Gain 2"].Value, keepG, "frozen: depth kept")
Assert(Controls.Graph.Legend:find("FROZEN") ~= nil, "graph says FROZEN")

-- all notches used -> the shallowest is reused
for n = 1, NN do Controls["Gain " .. n].Value = -12; Controls["Frequency " .. n].Value = 200 * n; ApplyNotch(n) end
Controls["Gain 4"].Value = -6; ApplyNotch(4)
Mock.Press(Controls.Evaluate, true)
Flat(); Peak(200, -30)           -- ~6.2 kHz, far from all notches
Tick(6)
Assert(Controls["Frequency 4"].Value > 5800, "shallowest notch (4) reused for the new frequency")
AssertEq(Controls["Gain 4"].Value, -6, "reused notch starts at -6")
Mock.Press(Controls.Evaluate, false)

-- Bypass: all PEQ bands bypassed, notches kept
Mock.Press(Controls.Bypass, true)
AssertEq(FbPeq["bypass.1"].Boolean, true, "bypass: band 1 bypassed")
AssertEq(Controls["Gain 1"].Value, -12, "bypass keeps the notch settings")
Mock.Press(Controls.Bypass, false)
AssertEq(FbPeq["bypass.1"].Boolean, false, "un-bypass restores band 1")

-- Push (move) to the 4-band Dynamic EQ: deepest 4 of 6 go, 2 stay here
Controls["Gain 1"].Value = -24; ApplyNotch(1)
Controls.Target.String = "Mic3 DynEQ  (Dynamic EQ, 4)"
Mock.Press(Controls.Push, true)
AssertEq(MicEq["Frequency 1"].Value, 200, "deepest notch (N1, 200 Hz) into band 1")
AssertEq(MicEq["Gain 1"].Value, -18, "-24 dB clipped to the Dynamic EQ's -18")
AssertEq(MicEq["Ratio 1"].Value, 1, "dynamics neutral: ratio 1:1")
AssertEq(MicEq["Threshold 1"].Value, 20, "dynamics neutral: threshold max")
AssertEq(MicEq["Bandwidth 1"].Value, 0.1, "width carried")
AssertEq(MicEq["Band Enable 4"].Boolean, true, "4 bands written")
AssertEq(#Active(), 2, "move: 4 cleared here, 2 left")
Assert(Controls.Status.Legend:find("Pushed 4 to Mic3 DynEQ, 2 left here, 1 clipped") ~= nil,
  "status: " .. Controls.Status.Legend)

-- Push the remaining 2 to the 8-band PEQ: bands 3-8 bypassed (overwrite all)
Controls.Target.String = "Lobby PEQ  (PEQ, 8)"
Mock.Press(Controls.Push, true)
AssertEq(LobbyPeq["gain.1"].Value, -12, "PEQ band 1 = notch")
AssertEq(LobbyPeq["bypass.1"].Boolean, false, "PEQ band 1 active")
AssertEq(LobbyPeq["type.1"].Value, 1, "PEQ band 1 parametric")
AssertEq(LobbyPeq["bypass.3"].Boolean, true, "PEQ band 3 bypassed (overwrite all)")
AssertEq(LobbyPeq["gain.8"].Value, 0, "PEQ band 8 zeroed")
AssertEq(#Active(), 0, "all notches moved")

-- Push with nothing picked / Clear
Controls.Target.String = "nope"
Mock.Press(Controls.Push, true)
Assert(Controls.Status.Legend:find("Pick a target") ~= nil, "push without a target is refused")
SetNotch(2, 3000, -9, 0.1)
Mock.Press(Controls.Clear, true)
AssertEq(#Active(), 0, "Clear empties the notches")

for _, line in ipairs(Mock.printed) do
  Assert(not line:find("WARN") and not line:find("ERROR"), "no warnings: " .. line)
end
Mock.realprint(string.format("XFeedback: %d passed, %d failed", Mock.passes, Mock.failures))

-- the cached, hoisted notch curve equals PeakDb at every point
SetNotch(3, 1234, -11, 0.13)
local c = NotchCurve(3)
local maxErr = 0
for i = 1, NumPts do maxErr = math.max(maxErr, math.abs(c[i] - PeakDb(Freqs[i], 1234, -11, 0.13))) end
Assert(maxErr < 1e-9, "NotchCurve matches PeakDb (max err " .. maxErr .. ")")
Assert(math.abs(PeakDb(1234, 1234, -11, 0.13) + 11) < 1e-9, "peaking band reaches its gain at f0")
Mock.realprint(string.format("XFeedback (incl. curve check): %d passed, %d failed", Mock.passes, Mock.failures))
