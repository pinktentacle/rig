-- rig's patterns: four machines, 32 patterns each (four banks of eight, A1
-- to D8, as ReBirth's), sixteen steps; a pattern plays its first len of them
-- (1..16), with the swing or not (shuffle).
--
-- A 303's step: deg 0 (a rest) or 1..5, the scale's notes from the root up;
-- up (an octave higher), acc (accent), slide (into the next step).
-- A drum machine's step: which voices play, and acc (the step's accent).
-- A pattern may have its knobs' motion too: motion[id][slot], six slots a
-- step, and locks[id][step], each a knob's value 0..1.

local M = {}

M.PATTERNS = 32
M.BANK = 8          -- patterns a bank
M.STEPS = 16
M.SLOTS_PER_STEP = 6
M.VERSION = 2       -- 1: four patterns a machine, all 16 steps and swung
M.MAXBARS = 256

-- pattern n's name: A1 .. D8
function M.name(n)
  return string.char(64 + (n - 1) // M.BANK + 1) .. ((n - 1) % M.BANK + 1)
end

function M.bankOf(n) return (n - 1) // M.BANK + 1 end

-- the machines, in the engine's order
M.MACHINES = {
  { id = "a", kind = "303", name = "303 A" },
  { id = "b", kind = "303", name = "303 B" },
  { id = "808", kind = "drums", name = "808",
    -- the grid's rows, page by page (row 7 is the accent)
    pages = { { "bd", "sd", "cp", "ch", "oh", "cb" }, { "lt", "mt", "ht", "rs", "cy" } },
    -- the engine's bits (TR808's own)
    bit = { bd = 1, sd = 2, lt = 4, mt = 8, ht = 16, rs = 32, cp = 64, cb = 128, cy = 256, oh = 512, ch = 1024 } },
  { id = "909", kind = "drums", name = "909",
    pages = { { "bd", "sd", "cp", "ch", "oh", "rd" }, { "lt", "mt", "ht", "rs", "cr" } },
    bit = { bd = 1, sd = 2, lt = 4, mt = 8, ht = 16, rs = 32, cp = 64, ch = 128, oh = 256, cr = 512, rd = 1024 } },
}
M.ACCENT = 2048

-- five notes a scale, semitones from the root
M.SCALES = {
  { name = "minor pent", notes = { 0, 3, 5, 7, 10 } },
  { name = "major pent", notes = { 0, 2, 4, 7, 9 } },
  { name = "phrygian", notes = { 0, 1, 3, 7, 8 } },
  { name = "in sen", notes = { 0, 1, 5, 7, 10 } },
}

