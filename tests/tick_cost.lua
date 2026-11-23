-- Lua instruction count of one poll tick (detection + redraw), the work the Core's watchdog counts.
-- Worst case: 12 notches active, Evaluate on, RTA on at 1/12 octave. Run with run_test.py.
NN = 12
Properties = {
  ["Channels"] = {Value = 1}, ["Feedback Notches"] = {Value = NN}, ["Max Notch Depth (dB)"] = {Value = -18},
  ["Sensitivity"] = {Value = "Medium"}, ["Detect Time"] = {Value = "0.6 s"}, ["Detect Floor (dB)"] = {Value = -60},
  ["RTA Resolution"] = {Value = "1/12 Octave"}, ["RTA Scale"] = {Value = "-80 to 0 dB"},
  ["Graph Refresh"] = {Value = "10 Hz"}, ["Debug Print"] = {Value = false},
}
Crypto = {Base64Encode = function(s) return s end}
local det, disp = Mock.NewControl("DetBP.rms"), Mock.NewControl("RtaBP.rms")
det.Values, disp.Values = {}, {}
for i = 1, 241 do det.Values[i] = -50 - (i % 9) end
for i = 1, 121 do disp.Values[i] = -45 - (i % 6) end
det.Values[150] = -20                    -- one candidate being tracked
do
  local mt = getmetatable(Controls)
  local auto = mt.__index
  mt.__index = function(t, k)
    if k == "DetBP.rms" then return det end
    if k == "RtaBP.rms" then return disp end
    if type(k) == "string" and k:find("^%w+%.") then return nil end
    return auto(t, k)
  end
end
for n = 1, NN do
  Controls["Frequency " .. n].Value = 150 * 1.4 ^ n
  Controls["Gain " .. n].Value = -6 - n
  Controls["Bandwidth " .. n].Value = 0.1
end
Mock.LoadScript("../XFeedback.qplug")
Mock.Press(Controls.RTA, true)
Controls.Evaluate.Boolean = true
PollTimer.EventHandler()                 -- first tick builds the notch layer

local function Cost(label)
  local count = 0
  debug.sethook(function() count = count + 1 end, "", 1)
  PollTimer.EventHandler()
  debug.sethook()
  Mock.realprint(string.format("%s: %d Lua instructions", label, count))
end
Cost("Steady tick (evaluating, RTA on, 12 notches, notch layer cached)")
Dirty = true
Cost("Tick that rebuilds the notch layer")
NotchCurves = {}
Dirty = true
Cost("Cold rebuild (all 12 notch curves recomputed, e.g. after Clear/start-up)")
