-- rig
-- two 303s, an 808, a 909
-- on a grid
--
-- grid, bottom row (always):
--   1-4  the machine shown
--        (808, 909 again:
--        their other voices)
--   5-8  mutes
--   9-16 its eight patterns
--        (hold one, tap
--        another: copied)
-- above it: its steps
--   (a step held + a knob:
--   that step alone)
--
-- K2 play / stop
-- K3 the menu: bank, rec,
--   new notes, clear, undo,
--   length, swing, moves,
--   the song, tempo, level
--   (E2 a line, E3 changes
--   it; E3 twice to erase)
-- E1 walks the panel
-- E2 E3 the knobs lit
--   (drums: E2 the voice's level)
--
-- the song (menu > song page):
--   rows 1-4 the machines, a
--   bar a column (tap: heard
--   or not; cells held + a
--   pattern: they play it)
--   row 5 the bars: tap to
--   play from it; hold one +
--   tap another: the loop
--   row 7 the pages
--   a machine's key: back
--
-- arc, 16n, Midi Fighter Twister:
-- they follow the screen

engine.name = "Rig"

local model = include("lib/model")
local musicutil = require("musicutil")
local Splash = include("lib/splash")
local splash_t0 = nil      -- the opening plays until splash_t0 + Splash.DUR, or a key
local swallowed = {}       -- grid keys whose press skipped the opening: their release too

local function splashing()
  return splash_t0 ~= nil and util.time() < splash_t0 + Splash.DUR
end
local function skip_splash()
  if splashing() then splash_t0 = nil; return true end
  return false
end

local DATA = _path.data .. "rig/"
local MACHINES = model.MACHINES
local NP, NS = model.PATTERNS, model.STEPS

local g = grid.connect()

local pats = {}          -- pats[m][n]: machine m's pattern n
local cur = { 1, 1, 1, 1 }   -- the pattern each machine plays (and the grid shows)
local want = { 1, 1, 1, 1 }  -- the pattern asked for (from the next bar)
local on = { true, true, true, true }
local sel = 1            -- the machine on the grid and the screen
local drumPage = { 1, 1, 1, 1 }
local cursor = { 1, 1, 1, 1 }  -- the step of E1 on each machine's panel
local menu = false       -- K3: the menu on the screen
local playing = false
local pos = 0            -- the bar's step playing (straight), 0 stopped
local bank = { 1, 1, 1, 1 }  -- the bank each machine shows on the bottom row
local saveAt = nil       -- when to save the patterns (after an edit)
local note, noteAt = nil, 0  -- a word for the header, a moment
local frame = 0
-- the motion, below: a knob's value changed; play starts; play stops
local knobChanged, motionStart, motionStop

-- ------------------------------------------------------------------------
-- the engine

local function scale() return params:get("scale") end

local function send303Step(m, n, i)
  local note, acc, slide, rest = model.line303(pats[m][n][i], scale())
  engine.s303(m, n, i, note, acc, slide, rest)
end

local function sendDrumStep(m, n, i)
  engine.sdrum(m, n, i, model.bits(m, pats[m][n], i))
end

local function sendStep(m, n, i)
  if MACHINES[m].kind == "303" then send303Step(m, n, i) else sendDrumStep(m, n, i) end
end

-- a pattern's length and swing
local function sendMeta(m, n)
  local p = pats[m][n]
  engine.meta(m, n, p.len, p.shuffle and 1 or 0)
end

local function sendPattern(m, n)
  for i = 1, NS do sendStep(m, n, i) end
  sendMeta(m, n)
end

-- the engine starts with empty patterns of 16 steps that swing: only the
-- others are sent
local function sendAll()
  for m = 1, #MACHINES do
    for n = 1, NP do
      local p = pats[m][n]
      if model.hasContent(m, p) then sendPattern(m, n)
      elseif p.len ~= NS or not p.shuffle then sendMeta(m, n) end
    end
  end
end

-- the scale changed: the 303s' notes (a pattern of rests stays one)
local function send303s()
  for m = 1, 2 do
    for n = 1, NP do
      if model.hasContent(m, pats[m][n]) then
        for i = 1, NS do send303Step(m, n, i) end
      end
    end
  end
end

local function sendRoots()
  engine.root(1, params:get("root") + params:get("a_transpose"))
  engine.root(2, params:get("root") + params:get("b_transpose"))
end

local function edited()
  saveAt = util.time() + 2
end

local function start()
  motionStart()
  engine.play(1)
  playing = true
end

local function stop()
  engine.play(0)
  playing = false
  motionStop()
  for m = 1, #MACHINES do cur[m] = want[m] end
end

-- machine m plays pattern n from the next bar (at once when stopped)
local function ask(m, n)
  want[m] = n
  engine.pattern(m, n)
  if not playing then cur[m] = n end
end

local function setOn(m, v)
  on[m] = v
  engine.on(m, v and 1 or 0)
end

-- ------------------------------------------------------------------------
-- parameters

local KNOBS = {}  -- id -> how to show it

local function knob(m, id, sc, name, default, max)
  max = max or 1
  params:add_control(id, name, controlspec.new(0, max, "lin", 0, default, "", 0.01 / max))
  params:set_action(id, function(v)
    engine.knob(m, sc, v)
    knobChanged(id)
  end)
  KNOBS[id] = { max = max }
end

local function volume(m, id)
  params:add_control(id, "volume", controlspec.new(0, 2, "lin", 0, 1, "", 0.005))
  params:set_action(id, function(v)
    engine.amp(m, v)
    knobChanged(id)
  end)
  KNOBS[id] = { max = 2 }
end

local function add303(m, p, title, transpose)
  params:add_group(title, 9)
  params:add_number(p .. "transpose", "transpose", -12, 24, transpose)
  params:set_action(p .. "transpose", function() sendRoots() end)
  knob(m, p .. "cutoff", "cutoff", "cut off freq", 0.35)
  knob(m, p .. "resonance", "resonance", "resonance", 0.8)
  knob(m, p .. "env_mod", "envMod", "env mod", 0.6)
  knob(m, p .. "decay", "decay", "decay", 0.45)
  knob(m, p .. "accent", "accent", "accent", 0.7)
  knob(m, p .. "tuning", "tuning", "tuning", 0.5)
  params:add_option(p .. "waveform", "waveform", { "saw", "square" }, 1)
  params:set_action(p .. "waveform", function(v)
    engine.knob(m, "waveform", v - 1)
    knobChanged(p .. "waveform")
  end)
  volume(m, p .. "volume")
end

local function add808()
  local m = 3
  params:add_group("808", 27)
  -- light: IO808, a few % of CPU; circuit: TR808, the 808's own circuit, ten
  -- times that
  params:add_option("k8_model", "model", { "light", "circuit" }, 1)
  params:set_action("k8_model", function(v) engine.model808(v) end)
  knob(m, "k8_accent", "accent", "accent", 0.5)
  for _, t in ipairs({
    { "bd", { { "Level", "level", 0.8 }, { "Tone", "tone", 0.5 }, { "Decay", "decay", 0.5 } } },
    { "sd", { { "Level", "level", 0.8 }, { "Tone", "tone", 0.5 }, { "Snappy", "snappy", 0.5 } } },
    { "lt", { { "Level", "level", 0.8 }, { "Tuning", "tuning", 0.5 } } },
    { "mt", { { "Level", "level", 0.8 }, { "Tuning", "tuning", 0.5 } } },
    { "ht", { { "Level", "level", 0.8 }, { "Tuning", "tuning", 0.5 } } },
    { "rs", { { "Level", "level", 0.8 } } },
    { "cp", { { "Level", "level", 0.8 } } },
    { "cb", { { "Level", "level", 0.8 } } },
    { "cy", { { "Level", "level", 0.8 }, { "Tone", "tone", 0.5 }, { "Decay", "decay", 0.5 } } },
    { "oh", { { "Level", "level", 0.8 }, { "Decay", "decay", 0.5 } } },
    { "ch", { { "Level", "level", 0.8 } } },
  }) do
    for _, k in ipairs(t[2]) do
      knob(m, "k8_" .. t[1] .. k[1], t[1] .. k[1], t[1] .. " " .. k[2], k[3])
    end
  end
  for _, s in ipairs({ { "congas", { "lc", "mc", "hc" }, "toms are congas" }, { "claves", { "cl" }, "rim is claves" },
    { "maracas", { "ma" }, "clap is maracas" } }) do
    params:add_option("k8_" .. s[1], s[3], { "no", "yes" }, 1)
    params:set_action("k8_" .. s[1], function(v)
      for _, sw in ipairs(s[2]) do engine.knob(m, sw, v - 1) end
    end)
  end
  volume(m, "k8_volume")
end

local function add909()
  local m = 4
  params:add_group("909", 28)
  knob(m, "k9_accent", "accent", "accent", 0.7)
  for _, k in ipairs({
    { "bdTune", "bd tune", 0.5 }, { "bdAttack", "bd attack", 0.5 }, { "bdDecay", "bd decay", 0.5 },
    { "sdTune", "sd tune", 0.5 }, { "sdTone", "sd tone", 0.5 }, { "sdSnappy", "sd snappy", 0.5 },
    { "ltTune", "lt tune", 0.5 }, { "ltDecay", "lt decay", 0.5 },
    { "mtTune", "mt tune", 0.5 }, { "mtDecay", "mt decay", 0.5 },
    { "htTune", "ht tune", 0.5 }, { "htDecay", "ht decay", 0.5 },
    { "chDecay", "ch decay", 0.5 }, { "ohDecay", "oh decay", 0.5 },
    { "crTune", "cr tune", 0.5 }, { "rdTune", "rd tune", 0.5 },
  }) do
    knob(m, "k9_" .. k[1], k[1], k[2], k[3])
  end
  -- ER99's levels: 1 is ER-99's own
  for _, k in ipairs({ "bd", "sd", "lt", "mt", "ht", "rs", "cp", "hh", "cr", "rd" }) do
    knob(m, "k9_" .. k .. "Level", k .. "Level", k .. " level", 1, 2)
  end
  volume(m, "k9_volume")
end

local function add_params()
  params:add_separator("rig")
  params:add_option("scale", "scale", (function()
    local t = {}
    for i, s in ipairs(model.SCALES) do t[i] = s.name end
    return t
  end)(), 1)
  params:set_action("scale", function() send303s() end)
  params:add_number("root", "root", 24, 48, 36, function(p) return musicutil.note_num_to_name(p:get(), true) end)
  params:set_action("root", function() sendRoots() end)
  params:add_control("swing", "swing", controlspec.new(50, 75, "lin", 0, 50, "%", 0.5 / 25))
  params:set_action("swing", function(v) engine.swing(v / 100) end)
  params:add_control("level", "level", controlspec.new(0, 2, "lin", 0, 1, "", 0.005))
  params:set_action("level", function(v) engine.level(v) end)
  add303(1, "a_", "303 A", 0)
  add303(2, "b_", "303 B", 12)
  add808()
  add909()
end

-- the panels: every knob of a machine on the screen. E1 walks them, E2 and
-- E3 turn the two lit.
--   a 303: its eight knobs, two by two
--   a drum machine: a column per voice, its level first; E1 walks the
--   voice's knobs, E2 is always the voice's level, E3 the knob
-- A step of E1 is { E2's knob, E3's knob or nil }; a knob is { id, name }.
local PANELS = {}
for m, p in ipairs({ "a_", "b_" }) do
  local knobs = {
    { p .. "cutoff", "cutoff", "cut" }, { p .. "resonance", "reso", "res" },
    { p .. "env_mod", "env mod", "env" }, { p .. "decay", "decay", "dec" },
    { p .. "accent", "accent", "acc" }, { p .. "tuning", "tuning", "tun" },
    { p .. "waveform", "wave", "wav" }, { p .. "volume", "volume", "vol" },
  }
  local steps = {}
  for i = 1, #knobs, 2 do steps[#steps + 1] = { knobs[i], knobs[i + 1] } end
  PANELS[m] = { kind = "303", knobs = knobs, steps = steps }
end

-- a column: { label, level, knob, knob... }, each knob { id suffix, name }
local function drumPanel(prefix, columns)
  local cols, steps = {}, {}
  for c, col in ipairs(columns) do
    local knobs = {}
    for i = 2, #col do knobs[#knobs + 1] = { prefix .. col[i][1], col[i][2], col = c } end
    cols[c] = { label = col[1], knobs = knobs }
    if #knobs == 1 then
      steps[#steps + 1] = { knobs[1], nil }
    else
      for i = 2, #knobs do steps[#steps + 1] = { knobs[1], knobs[i] } end
    end
  end
  return { kind = "drums", cols = cols, steps = steps }
end

PANELS[3] = drumPanel("k8_", {
  { "bd", { "bdLevel", "bd level" }, { "bdTone", "bd tone" }, { "bdDecay", "bd decay" } },
  { "sd", { "sdLevel", "sd level" }, { "sdTone", "sd tone" }, { "sdSnappy", "snappy" } },
  { "lt", { "ltLevel", "lt level" }, { "ltTuning", "lt tuning" } },
  { "mt", { "mtLevel", "mt level" }, { "mtTuning", "mt tuning" } },
  { "ht", { "htLevel", "ht level" }, { "htTuning", "ht tuning" } },
  { "rs", { "rsLevel", "rs level" } },
  { "cp", { "cpLevel", "cp level" } },
  { "cb", { "cbLevel", "cb level" } },
  { "cy", { "cyLevel", "cy level" }, { "cyTone", "cy tone" }, { "cyDecay", "cy decay" } },
  { "oh", { "ohLevel", "oh level" }, { "ohDecay", "oh decay" } },
  { "ch", { "chLevel", "ch level" } },
  { "ac", { "volume", "volume" }, { "accent", "accent" } },
})
PANELS[4] = drumPanel("k9_", {
  { "bd", { "bdLevel", "bd level" }, { "bdTune", "bd tune" }, { "bdAttack", "attack" }, { "bdDecay", "bd decay" } },
  { "sd", { "sdLevel", "sd level" }, { "sdTune", "sd tune" }, { "sdTone", "sd tone" }, { "sdSnappy", "snappy" } },
  { "lt", { "ltLevel", "lt level" }, { "ltTune", "lt tune" }, { "ltDecay", "lt decay" } },
  { "mt", { "mtLevel", "mt level" }, { "mtTune", "mt tune" }, { "mtDecay", "mt decay" } },
  { "ht", { "htLevel", "ht level" }, { "htTune", "ht tune" }, { "htDecay", "ht decay" } },
  { "rs", { "rsLevel", "rs level" } },
  { "cp", { "cpLevel", "cp level" } },
  { "hh", { "hhLevel", "hh level" }, { "chDecay", "ch decay" }, { "ohDecay", "oh decay" } },
  { "cr", { "crLevel", "cr level" }, { "crTune", "cr tune" } },
  { "rd", { "rdLevel", "rd level" }, { "rdTune", "rd tune" } },
  { "ac", { "volume", "volume" }, { "accent", "accent" } },
})

-- the machine of each knob on a panel: the knobs that can move by themselves
local OWNER = {}
for m, pn in ipairs(PANELS) do
  if pn.kind == "303" then
    for _, kn in ipairs(pn.knobs) do OWNER[kn[1]] = m end
  else
    for _, col in ipairs(pn.cols) do
      for _, kn in ipairs(col.knobs) do OWNER[kn[1]] = m end
    end
  end
end

-- a knob's position 0..1
local function raw(id)
  if id:find("waveform") then return params:get(id) - 1 end
  return params:get_raw(id)
end

-- a knob set from 0..1, a waveform included
local function setRaw(id, v)
  v = util.clamp(v, 0, 1)
  if id:find("waveform") then params:set(id, v < 0.5 and 1 or 2) else params:set_raw(id, v) end
end

-- ------------------------------------------------------------------------
-- the knobs' motion, in each pattern
--
-- REC armed and playing, a knob turned is written into the pattern its
-- machine plays, only where the hand moves: the rest of the loop keeps what
-- it had. Six points a step; between two, a knob keeps its value. While the
-- hand moves a knob, the knob is the hand's.
--
-- A step held on the grid and a knob of the machine shown turned: that step
-- alone takes the value (a lock), and the knob is back to its own value
-- after it.
--
-- p.motion[id][slot] and p.locks[id][step], 0..1 as raw(). Played from
-- here, from the step the engine tells and the tempo, a little ahead: a
-- lock is there before its step sounds.
--
-- The engine tells the straight sixteenths since play started; each machine
-- is worked out from them as the engine does: its pattern's swing, and its
-- length from the bar line it started at. "A slot from play" counts 96 a
-- bar, the machine's own slots (swung or not).

local SPS = model.SLOTS_PER_STEP
local SLOTS = NS * SPS
-- played this far ahead of the step the engine told: the step is told up to
-- 10 ms late (the poll), the clock here wakes every 5 ms, and a knob takes
-- up to 18 ms to reach the server (measured in norns-js). 20 ms was seen to
-- land a lock just after its step.
local LEAD = 0.045
local TOUCH = 0.3   -- a knob is the hand's this long after it moved it

local rec = false
local recAt = -1         -- when the hand last wrote motion
local absStep = -1       -- the engine's step: straight sixteenths from play, -1 not yet
local stepAt = 0         -- when absStep last changed
local gslot = 0          -- the bar's straight slot last played (1..96), 0 stopped
local gdone = -1         -- the straight slot from play last played
local mpat = { 1, 1, 1, 1 }  -- the pattern each machine's motion plays
local pstart = { 0, 0, 0, 0 }  -- the bar (from play) it started at
local mdone = { -1, -1, -1, -1 }  -- each machine's slot from play last played
local pslot = { 0, 0, 0, 0 }  -- its pattern's slot last played (1..len * 6)
-- the bar the motion is in (a little ahead), when it began, and what each
-- machine played before it (shown until the bar line is reached)
local wrapBar, wrapAt = 0, 0
local prevPat, prevStart = { 1, 1, 1, 1 }, { 0, 0, 0, 0 }
local touchedAt = {}     -- [id] when the hand last moved it
local lastRaw = {}       -- [id] its value before this change
local locked = {}        -- [id] its own value, while a lock holds it
local recLast = {}       -- [id] the hand's last point: { p, s, t }
local heldSteps = {}     -- the keys held above the bottom row: [x + 16y] = { x, m, used }
local lockFrom = {}      -- [id] its value before a lock was set by hand
local replaying = false  -- a knob set from here, not by the hand

-- the song (further down): its bars, and where it plays
local song = model.emptySong()
local songMode = false   -- the song chooses each bar's patterns
local songView = false   -- the grid and the screen show the song
local bar = 1            -- the song's bar playing
local covers = {}        -- [id][bar]: the song moves the knob in that bar
local songWrap, songPrepare, songSet, songStopped

-- the straight slot from play at time t (a float), nil before the first
-- step is told; not more than two steps past it
local function gslotAt(t)
  if absStep < 0 then return nil end
  local f = util.clamp((t - stepAt) * clock.get_tempo() / 15, 0, 2 - 1e-6)
  return (absStep + f) * SPS
end

-- machine m's slot from play at straight slot G, playing pattern n: with
-- the swing if n follows it (the engine's own reckoning)
local function machineSlot(m, n, G)
  local b = math.floor(G / SLOTS)
  local u = (G - b * SLOTS) / SPS
  if pats[m][n].shuffle then
    local a = params:get("swing") / 50
    local pair = math.floor(u / 2)
    local w = u - pair * 2
    u = pair * 2 + (w < a and w / a or 1 + (w - a) / (2 - a))
  end
  return b * SLOTS + math.floor(u * SPS)
end

-- the slot of pattern n (1..len * 6) that machine slot s is, the pattern
-- started at bar `from`
local function patSlot(m, n, from, s)
  local len = pats[m][n].len
  local b, w = s // SLOTS, s % SLOTS
  local k = (b - from) * NS + w // SPS
  return (k % len) * SPS + w % SPS + 1
end

-- the step machine m plays now (1..len), 0 stopped
local function stepOf(m)
  if not playing then return 0 end
  local G = gslotAt(util.time())
  if not G then return 0 end
  local n, from = mpat[m], pstart[m]
  if math.floor(G / SLOTS) < wrapBar then n, from = prevPat[m], prevStart[m] end
  return (patSlot(m, n, from, machineSlot(m, n, G)) - 1) // SPS + 1
end

local function put(id, v)
  replaying = true
  setRaw(id, v)
  replaying = false
end

local function touched(id)
  return touchedAt[id] ~= nil and util.time() - touchedAt[id] < TOUCH
end

local function unlockAll()
  for id, v in pairs(locked) do
    locked[id] = nil
    put(id, v)
  end
end

local function lane(t, id)
  local l = t[id]
  if not l then
    l = {}
    t[id] = l
  end
  return l
end

-- does the knob move in pattern p (or in the song, this bar)
local function moves(p, id)
  return (p.motion and p.motion[id] and next(p.motion[id]) ~= nil)
    or (p.locks and p.locks[id] and next(p.locks[id]) ~= nil)
    or (songMode and covers[id] ~= nil and covers[id][bar] == true)
end

-- machine m's motion at slot s
local function playSlot(m, s)
  local p = pats[m][mpat[m]]
  if s % SPS == 1 then
    local st = (s - 1) // SPS + 1
    local lk = p.locks
    for id, v in pairs(locked) do
      if OWNER[id] == m and not (lk and lk[id] and lk[id][st]) then
        locked[id] = nil
        put(id, v)
      end
    end
    if lk then
      for id, l in pairs(lk) do
        local v = l[st]
        if v and OWNER[id] == m and not touched(id) then
          if locked[id] == nil then locked[id] = raw(id) end
          put(id, v)
        end
      end
    end
  end
  -- the song's moves cover the pattern's, in a bar where they are
  local sm = songMode and song.motion
  if p.motion then
    for id, l in pairs(p.motion) do
      local v = l[s]
      if v and OWNER[id] == m and not touched(id) and not (sm and covers[id] and covers[id][bar]) then
        -- under a lock, it is the knob's own value that moves
        if locked[id] ~= nil then locked[id] = v else put(id, v) end
      end
    end
  end
end

-- the song's motion at the bar's straight slot s
local function playSong(s)
  local sm = songMode and song.motion
  if not sm then return end
  local at = (bar - 1) * SLOTS + s
  for id, l in pairs(sm) do
    local v = l[at]
    if v and not touched(id) then
      if locked[id] ~= nil then locked[id] = v else put(id, v) end
    end
  end
end

-- machine m's motion up to its slot s from play
local function playTo(m, s)
  local from = math.max(mdone[m] + 1, s - 2 * SLOTS)
  for i = from, s do
    pslot[m] = patSlot(m, mpat[m], pstart[m], i)
    playSlot(m, pslot[m])
  end
  if s > mdone[m] then mdone[m] = s end
end

-- the song's motion up to straight slot g from play
local function songTo(g)
  for i = math.max(gdone + 1, g - 2 * SLOTS), g do playSong(i % SLOTS + 1) end
  if g > gdone then gdone = g end
end

-- a bar line (bar b from play): the patterns asked for start, from their
-- first step if they are other ones
local function wrap(b)
  if songMode then songWrap() end
  for m = 1, #MACHINES do
    prevPat[m], prevStart[m] = mpat[m], pstart[m]
    if want[m] ~= mpat[m] then
      mpat[m] = want[m]
      pstart[m] = b
    end
  end
  wrapBar, wrapAt = b, util.time() + LEAD
end

-- the slots from the last played to the ones now (a little ahead)
local function motionAdvance()
  if not playing or gslot == 0 then return end
  local G = gslotAt(util.time() + LEAD)
  if not G then return end
  local g = math.floor(G)
  -- not moved, or seen behind (the step told late)
  if g <= gdone then return end
  -- the bars ended on the way: their last slots, then the bar line
  for b = gdone // SLOTS + 1, g // SLOTS do
    for m = 1, #MACHINES do playTo(m, b * SLOTS - 1) end
    songTo(b * SLOTS - 1)
    wrap(b)
  end
  for m = 1, #MACHINES do playTo(m, machineSlot(m, mpat[m], G)) end
  songTo(g)
  gslot = g % SLOTS + 1
  -- the song's next bar, sent to the engine once this one has begun
  if songMode then songPrepare() end
end

motionStart = function()
  if songMode then
    bar = util.clamp(bar, 1, #song.bars)
    songSet(bar)
  end
  for m = 1, #MACHINES do
    mpat[m], pstart[m], mdone[m] = want[m], 0, 0
    prevPat[m], prevStart[m] = want[m], 0
    pslot[m] = 1
    playSlot(m, 1)
  end
  playSong(1)
  gdone, gslot = 0, 1
  wrapBar, wrapAt = 0, util.time()
  -- the rest from when the engine tells its first step, not from now: it
  -- starts a little later
  absStep, pos = -1, 0
end

motionStop = function()
  gslot, gdone = 0, -1
  absStep, pos = -1, 0
  recLast = {}
  unlockAll()
  if songMode then songStopped() end
end

knobChanged = function(id)
  local before = lastRaw[id]
  lastRaw[id] = raw(id)
  local m = OWNER[id]
  if replaying or not m then return end
  local now = util.time()
  touchedAt[id] = now
  -- the hand takes a knob a lock holds
  if locked[id] ~= nil then
    before = locked[id]
    locked[id] = nil
  end
  if m == sel and next(heldSteps) then
    -- steps held: they take the value
    if lockFrom[id] == nil then lockFrom[id] = before end
    local p = pats[sel][cur[sel]]
    p.locks = p.locks or {}
    local l = lane(p.locks, id)
    for _, hs in pairs(heldSteps) do
      if hs.m == sel then
        hs.used = true
        l[hs.x] = lastRaw[id]
      end
    end
    edited()
  elseif rec and playing and gslot > 0 and songMode then
    -- the song's long moves: slots from the song's start
    song.motion = song.motion or {}
    local l = lane(song.motion, id)
    local s = (bar - 1) * SLOTS + gslot
    local r = recLast[id]
    if r and r.p == l and now - r.t < TOUCH and s > r.s and s - r.s < SLOTS / 2 then
      for k = r.s + 1, s - 1 do l[k] = nil end
    end
    l[s] = lastRaw[id]
    covers[id] = covers[id] or {}
    covers[id][bar] = true
    recLast[id] = { p = l, s = s, t = now }
    recAt = now
    edited()
  elseif rec and playing and gslot > 0 then
    local p = pats[m][mpat[m]]
    p.motion = p.motion or {}
    local l = lane(p.motion, id)
    -- its loop: the pattern's length
    local n, s = p.len * SPS, pslot[m]
    -- the hand still on it: what was between its points goes
    local r = recLast[id]
    if r and r.p == p and now - r.t < TOUCH then
      local d = (s - r.s) % n
      if d < n / 2 then
        for k = 1, d - 1 do l[(r.s + k - 1) % n + 1] = nil end
      end
    end
    l[s] = lastRaw[id]
    recLast[id] = { p = p, s = s, t = now }
    recAt = now
    edited()
  end
end

-- the steps let go: the knobs locked by hand are back to their own value
local function stepsReleased()
  for id, v in pairs(lockFrom) do
    if locked[id] ~= nil then locked[id] = v else put(id, v) end
  end
  lockFrom = {}
end

-- ------------------------------------------------------------------------
-- the song
--
-- A list of bars; each says, for each machine, its pattern and whether it
-- is heard. In song mode the engine is told the next bar's once this one
-- has begun (it takes them at the bar, to the sample). Tapping a bar on the
-- song's page plays the song from it; a pattern key, rec off, leaves it.
-- With rec on, pattern keys, mutes and knobs are written into it, and the
-- song grows past its end.

local cue = nil          -- a bar tapped: the song goes there next
local preparedBar = nil  -- the next bar, as the engine was told
local grown = nil        -- a bar added ahead while recording, not reached yet
local page = 1           -- the song's page shown (16 bars a page)
local follow = true      -- the page follows the bar playing

local function coversRebuild()
  covers = {}
  for id, l in pairs(song.motion or {}) do
    covers[id] = {}
    for s in pairs(l) do covers[id][(s - 1) // SLOTS + 1] = true end
  end
end

-- the bar after b
local function nextOf(b)
  local n = #song.bars
  if song.loop and b == song.loop[2] then return song.loop[1] end
  if b < n then return b + 1 end
  if rec and n < model.MAXBARS then return n + 1 end
  return song.loop and song.loop[1] or 1
end

-- the bar after this one, made if the song grows into it
local function nextReady()
  local nb = cue or nextOf(bar)
  if nb > #song.bars then
    song.bars[nb] = model.copyBar(song.bars[#song.bars])
    grown = nb
  end
  return nb
end

-- a bar grown ahead and not reached: it goes
local function dropGrown()
  if grown and grown == #song.bars and bar < grown then song.bars[grown] = nil end
  grown = nil
end

-- the engine is told the next bar: its patterns and who is heard
songPrepare = function(force)
  if not (songMode and playing) or (preparedBar and not force) then return end
  -- not before this bar has begun: the engine would take it for this one
  if gslot <= 2 * SPS then return end
  local g0 = grown
  local nb = nextReady()
  if g0 and g0 ~= nb and g0 == #song.bars and bar < g0 then
    song.bars[g0] = nil
    grown = nil
  end
  preparedBar = nb
  local st = song.bars[nb]
  for m = 1, #MACHINES do
    want[m] = st.p[m]
    engine.pattern(m, st.p[m])
    engine.onbar(m, st.on[m] and 1 or 0, 0)
  end
end

-- a bar line: the song is at its next bar
songWrap = function()
  local nb = preparedBar or nextReady()
  bar = util.clamp(nb, 1, #song.bars)
  cue, preparedBar = nil, nil
  if grown == bar then grown = nil end
  for m = 1, #MACHINES do want[m] = song.bars[bar].p[m] end
end

-- the engine is set to bar b at once (stopped: play starts there)
songSet = function(b)
  local st = song.bars[b]
  if not st then return end
  for m = 1, #MACHINES do
    want[m] = st.p[m]
    engine.pattern(m, st.p[m])
    if not playing then cur[m] = st.p[m] end
    engine.onbar(m, st.on[m] and 1 or 0, 1)
  end
end

-- stopped: play goes on from the bar it stopped in
songStopped = function()
  dropGrown()
  cue, preparedBar = nil, nil
  bar = util.clamp(bar, 1, math.max(1, #song.bars))
  if song.bars[bar] then
    for m = 1, #MACHINES do
      want[m] = song.bars[bar].p[m]
      engine.pattern(m, want[m])
    end
  end
end

-- out of the song: each machine goes on with what it plays, and a machine
-- the song had silent is muted
local function songExit()
  if not songMode then return end
  songMode = false
  dropGrown()
  cue, preparedBar = nil, nil
  local st = song.bars[bar]
  for m = 1, #MACHINES do
    if st and not st.on[m] and on[m] then setOn(m, false) end
    want[m] = playing and mpat[m] or cur[m]
    engine.pattern(m, want[m])
    engine.onbar(m, 1, 1)
  end
end

-- the song from bar b: at once when stopped, from the next bar when playing.
-- An empty song starts with what plays now, its mutes included.
local function songEnter(b)
  if #song.bars == 0 then
    if b ~= 1 then return end
    song.bars[1] = { p = { table.unpack(want) }, on = { table.unpack(on) } }
    for m = 1, #MACHINES do
      if not on[m] then
        engine.onbar(m, 0, 1)
        setOn(m, true)
      end
    end
    edited()
  elseif b > #song.bars then
    return
  end
  follow = true
  songMode = true
  if playing then
    cue = b
    preparedBar = nil
    songPrepare(true)
  else
    bar = b
    start()
  end
end

-- the song reaches bar b: the new bars are the last one again
local function extendTo(b)
  b = math.min(b, model.MAXBARS)
  local bars = song.bars
  while #bars < b do
    local last = bars[#bars]
    bars[#bars + 1] = last and model.copyBar(last)
      or { p = { table.unpack(want) }, on = { true, true, true, true } }
  end
end

-- machine m's pattern ("p") or on ("on") from bar b, until it was changed
local function writeRun(m, field, b, v)
  local bars = song.bars
  if not bars[b] then return end
  local old = bars[b][field][m]
  while bars[b] and bars[b][field][m] == old do
    bars[b][field][m] = v
    b = b + 1
  end
end

-- after an edit: the bar playing heard as it is now, the next bar told again
local function songEdited(b, m)
  if songMode and playing and b == bar and m then
    engine.onbar(m, song.bars[bar].on[m] and 1 or 0, 1)
  end
  if songMode and playing then
    preparedBar = nil
    songPrepare(true)
  elseif songMode and not playing and song.bars[bar] then
    songSet(bar)
  end
  edited()
end

-- the bars moved: f(old) gives where each goes (nil: deleted; a second
-- value: a copy too); the song's moves, the loop and the bar playing follow
local function songRemap(newBars, f)
  if song.motion then
    local nm = {}
    for id, l in pairs(song.motion) do
      local nl = {}
      for s, v in pairs(l) do
        local b, r = (s - 1) // SLOTS + 1, (s - 1) % SLOTS + 1
        local a, c = f(b)
        if a then nl[(a - 1) * SLOTS + r] = v end
        if c then nl[(c - 1) * SLOTS + r] = v end
      end
      if next(nl) then nm[id] = nl end
    end
    song.motion = next(nm) and nm or nil
  end
  if song.loop then
    local a, b = f(song.loop[1]), f(song.loop[2])
    song.loop = (a and b) and { a, b } or nil
  end
  -- the bar playing, or the first one left after it
  local old = bar
  song.bars = newBars
  local nb
  for b = old, old + model.MAXBARS do
    if b > model.MAXBARS * 2 then break end
    local a = f(b)
    if a then nb = a break end
  end
  bar = util.clamp(nb or 1, 1, math.max(1, #newBars))
  cue, grown = nil, nil
  coversRebuild()
  if #newBars == 0 then songExit() end
  songEdited()
end

-- bars a..b deleted
local function deleteBars(a, b)
  local map, nb = {}, {}
  for i, st in ipairs(song.bars) do
    if i < a or i > b then
      nb[#nb + 1] = st
      map[i] = #nb
    end
  end
  songRemap(nb, function(i) return map[i] end)
end

-- bars a..b copied in after b
local function duplicateBars(a, b)
  local n = b - a + 1
  if #song.bars + n > model.MAXBARS then return end
  local map, dup, nb = {}, {}, {}
  for i, st in ipairs(song.bars) do
    nb[#nb + 1] = st
    map[i] = #nb
    if i == b then
      for j = a, b do
        nb[#nb + 1] = model.copyBar(song.bars[j])
        dup[j] = #nb
      end
    end
  end
  songRemap(nb, function(i) return map[i], dup[i] end)
end

local function setLoop(a, b)
  if a > b then a, b = b, a end
  if song.loop and song.loop[1] == a and song.loop[2] == b then song.loop = nil
  else song.loop = { a, b } end
  songEdited()
end

local function clearSong()
  songExit()
  song = model.emptySong()
  bar, cue, grown, preparedBar = 1, nil, nil, nil
  covers = {}
  edited()
end

-- is machine m heard (its mute, and the song's bar)
local function heard(m)
  local st = songMode and song.bars[bar]
  return on[m] and (not st or st.on[m])
end

-- ------------------------------------------------------------------------
-- the grid
--
-- The bottom row is the same everywhere: 1-4 the machines, 5-8 the mutes,
-- 9-16 the eight patterns of the machine shown, in its bank. Above it, the
-- steps of the machine shown, or the song.

local function blink(rate) return math.floor(frame * rate / 30) % 2 == 0 end

local function say(t) note, noteAt = t, util.time() end

-- one step of undo: a pattern as it was before new notes, clear, a copy over
-- it, or its moves erased
local undo = nil  -- { m, n, p, what }
local function keepUndo(m, n, what)
  undo = { m = m, n = n, p = model.copy(pats[m][n]), what = what }
end

-- the song's page: keys held
local heldCells = {}   -- rows 1-4: [x + 16y] = { x, m, b, used, t }
local heldBars = {}    -- row 5: [x] = { b, used, t }

-- the key held first: a cell of row m (any row if nil), or a bar
local function firstHeld(t, m)
  local f
  for _, h in pairs(t) do
    if (not m or h.m == m) and (not f or h.t < f.t) then f = h end
  end
  return f
end

-- a pattern key held (to copy from): { m, n, x, used }
local heldPat = nil

-- the pattern under bottom key x (9-16), machine m: in the bank it shows
local function patOfKey(m, x) return (bank[m] - 1) * model.BANK + x - 8 end

-- a pattern's key: playing, asked for (blinking), with notes, empty
local function patLit(m, n)
  if n == cur[m] then return 15 end
  if n == want[m] then return blink(4) and 15 or 3 end
  if model.hasContent(m, pats[m][n]) then return 6 end
  return 2
end

local function drawBottom()
  local y = 8
  for m = 1, 4 do
    local lit = m == sel and 15 or 4
    if songView then lit = m == sel and 8 or 4 end
    -- the drum machine shown, its other voices: its key blinks
    if m == sel and drumPage[m] == 2 and not songView then lit = blink(2) and 15 or 7 end
    -- a machine's key flickers when it plays a note on this step
    if m ~= sel and playing and heard(m) then
      local i = stepOf(m)
      if i > 0 and model.hits(m, pats[m][cur[m]], i) then lit = 9 end
    end
    g:led(m, y, lit)
    g:led(m + 4, y, heard(m) and 10 or 2)
  end
  -- the patterns of the machine shown; cells held on the song's page: the
  -- first one's pattern lit
  local hc = songView and firstHeld(heldCells)
  local st = hc and song.bars[hc.b]
  local cn = hc and (st and st.p[hc.m] or want[hc.m])
  for x = 9, 16 do
    local n = patOfKey(sel, x)
    local l
    if hc then
      l = n == cn and 15 or (model.hasContent(sel, pats[sel][n]) and 6 or 2)
    else
      l = patLit(sel, n)
    end
    if heldPat and heldPat.m == sel and heldPat.n == n then l = blink(4) and 15 or 8 end
    g:led(x, y, l)
  end
end

-- the song's page: rows 1-4 the machines (lit: heard, brighter for a later
-- bank), row 5 the bars, row 7 the pages
local PATLIT = { 4, 7, 10, 13 }
local function drawSong()
  local here = songMode and playing and bar
  if follow and here then page = (here - 1) // 16 + 1 end
  local p0 = (page - 1) * 16
  for x = 1, 16 do
    local b = p0 + x
    local st = song.bars[b]
    for m = 1, 4 do
      local l = 0
      if st and st.on[m] then l = PATLIT[model.bankOf(st.p[m])] or 8 end
      if st and b == here then l = st.on[m] and 15 or 3 end
      g:led(x, m, l)
    end
    local l = st and 4 or 0
    if st and song.loop and b >= song.loop[1] and b <= song.loop[2] then l = 8 end
    if b == cue then l = blink(4) and 15 or 4
    elseif b == here then l = 15 end
    g:led(x, 5, l)
  end
  for x = 1, 16 do
    local l = (x - 1) * 16 < #song.bars and 4 or 0
    if x == page then l = 12
    elseif here and (here - 1) // 16 + 1 == x then l = blink(2) and 10 or 4 end
    g:led(x, 7, l)
  end
  for _, h in pairs(heldCells) do g:led(h.x, h.m, 15) end
  for x in pairs(heldBars) do g:led(x, 5, 15) end
end

-- a step past the pattern's length is not played: dim
local function dim(l, out) return (out and l > 0) and math.max(1, l // 4) or l end

local function draw303()
  local p = pats[sel][cur[sel]]
  local at = stepOf(sel)
  for i = 1, NS do
    local s = p[i]
    local out = i > p.len
    local bg = i == at and 3 or 0
    g:led(i, 1, dim(s.acc and 10 or bg, out))
    g:led(i, 2, dim(s.slide and 10 or bg, out))
    for d = 1, 5 do
      local y = 8 - d
      local lit = bg
      if s.deg == d then lit = s.up and 15 or 8 end
      g:led(i, y, dim(lit, out))
    end
  end
end

local function drawDrums()
  local p = pats[sel][cur[sel]]
  local rows = MACHINES[sel].pages[drumPage[sel]]
  local at = stepOf(sel)
  for i = 1, NS do
    local here = i == at
    local out = i > p.len
    local bg = here and 3 or 0
    for r = 1, 6 do
      local v = rows[r]
      g:led(i, r, dim((v and p[v][i]) and (here and 15 or 10) or bg, out))
    end
    g:led(i, 7, dim(p.acc[i] and (here and 15 or 10) or bg, out))
  end
end

local function gridRedraw()
  g:all(0)
  if splashing() then
    -- the opening: a playhead's soft trail over the steps, the bottom row
    -- lighting up key by key, all fading out
    local t = util.time() - splash_t0
    local fade = util.clamp(Splash.DUR - t, 0, 1)
    local head = (t / 0.07) % 16
    for x = 1, 16 do
      local trail = math.exp(-((head - (x - 1)) % 16) / 2.5)
      for y = 1, 7 do
        local w = 0.5 + 0.5 * math.sin(x * 0.9 + y * 1.3 + t * 2)
        g:led(x, y, math.floor((1 + 5 * trail) * w * fade + 0.5))
      end
      if t > 0.3 + x * 0.06 then
        g:led(x, 8, math.floor((x <= 4 and 6 or (x <= 8 and 4 or 3)) * fade + 0.5))
      end
    end
    g:refresh()
    return
  end
  if songView then drawSong()
  elseif MACHINES[sel].kind == "303" then draw303()
  else drawDrums() end
  drawBottom()
  g:refresh()
end

-- a step's note on the 303 page: the note, then an octave up, then a rest
local function tapNote(s, d)
  if s.deg == d then
    if not s.up then s.up = true else s.deg, s.up = 0, false end
  else
    s.deg, s.up = d, false
  end
end

local function editKey(x, y)
  local n = cur[sel]
  local p = pats[sel][n]
  if MACHINES[sel].kind == "303" then
    local s = p[x]
    if y == 1 then s.acc = not s.acc
    elseif y == 2 then s.slide = not s.slide
    else tapNote(s, 8 - y) end
  else
    if y == 7 then p.acc[x] = not p.acc[x]
    else
      local v = MACHINES[sel].pages[drumPage[sel]][y]
      if not v then return end
      p[v][x] = not p[v][x]
    end
  end
  sendStep(sel, n, x)
  edited()
end

-- a pattern key in song mode, let go: rec on, written from the next bar
-- (the bar to play, stopped); rec off, out of the song
local function songPatternKey(m, n)
  if rec then
    writeRun(m, "p", playing and nextReady() or bar, n)
    songEdited()
  else
    songExit()
    ask(m, n)
  end
end

-- a mute key in song mode with rec on: heard at once, written from the
-- nearest bar line
local function songMute(m)
  local v = not heard(m)
  local b = bar
  if playing and gslot > SLOTS / 2 then b = nextReady() end
  if not on[m] then setOn(m, true) end
  writeRun(m, "on", b, v)
  engine.onbar(m, v and 1 or 0, 1)
  songEdited()
end

-- a pattern key (9-16): the machine shown plays it from the next bar (at
-- once when stopped; in song mode when let go). One held and another
-- tapped: copied there. On the song's page, cells held: they play it.
local function patternKey(x, z)
  local m = sel
  local n = patOfKey(m, x)
  if z == 0 then
    if heldPat and heldPat.x == x then
      local h = heldPat
      heldPat = nil
      if songMode and not h.used then songPatternKey(h.m, h.n) end
    end
    return
  end
  if songView and next(heldCells) then
    for _, h in pairs(heldCells) do
      extendTo(h.b)
      song.bars[h.b].p[h.m] = n
      song.bars[h.b].on[h.m] = true
      h.used = true
    end
    songEdited()
    return
  end
  if heldPat and heldPat.m == m and heldPat.n ~= n then
    keepUndo(m, n, "copy")
    pats[m][n] = model.copy(pats[m][heldPat.n])
    sendPattern(m, n)
    heldPat.used = true
    say(MACHINES[m].name .. "  " .. model.name(heldPat.n) .. " > " .. model.name(n))
    edited()
  elseif not heldPat then
    heldPat = { m = m, n = n, x = x, used = false }
    if not songMode then ask(m, n) end
  end
end

local function bottomKey(x, z)
  if x >= 9 then
    patternKey(x, z)
    return
  end
  if z == 0 then return end
  if x <= 4 then
    -- a machine: shown; the song's page closes; a drum machine's key again:
    -- its other voices
    if songView then
      songView = false
      heldCells, heldBars = {}, {}
    elseif sel == x and MACHINES[x].kind == "drums" then
      drumPage[x] = 3 - drumPage[x]
    end
    sel = x
  elseif songMode and rec and song.bars[bar] then
    songMute(x - 4)
  else
    setOn(x - 4, not on[x - 4])
  end
end

-- the song's page, above the bottom row
local function songKey(x, y, z)
  local b = (page - 1) * 16 + x
  if y <= 4 then
    local k = x + 16 * y
    if z == 1 then
      -- the first cell held: the bottom row shows its machine's patterns, in
      -- the bank of the cell's
      if not next(heldCells) then
        local st = song.bars[b]
        sel = y
        bank[y] = model.bankOf(st and st.p[y] or want[y])
      end
      -- a cell of the row already held: this one takes its pattern
      local src = firstHeld(heldCells, y)
      heldCells[k] = { x = x, m = y, b = b, used = false, t = util.time() }
      local s = src and song.bars[src.b]
      if s then
        extendTo(b)
        song.bars[b].p[y], song.bars[b].on[y] = s.p[y], s.on[y]
        src.used, heldCells[k].used = true, true
        songEdited(b, y)
      end
    else
      local h = heldCells[k]
      heldCells[k] = nil
      if h and not h.used then
        -- tapped: heard or silent; past the end, the song reaches it
        if b <= #song.bars then
          song.bars[b].on[y] = not song.bars[b].on[y]
        else
          extendTo(b)
          song.bars[b].on[y] = true
        end
        songEdited(b, y)
      end
    end
  elseif y == 5 then
    if z == 1 then
      local first = firstHeld(heldBars)
      heldBars[x] = { b = b, used = false, t = util.time() }
      -- a bar held and another tapped: the loop between them
      if first then
        first.used, heldBars[x].used = true, true
        if first.b <= #song.bars and b <= #song.bars then setLoop(first.b, b) end
      end
    else
      local h = heldBars[x]
      heldBars[x] = nil
      if h and not h.used then songEnter(h.b) end
    end
  elseif y == 7 and z == 1 then
    page = x
    follow = false
  end
end

-- a step's key acts when let go, unless a knob was turned while it was held
-- (a lock)
g.key = function(x, y, z)
  -- a press that skips the opening does nothing else, nor its release (a
  -- step or a pattern key acts when let go)
  local sk = x + 16 * y
  if z == 1 and skip_splash() then swallowed[sk] = true; return end
  if z == 0 and swallowed[sk] then swallowed[sk] = nil; return end
  if y == 8 then
    bottomKey(x, z)
    return
  end
  if songView then
    songKey(x, y, z)
    return
  end
  local k = x + 16 * y
  if z == 1 then
    heldSteps[k] = { x = x, m = sel, used = false }
  else
    local hs = heldSteps[k]
    heldSteps[k] = nil
    if hs and not hs.used and hs.m == sel then editKey(x, y) end
    if next(heldSteps) == nil then stepsReleased() end
  end
end

-- ------------------------------------------------------------------------
-- the menu (K3): what is not played, in words. E2 picks a line, E3 changes
-- it. A line that does something does it when E3 is turned; one that loses
-- something asks for a second turn.

local menuAt = 1      -- the line lit
local armed = nil     -- a line waiting for its second turn: { label, at }
local turnAt = -1     -- E3's last click on a line that acts
local ARMED = 4       -- the second turn, within this long (s)

local function onOff(v) return v and "on" or "off" end

local function setRec(v)
  if v == rec then return end
  rec = v
  recLast = {}
  -- rec decides whether the song grows past its end
  if songMode and playing then
    preparedBar = nil
    songPrepare(true)
  end
end

-- new notes (random) or none, in the pattern shown: its moves, length and
-- swing stay
local function renew(random)
  local m, n = sel, cur[sel]
  local p = pats[m][n]
  keepUndo(m, n, random and "notes" or "clear")
  local np = random and model.random(m) or model.empty(m)
  np.motion, np.locks, np.len, np.shuffle = p.motion, p.locks, p.len, p.shuffle
  pats[m][n] = np
  sendPattern(m, n)
  say(MACHINES[m].name .. "  " .. model.name(n) .. (random and " new notes" or " cleared"))
  edited()
end

local function doUndo()
  local u = undo
  if not u then return end
  undo = nil
  pats[u.m][u.n] = u.p
  sendPattern(u.m, u.n)
  say(MACHINES[u.m].name .. " " .. model.name(u.n) .. " back")
  edited()
end

-- the moves of the two knobs lit ("lit") or of all: in the song in song
-- mode, else in the pattern shown (its locks too)
local function eraseMoves(which)
  local ids
  if which == "lit" then
    ids = {}
    local step = PANELS[sel].steps[cursor[sel]]
    for k = 1, 2 do
      if step[k] then ids[step[k][1]] = true end
    end
  end
  local function strip(t)
    if not t then return nil end
    for id in pairs(t) do
      if not ids or ids[id] then t[id] = nil end
    end
    return next(t) and t or nil
  end
  if songMode then
    song.motion = strip(song.motion)
    coversRebuild()
  else
    local m, n = sel, cur[sel]
    keepUndo(m, n, "moves")
    local p = pats[m][n]
    p.motion, p.locks = strip(p.motion), strip(p.locks)
  end
  say("moves erased")
  edited()
end

local function loopText()
  return song.loop and (song.loop[1] .. "-" .. song.loop[2]) or "no loop"
end

-- the lines: { label, value (text or function), change = f(d) } or
-- { label, value, act = f, ask = true when it loses something }
local function menuLines()
  local m = sel
  local p = pats[m][cur[m]]
  local L = {}
  L[#L + 1] = { "bank", string.char(64 + bank[m]),
    change = function(d) bank[m] = util.clamp(bank[m] + d, 1, 4) end }
  L[#L + 1] = { "rec", onOff(rec), change = function(d) setRec(d > 0) end }
  if songView then
    L[#L + 1] = { "song page", "close", act = function()
      songView = false
      heldCells, heldBars = {}, {}
      menu = false
    end }
    L[#L + 1] = { "copy the loop", loopText(), act = function()
      if not song.loop then say("hold a bar, tap another") return end
      local a, b = song.loop[1], song.loop[2]
      if #song.bars + b - a + 1 > model.MAXBARS then say("the song is full") return end
      duplicateBars(a, b)
      say("bars " .. a .. "-" .. b .. " copied")
    end }
    L[#L + 1] = { "delete the loop", loopText(), ask = true, act = function()
      if not song.loop then say("hold a bar, tap another") return end
      deleteBars(song.loop[1], song.loop[2])
      say("loop deleted")
    end }
    L[#L + 1] = { "erase song moves", "", ask = true, act = function()
      song.motion = nil
      covers = {}
      say("song moves erased")
      edited()
    end }
    L[#L + 1] = { "empty the song", #song.bars .. " bars", ask = true, act = function()
      clearSong()
      say("song emptied")
    end }
  else
    L[#L + 1] = { "new notes", "", ask = true, act = function() renew(true) end }
    L[#L + 1] = { "clear notes", "", ask = true, act = function() renew(false) end }
    L[#L + 1] = { "undo", undo and (model.name(undo.n) .. " " .. undo.what) or "-", act = doUndo }
    L[#L + 1] = { "length", tostring(p.len), change = function(d)
      p.len = util.clamp(p.len + d, 1, NS)
      sendMeta(m, cur[m])
      edited()
    end }
    L[#L + 1] = { "swing", onOff(p.shuffle), change = function(d)
      p.shuffle = d > 0
      sendMeta(m, cur[m])
      edited()
    end }
    L[#L + 1] = { songMode and "erase song moves" or "erase moves", "lit", ask = true,
      act = function() eraseMoves("lit") end }
    L[#L + 1] = { songMode and "erase song moves" or "erase moves", "all", ask = true,
      act = function() eraseMoves("all") end }
    L[#L + 1] = { "song page", "open", act = function()
      songView = true
      heldCells, heldBars = {}, {}
      follow = true
      menu = false
    end }
  end
  L[#L + 1] = { "tempo", string.format("%d", math.floor(clock.get_tempo() + 0.5)),
    change = function(d) params:delta("clock_tempo", d) end }
  L[#L + 1] = { "swing amount", string.format("%.0f%%", params:get("swing")),
    change = function(d) params:delta("swing", d) end }
  L[#L + 1] = { "level", string.format("%.2f", params:get("level")),
    change = function(d) params:delta("level", d) end }
  return L
end

local function isArmed(l)
  return armed and armed.label == l[1] .. l[2] and util.time() - armed.at < ARMED
end

local function menuEnc(n, d)
  local L = menuLines()
  if n < 3 then
    menuAt = util.clamp(menuAt + d, 1, #L)
    armed = nil
    return
  end
  local l = L[util.clamp(menuAt, 1, #L)]
  if l.change then
    l.change(d)
    return
  end
  -- the clicks of one turn count once: a click this close to the last one
  -- is the same turn
  local now = util.time()
  local same = now - turnAt < 0.25
  turnAt = now
  if same then return end
  if l.ask and not isArmed(l) then
    armed = { label = l[1] .. l[2], at = now }
    return
  end
  armed = nil
  l.act()
end

local function drawMenu()
  local L = menuLines()
  menuAt = util.clamp(menuAt, 1, #L)
  local top = util.clamp(menuAt - 2, 1, math.max(1, #L - 5))
  for i = top, math.min(#L, top + 5) do
    local l = L[i]
    local y = 17 + (i - top) * 9
    local lit = i == menuAt
    if lit then
      screen.level(15)
      screen.rect(0, y - 5, 2, 5)
      screen.fill()
    end
    screen.level(lit and 15 or 4)
    screen.move(5, y)
    screen.text(l[1])
    local v = l[2]
    if isArmed(l) then
      v = "E3 again"
      screen.level(blink(4) and 15 or 6)
    elseif lit and l.act then
      v = (v ~= "" and (v .. "  ") or "") .. "E3"
    end
    screen.move(127, y)
    screen.text_right(v)
  end
  -- more lines above or below
  screen.level(2)
  if top > 1 then
    screen.rect(124, 10, 3, 1)
    screen.fill()
  end
  if top + 5 < #L then
    screen.rect(124, 63, 3, 1)
    screen.fill()
  end
end

-- ------------------------------------------------------------------------
-- the screen

local function knobText(id)
  if id:find("waveform") then return params:string(id) end
  local k = KNOBS[id]
  if k and k.max == 1 then return string.format("%.1f", params:get(id) * 10) end
  return string.format("%.2f", params:get(id))
end

local function header()
  screen.level(15)
  screen.move(0, 7)
  local m = MACHINES[sel]
  local t
  local name = model.name
  if note and util.time() - noteAt < 1.5 then t = note
  elseif songView and not menu then t = "song  " .. (songMode and (bar .. "/") or "") .. #song.bars
  elseif songMode then t = m.name .. "  " .. name(cur[sel]) .. "  s" .. bar
  else t = m.name .. "  " .. name(cur[sel]) .. (want[sel] ~= cur[sel] and (">" .. name(want[sel])) or "") end
  -- the bottom row shows another bank than the pattern playing's
  if not songView and not (note and util.time() - noteAt < 1.5) and bank[sel] ~= model.bankOf(cur[sel]) then
    t = t .. " [" .. string.char(64 + bank[sel]) .. "]"
  end
  screen.text(t)
  if rec then
    local writing = util.time() - recAt < 0.2
    screen.level(writing and (blink(8) and 15 or 3) or 15)
    screen.move(84, 7)
    screen.text_center("rec")
  end
  screen.level(playing and 15 or 4)
  screen.move(128, 7)
  screen.text_right(string.format("%d %s", math.floor(clock.get_tempo() + 0.5), playing and ">" or "||"))
end

-- the pattern's steps under the header, and the step playing; a line over
-- the steps where a knob lit is locked
local function drawSteps(step)
  local p = pats[sel][cur[sel]]
  local at = stepOf(sel)
  for i = 1, NS do
    local x = (i - 1) * 8
    local lit = model.hits(sel, p, i) and 5 or 1
    if i == at then lit = 15 end
    screen.level(lit)
    -- past the pattern's length: a thin line, not played
    if i > p.len then screen.rect(x + 1, 12, 6, 1) else screen.rect(x + 1, 11, 6, 2) end
    screen.fill()
    for _, kn in ipairs({ step[1], step[2] }) do
      if p.locks and p.locks[kn[1]] and p.locks[kn[1]][i] then
        screen.level(10)
        screen.rect(x + 1, 9, 6, 1)
        screen.fill()
        break
      end
    end
  end
end

-- the two knobs lit, by name and value, at the bottom
local function drawLit(step)
  for k, x in ipairs({ 32, 96 }) do
    local kn = step[k]
    if kn then
      screen.level(4)
      screen.move(x, 55)
      screen.text_center(kn[2])
      screen.level(15)
      screen.move(x, 63)
      screen.text_center(knobText(kn[1]))
    end
  end
end

local function isLit(step, kn) return step[1] == kn or step[2] == kn end

-- a 303: its eight knobs in a row
local function draw303Panel(pn, step)
  local p = pats[sel][cur[sel]]
  for i, kn in ipairs(pn.knobs) do
    local x = (i - 0.5) * 16
    local lit = isLit(step, kn)
    -- a knob that moves in this pattern: a dot over it
    if moves(p, kn[1]) then
      screen.level(lit and 15 or 8)
      screen.rect(x - 1, 16, 3, 1)
      screen.fill()
    end
    local a = math.rad(-225 + 270 * raw(kn[1]))
    screen.level(lit and 10 or 2)
    screen.move(x + 6, 26)
    screen.circle(x, 26, 6)
    screen.stroke()
    screen.level(lit and 15 or 5)
    screen.move(x, 26)
    screen.line(x + math.cos(a) * 5, 26 + math.sin(a) * 5)
    screen.stroke()
    screen.level(lit and 15 or 3)
    screen.move(x, 43)
    screen.text_center(kn[3])
  end
end

-- a drum machine: a column per voice, a bar per knob, the level first
local function drawDrumPanel(pn, step)
  local n = #pn.cols
  local w = 128 / n
  local most = 0
  for _, col in ipairs(pn.cols) do most = math.max(most, #col.knobs) end
  -- bars two pixels wide where they fit, one where they do not
  local bw = (most * 3 - 1 <= w - 2) and 2 or 1
  local top, h = 16, 22
  local here = step[1].col
  local p = pats[sel][cur[sel]]
  for c, col in ipairs(pn.cols) do
    local cx = (c - 0.5) * w
    local x0 = math.floor(cx - (#col.knobs * (bw + 1) - 1) / 2 + 0.5)
    for i, kn in ipairs(col.knobs) do
      local x = x0 + (i - 1) * (bw + 1)
      local lit = isLit(step, kn) and 15 or (c == here and 8 or 5)
      -- a knob that moves in this pattern: a dot over its bar
      if moves(p, kn[1]) then
        screen.level(lit)
        screen.rect(x, top - 2, bw, 1)
        screen.fill()
      end
      screen.level(1)
      screen.rect(x, top, bw, h)
      screen.fill()
      local f = math.floor(raw(kn[1]) * h + 0.5)
      if f > 0 then
        screen.level(lit)
        screen.rect(x, top + h - f, bw, f)
        screen.fill()
      end
    end
    screen.level(c == here and 15 or 3)
    screen.move(math.floor(cx + 0.5), 46)
    screen.text_center(col.label)
  end
end

-- the song: all of it on four lines (a machine each, brighter for a later
-- bank), the page shown under them; then the page's bars, a line a machine
-- (the pattern, or "." silent)
local function drawSongScreen()
  local n = #song.bars
  if n == 0 then
    screen.level(4)
    screen.move(64, 34)
    screen.text_center("empty: tap bar 1 on the grid")
    screen.move(64, 44)
    screen.text_center("(row 5) to start it")
    return
  end
  local here = songMode and playing and bar
  local span = math.max(n, 16)
  for px = 0, 127 do
    local b = math.floor(px * span / 128) + 1
    local st = song.bars[b]
    if st then
      for m = 1, 4 do
        if st.on[m] then
          screen.level(b == here and 15 or (2 + 3 * model.bankOf(st.p[m])))
          screen.rect(px, 10 + (m - 1) * 3, 1, 2)
          screen.fill()
        end
      end
    end
  end
  -- the page shown, under the song
  local p0 = (page - 1) * 16
  local x0 = math.floor(p0 * 128 / span)
  local x1 = math.min(127, math.floor((p0 + 16) * 128 / span))
  screen.level(6)
  screen.rect(x0, 22, math.max(1, x1 - x0), 1)
  screen.fill()
  for x = 1, 16 do
    local b = p0 + x
    local st = song.bars[b]
    local cx = (x - 1) * 8 + 4
    if st then
      for m = 1, 4 do
        screen.level(b == here and 15 or (st.on[m] and 6 or 2))
        screen.move(cx, 32 + (m - 1) * 8)
        screen.text_center(st.on[m] and model.name(st.p[m]) or ".")
      end
      -- the loop, under its bars
      if song.loop and b >= song.loop[1] and b <= song.loop[2] then
        screen.level(8)
        screen.rect(cx - 4, 62, 8, 1)
        screen.fill()
      end
    end
  end
end

function redraw()
  screen.clear()
  screen.font_face(1)
  screen.font_size(8)
  screen.line_width(1)
  if splashing() then
    Splash.draw(util.time() - splash_t0)
    screen.update()
    return
  end
  header()
  if menu then
    drawMenu()
  elseif songView then
    drawSongScreen()
  else
    local pn = PANELS[sel]
    local step = pn.steps[cursor[sel]]
    drawSteps(step)
    if pn.kind == "303" then draw303Panel(pn, step) else drawDrumPanel(pn, step) end
    drawLit(step)
  end
  if not g.device then
    screen.level(blink(1) and 15 or 5)
    screen.move(64, 24)
    screen.text_center("connect a grid")
  end
  screen.update()
end

-- ------------------------------------------------------------------------
-- the controls

function enc(n, d)
  if skip_splash() then return end
  if menu then
    menuEnc(n, d)
    return
  end
  local pn = PANELS[sel]
  if n == 1 and songView then
    -- the song's pages
    page = util.clamp(page + d, 1, model.MAXBARS // 16)
    follow = false
  elseif n == 1 then
    cursor[sel] = util.clamp(cursor[sel] + d, 1, #pn.steps)
  else
    local kn = pn.steps[cursor[sel]][n - 1]
    if kn then params:delta(kn[1], d) end
  end
end

function key(n, z)
  -- keys act on the press only: one that skips the opening does nothing else
  if z == 0 then return end
  if n > 1 and skip_splash() then return end
  if n == 2 then
    if playing then stop() else start() end
  elseif n == 3 then
    menu = not menu
    armed = nil
  end
end

-- ------------------------------------------------------------------------
-- the controllers: an arc, faders (a 16n), knobs (a Midi Fighter Twister)
--
-- They follow the screen: the machine shown, and the voice E1 lit. Each is
-- found by the name it gives, as flora and cheat codes find them.

-- an arc turn, as a share of a knob's range
local ARC_STEP = 1 / 200

local a = arc.connect()
local fadersDev, knobsDev = nil, nil

-- light a knob on the screen: its machine, and the step of E1 that has it
local function light(m, kn)
  sel = m
  for s, st in ipairs(PANELS[m].steps) do
    if st[1] == kn or st[2] == kn then
      cursor[m] = s
      return
    end
  end
end

-- the arc: the lit voice's knobs (its level first), or the lit half of a 303
local function arcKnobs()
  local pn = PANELS[sel]
  if pn.kind == "303" then
    local h = cursor[sel] <= 2 and 0 or 4
    return { pn.knobs[h + 1], pn.knobs[h + 2], pn.knobs[h + 3], pn.knobs[h + 4] }
  end
  return pn.cols[pn.steps[cursor[sel]][1].col].knobs
end

local arcWave = {}  -- a waveform's turn, gathered until it is a whole step
a.delta = function(n, d)
  local kn = arcKnobs()[n]
  if not kn then return end
  if kn[1]:find("waveform") then
    arcWave[n] = (arcWave[n] or 0) + d
    if math.abs(arcWave[n]) >= 0.25 / ARC_STEP then
      params:delta(kn[1], arcWave[n] > 0 and 1 or -1)
      arcWave[n] = 0
    end
  else
    setRaw(kn[1], raw(kn[1]) + d * ARC_STEP)
  end
end

-- each ring: 48 leds over 270 degrees, the value lit from the left
local arcShown = nil
local function arcRedraw()
  if not a.device then return end
  local ks = arcKnobs()
  local step = PANELS[sel].steps[cursor[sel]]
  local vals, sig = {}, ""
  for r = 1, 4 do
    local kn = ks[r]
    vals[r] = kn and math.floor(raw(kn[1]) * 48 + 0.5) or -1
    sig = sig .. vals[r] .. (kn and (step[1] == kn or step[2] == kn) and "*" or "") .. ","
  end
  if sig == arcShown then return end
  arcShown = sig
  a:all(0)
  for r = 1, 4 do
    if vals[r] >= 0 then
      local lit = (step[1] == ks[r] or step[2] == ks[r]) and 15 or 9
      for k = 0, 47 do
        a:led(r, (k - 24) % 64 + 1, k < vals[r] and lit or 2)
      end
    end
  end
  a:refresh()
end

-- the faders: 1-4 the four machines' volumes; 5-16 the machine shown, a
-- drum machine's voice levels or a 303's eight knobs
local VOLUMES = { "a_volume", "b_volume", "k8_volume", "k9_volume" }
local function faderKnob(i)
  if i <= 4 then return VOLUMES[i] end
  local pn = PANELS[sel]
  if pn.kind == "303" then
    local kn = pn.knobs[i - 4]
    return kn and kn[1]
  end
  local col = pn.cols[i - 4]
  if col and col.label ~= "ac" then return col.knobs[1][1] end
end

-- A fader acts once it reaches the knob's value, so that nothing jumps
-- when the machine shown changes or the knob was turned elsewhere.
local faders = {}
local function faderMove(i, v)
  local f = faders[i] or {}
  faders[i] = f
  local id = faderKnob(i)
  -- another knob, or this one turned elsewhere since
  if id ~= f.id or (id and f.set and math.abs(raw(id) - f.set) > 0.01) then f.armed = false end
  f.id = id
  if id and not f.armed then
    local now = raw(id) * 127
    if math.abs(v - now) <= 2 or (f.last and (f.last - now) * (v - now) <= 0) then f.armed = true end
  end
  f.last = v
  if id and f.armed then
    setRaw(id, v / 127)
    f.set = raw(id)
  end
end

-- the knobs: 4 by 4, a column per voice (its level on top); the banks are
-- the next four voices. On a 303: 303 A on the left, 303 B on the right.
local function knobAt(cc)
  local bank, e = cc // 16, cc % 16
  local row, col = e // 4, e % 4
  local pn = PANELS[sel]
  if pn.kind == "303" then
    if bank ~= 0 then return nil end
    local m = col < 2 and 1 or 2
    return PANELS[m].knobs[(col % 2) * 4 + row + 1], m
  end
  local c = pn.cols[bank * 4 + col + 1]
  return c and c.knobs[row + 1], sel
end

-- the rings show the values: what changed is sent again
local knobsShown = {}
local function knobsRedraw()
  if not knobsDev then return end
  for cc = 0, 63 do
    local kn = knobAt(cc)
    local v = kn and math.floor(raw(kn[1]) * 127 + 0.5) or 0
    if knobsShown[cc] ~= v then
      knobsDev:cc(cc, v, 1)
      knobsShown[cc] = v
    end
  end
end

local function attach(dev)
  local name = dev and dev.name or ""
  if name:match("^16n") then
    fadersDev = dev
    faders = {}
    dev.event = function(data)
      local msg = midi.to_msg(data)
      if msg.type == "cc" and msg.ch == 1 and msg.cc >= 32 and msg.cc <= 47 then faderMove(msg.cc - 31, msg.val) end
    end
  elseif name:match("^Midi Fighter Twister") then
    knobsDev = dev
    knobsShown = {}
    dev.event = function(data)
      local msg = midi.to_msg(data)
      if msg.type ~= "cc" then return end
      local kn, m = knobAt(msg.cc)
      if not kn then return end
      -- turned on channel 1, pressed on channel 2
      if msg.ch == 1 then setRaw(kn[1], msg.val / 127)
      elseif msg.ch == 2 and msg.val > 0 then light(m, kn) end
    end
  end
end

local function controllersInit()
  for _, dev in pairs(midi.devices) do attach(dev) end
  midi.add = function(dev) attach(dev) end
  midi.remove = function(dev)
    if dev == fadersDev then fadersDev = nil end
    if dev == knobsDev then knobsDev = nil end
  end
  arc.add = function() arcShown = nil end
end

local function controllersRedraw()
  arcRedraw()
  knobsRedraw()
end

-- ------------------------------------------------------------------------

local tempoSent = 0

local function sendTempo()
  local t = clock.get_tempo()
  if math.abs(t - tempoSent) > 1e-3 then
    engine.tempo(t)
    tempoSent = t
  end
end

local function save()
  util.make_dir(DATA)
  model.save(DATA .. "patterns.data", pats)
  model.saveSong(DATA .. "song.data", song)
  saveAt = nil
end

function init()
  splash_t0 = util.time()
  pats = model.load(DATA .. "patterns.data") or model.demo()
  song = model.loadSong(DATA .. "song.data") or model.emptySong()
  coversRebuild()
  add_params()
  local fresh = not util.file_exists(DATA .. "state.pset")
  if not fresh then params:read(DATA .. "state.pset") end
  params:bang()
  if fresh then params:set("clock_tempo", 125) end
  sendRoots()
  sendAll()
  for m = 1, #MACHINES do
    engine.pattern(m, cur[m])
    engine.on(m, 1)
  end
  sendTempo()
  controllersInit()

  -- often: the motion is played from when the step changes
  local ps = poll.set("step", function(v)
    local p = math.floor(v + 0.5)
    -- a 0 just after play: from before it
    if not playing or p == 0 or p - 1 == absStep then return end
    absStep, stepAt = p - 1, util.time()
    pos = absStep % NS + 1
  end)
  ps.time = 1 / 100
  ps:start()
  local pp = poll.set("patterns", function(v)
    if not playing then return end
    v = math.floor(v + 0.5)
    for m = 1, #MACHINES do
      local n = v % NP + 1
      v = v // NP
      -- the bank shown follows the pattern playing, as ReBirth's
      if n ~= cur[m] then bank[m] = model.bankOf(n) end
      cur[m] = n
      -- the engine took another pattern than the motion did (one asked for
      -- just at the bar line): it is right. Well into the bar only: the
      -- poll is then from after the bar line
      if n ~= mpat[m] and gslot > 0 and gslot < SLOTS - SPS and util.time() > wrapAt + 0.15 then
        mpat[m], pstart[m] = n, wrapBar
        prevPat[m], prevStart[m] = n, wrapBar
      end
    end
  end)
  pp.time = 1 / 15
  pp:start()

  clock.run(function()
    while true do
      clock.sleep(1 / 30)
      frame = frame + 1
      sendTempo()
      if saveAt and util.time() > saveAt then save() end
      gridRedraw()
      -- every frame while the opening plays, for its motion
      if frame % 2 == 0 or splashing() then redraw() end
      controllersRedraw()
    end
  end)

  clock.run(function()
    while true do
      clock.sleep(1 / 200)
      motionAdvance()
    end
  end)
end

function cleanup()
  save()
  -- the knobs' own values, not a lock's
  unlockAll()
  util.make_dir(DATA)
  params:write(DATA .. "state.pset")
end