function M.voices(m)
  local t = {}
  for _, page in ipairs(M.MACHINES[m].pages) do
    for _, v in ipairs(page) do t[#t + 1] = v end
  end
  return t
end

-- ------------------------------------------------------------------------
-- empty patterns

function M.empty303()
  local p = { len = M.STEPS, shuffle = true }
  for i = 1, M.STEPS do p[i] = { deg = 0, up = false, acc = false, slide = false } end
  return p
end

function M.emptyDrums(m)
  local p = { acc = {}, len = M.STEPS, shuffle = true }
  for _, v in ipairs(M.voices(m)) do
    p[v] = {}
    for i = 1, M.STEPS do p[v][i] = false end
  end
  for i = 1, M.STEPS do p.acc[i] = false end
  return p
end

function M.empty(m)
  if M.MACHINES[m].kind == "303" then return M.empty303() end
  return M.emptyDrums(m)
end

function M.copy(p)
  local t = {}
  for k, v in pairs(p) do t[k] = type(v) == "table" and M.copy(v) or v end
  return t
end

function M.hasContent(m, p)
  if M.MACHINES[m].kind == "303" then
    for i = 1, M.STEPS do if p[i].deg > 0 then return true end end
    return false
  end
  for _, v in ipairs(M.voices(m)) do
    for i = 1, M.STEPS do if p[v][i] then return true end end
  end
  return false
end

-- does machine m play at step i of pattern p
function M.hits(m, p, i)
  if M.MACHINES[m].kind == "303" then return p[i].deg > 0 end
  for _, v in ipairs(M.voices(m)) do
    if p[v][i] then return true end
  end
  return false
end

-- ------------------------------------------------------------------------
-- what the engine is sent

-- a 303's step: note (semitones from its root), accent, slide, rest
function M.line303(st, scale)
  if st.deg == 0 then return 0, st.acc and 1 or 0, 0, 1 end
  local n = M.SCALES[scale].notes[st.deg] + (st.up and 12 or 0)
  return n, st.acc and 1 or 0, st.slide and 1 or 0, 0
end

function M.bits(m, p, i)
  local mm, b = M.MACHINES[m], 0
  for _, v in ipairs(M.voices(m)) do
    if p[v][i] then b = b + mm.bit[v] end
  end
  if p.acc[i] then b = b + M.ACCENT end
  return b
end

-- ------------------------------------------------------------------------
-- the demo: pattern n of every machine makes one groove
--   1 the groove, 2 more of it, 3 a break, 4 the 808 leads

-- a 303 line: 16 words, "-" a rest, else the note (1..5) then u (up an
-- octave), a (accent), s (slide)
local function line(s)
  local p, i = { len = M.STEPS, shuffle = true }, 0
  for w in s:gmatch("%S+") do
    i = i + 1
    local st = { deg = 0, up = false, acc = false, slide = false }
    if w ~= "-" then
      st.deg = tonumber(w:sub(1, 1))
      st.up = w:find("u", 2, true) ~= nil
      st.acc = w:find("a", 2, true) ~= nil
      st.slide = w:find("s", 2, true) ~= nil
    end
    p[i] = st
  end
  assert(i == M.STEPS, "a line of " .. i .. " steps")
  return p
end

-- a beat: a 16-character string a voice, "x" a hit
local function beat(m, t)
  local p = M.emptyDrums(m)
  for v, s in pairs(t) do
    assert(#s == M.STEPS, v .. ": " .. #s .. " steps")
    local row = v == "acc" and p.acc or p[v]
    assert(row, "no voice " .. v)
    for i = 1, M.STEPS do row[i] = s:sub(i, i) == "x" end
  end
  return p
end

-- the demo's four patterns a machine (A1 to A4), then empty ones
function M.demo()
  local d = {
    { -- 303 A
      line("1a 1 1us 5 1a - 2s 3a 1 4 1uas 1 5u - 5as 1"),
      line("1a 1u 1 1us 4 1 3a 3s 1 1u 5 1a 4us 3 1 2s"),
      line("1a - 1u - 1a - 5 - 1as 1 - 3u - 2 1 -"),
      line("1a 1 - 1 1a - 1 4s 5 - 1u - 1a 1 3s 4"),
    },
    { -- 303 B (an octave up by its transpose)
      line("- - 3 - - 5 - 4s 5 - - 3 - 1u - 4"),
      line("1u - - 1u 5 - - 4 1u - 3u - 5 - 4s 3"),
      line("- - - - 5 - - - - - - - 4 - 3s 1u"),
      line("5 - 4 - 3 - 1 - 5 - 4 - 3s 4 5 -"),
    },
    { -- 808
      beat(3, { rs = "..x..x....x..x..", cb = ".......x.......x", lt = "............x..." }),
      beat(3, { rs = "..x..x....x..x..", cb = ".......x.......x", lt = "............x...",
        cp = "....x.......x...", ht = "......x........." }),
      beat(3, { cb = "x..x..x..x..x...", rs = "..x...x...x...x.", lt = "x.....x.........",
        mt = "...x......x.....", ht = ".......x......x." }),
      beat(3, { bd = "x.....x...x.....", sd = "....x.......x...", ch = "x.xxx.x.x.xxx.x.",
        oh = "..............x.", cb = "..x.....x.......", acc = "x.....x...x....." }),
    },
    { -- 909
      beat(4, { bd = "x...x...x...x...", cp = "....x.......x...", oh = "..x...x...x...x.",
        ch = ".x.x.x.x.x.x.x.x", acc = "x...x...x...x..." }),
      beat(4, { bd = "x...x...x...x.x.", sd = "....x.......x...", oh = "..x...x...x...x.",
        ch = "xx.xxx.xxx.xxx.x", rd = "x.x.x.x.x.x.x.x.", acc = "x...x...x...x..." }),
      beat(4, { cp = "....x.......x...", ch = "x.x.x.x.x.x.x.x.", lt = "..........x..x..",
        mt = "......x.........", acc = "....x.......x..." }),
      beat(4, { bd = "x.........x.....", rd = "x.x.x.x.x.x.x.x.", cp = "............x..." }),
    },
  }
  for m = 1, #M.MACHINES do
    for n = #d[m] + 1, M.PATTERNS do d[m][n] = M.empty(m) end
  end
  return d
end

-- ------------------------------------------------------------------------
-- a new pattern

local function chance(p) return math.random() < p end

function M.random303()
  local weights = { 1, 1, 1, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5 }
  local p = { len = M.STEPS, shuffle = true }
  for i = 1, M.STEPS do
    local rest = i > 1 and chance(0.15)
    p[i] = {
      deg = rest and 0 or weights[math.random(#weights)],
      up = chance(0.2),
      acc = chance(0.3),
      slide = chance(0.2),
    }
  end
  return p
end

-- a beat that holds together: kick on the beats, backbeat, hats, and a few
-- hits around them
function M.randomDrums(m)
  local p = M.emptyDrums(m)
  local has = {}
  for _, v in ipairs(M.voices(m)) do has[v] = true end
  local function set(v, i) if has[v] then p[v][i] = true end end
  local sixteenths = chance(0.5)
  local open = chance(0.6)
  local back = chance(0.5) and "cp" or "sd"
  for i = 1, M.STEPS do
    local beatStep = (i - 1) % 4 == 0
    if beatStep and chance(0.9) then set("bd", i) end
    if not beatStep and chance(0.08) then set("bd", i) end
    if (i == 5 or i == 13) and chance(0.9) then set(back, i) end
    if not (i == 5 or i == 13) and chance(0.05) then set(back, i) end
    local off = (i - 1) % 4 == 2
    if open and off then set("oh", i)
    elseif sixteenths or i % 2 == 1 then
      if chance(0.85) then set("ch", i) end
    end
    for _, v in ipairs({ "lt", "mt", "ht", "rs", "cb" }) do
      if chance(0.05) then set(v, i) end
    end
    if has.rd and i % 2 == 1 and chance(0.25) then set("rd", i) end
    if beatStep and chance(0.5) then p.acc[i] = true end
  end
  if chance(0.3) then set(has.cy and "cy" or "cr", 1) end
  return p
end

function M.random(m)
  if M.MACHINES[m].kind == "303" then return M.random303() end
  return M.randomDrums(m)
end

-- ------------------------------------------------------------------------
-- saved and read back as a table

function M.save(path, pats)
  tab.save({ version = M.VERSION, patterns = pats }, path)
end

-- a pattern's knob lanes, checked: [id][i] = 0..1, i from 1 to n
local function lanes(src, n)
  if type(src) ~= "table" then return nil end
  local out
  for id, lane in pairs(src) do
    if type(id) == "string" and type(lane) == "table" then
      local l
      for i, v in pairs(lane) do
        if math.type(i) == "integer" and i >= 1 and i <= n and type(v) == "number" and v == v then
          l = l or {}
          l[i] = util.clamp(v, 0, 1)
        end
      end
      if l then
        out = out or {}
        out[id] = l
      end
    end
  end
  return out
end

-- the saved patterns, each checked; nil if none or of another version (a
-- version 1 file's four are A1 to A4)
function M.load(path)
  if not util.file_exists(path) then return nil end
  local f = tab.load(path)
  if not (f and (f.version == 1 or f.version == M.VERSION) and type(f.patterns) == "table") then return nil end
  local out = M.demo()
  for m = 1, #M.MACHINES do
    for n = 1, M.PATTERNS do
      local src = f.patterns[m] and f.patterns[m][n]
      if type(src) == "table" then
        local p = M.empty(m)
        if M.MACHINES[m].kind == "303" then
          for i = 1, M.STEPS do
            local s = src[i]
            if type(s) == "table" then
              p[i] = { deg = util.clamp(tonumber(s.deg) or 0, 0, 5), up = s.up == true, acc = s.acc == true,
                slide = s.slide == true }
            end
          end
        else
          for _, v in ipairs(M.voices(m)) do
            for i = 1, M.STEPS do p[v][i] = type(src[v]) == "table" and src[v][i] == true end
          end
          for i = 1, M.STEPS do p.acc[i] = type(src.acc) == "table" and src.acc[i] == true end
        end
        p.motion = lanes(src.motion, M.STEPS * M.SLOTS_PER_STEP)
        p.locks = lanes(src.locks, M.STEPS)
        p.len = math.type(src.len) == "integer" and util.clamp(src.len, 1, M.STEPS) or M.STEPS
        p.shuffle = src.shuffle ~= false
        out[m][n] = p
      end
    end
  end
  return out
end

-- ------------------------------------------------------------------------
-- the song: its bars, each { p = a pattern a machine, on = heard or not },
-- the knobs' long moves (motion[id][slot], 96 slots a bar from the song's
-- start), and a loop { from, to } or nil

function M.emptySong() return { bars = {} } end

function M.copyBar(st)
  return { p = { table.unpack(st.p) }, on = { table.unpack(st.on) } }
end

function M.saveSong(path, song)
  tab.save({ version = M.VERSION, bars = song.bars, motion = song.motion, loop = song.loop }, path)
end

-- the saved song, checked: it stops at its first bar that is not one
function M.loadSong(path)
  if not util.file_exists(path) then return nil end
  local f = tab.load(path)
  if not (f and (f.version == 1 or f.version == M.VERSION) and type(f.bars) == "table") then return nil end
  local song = M.emptySong()
  for b = 1, M.MAXBARS do
    local st = f.bars[b]
    if type(st) ~= "table" or type(st.p) ~= "table" or type(st.on) ~= "table" then break end
    local bar = { p = {}, on = {} }
    for m = 1, #M.MACHINES do
      local p = st.p[m]
      bar.p[m] = math.type(p) == "integer" and util.clamp(p, 1, M.PATTERNS) or 1
      bar.on[m] = st.on[m] ~= false
    end
    song.bars[b] = bar
  end
  song.motion = lanes(f.motion, M.MAXBARS * M.STEPS * M.SLOTS_PER_STEP)
  local l = f.loop
  if type(l) == "table" and math.type(l[1]) == "integer" and math.type(l[2]) == "integer"
    and l[1] >= 1 and l[1] <= l[2] and l[2] <= #song.bars then
    song.loop = { l[1], l[2] }
  end
  return song
end

return M
