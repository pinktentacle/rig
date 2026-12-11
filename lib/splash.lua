-- the opening: the four machines join the rig one after another, each a
-- row of steps (the two 303s' notes, the 808's and the 909's hits) under a
-- running playhead; their steps fly up to become the title, and the grid's
-- bottom row lights up under it key by key, the machines' keys flickering
-- as they play, the 808 thumping the title. Silent; any key skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.3
local WORD = "rig"
local SC = 3
local TY = 5                    -- the title's ascender line
-- each machine's steps: 303 A, 303 B, the 808, the 909
local ROWS = {
  "x.xx..x.x.xx..x.",
  "x...x.x...x.xx.x",
  "x...x..xx...x...",
  "..x...x...x...xx",
}
local LIFT = { 1, 0, 2, 1, 0, 2, 1, 0, 2, 1, 0, 1, 2, 0, 1, 2 }  -- a 303's note, up a pixel or two
local GY, GH = 11, 6            -- the steps: the first row, and rows apart
local ROW0, ROW_IN = 0.1, 0.15  -- each machine joins
local PLAY0, STEP = 0.15, 0.07
local FLY0, FLY = 1.35, 0.4
local KEYS0, KEYS_Y = 1.75, 41  -- the bottom row
local SUB0 = 2.3

local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end
local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

-- the same scatter every time
local function hash(i, k)
  local h = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return h - math.floor(h)
end

local function on(m, j) return ROWS[m]:sub(j, j) == "x" end

-- the playhead at t: its step (1-16, 0 before), how long since it moved there,
-- and how many steps it has played
local function head_at(t)
  if t < PLAY0 then return 0, 0, -1 end
  local k = math.floor((t - PLAY0) / STEP)
  return k % 16 + 1, t - PLAY0 - k * STEP, k
end

local cells, x0
local function layout()
  if cells then return end
  cells = Title.cell_list(WORD, SC)
  x0 = math.floor(64 - Title.cells(WORD) * SC / 2)
  local lit = {}
  for m = 1, 4 do
    for j = 1, 16 do
      if on(m, j) then lit[#lit + 1] = { 1 + (j - 1) * 8 + 2, GY + (m - 1) * GH + 1 } end
    end
  end
  for n, c in ipairs(cells) do
    local src = lit[(n * 7) % #lit + 1]
    c.sx, c.sy = src[1], src[2]
    c.t = FLY0 + hash(n, 1) * 0.25
  end
end

function S.draw(t)
  layout()
  screen.clear()
  local fade = 1
  if t > S.DUR - 0.4 then fade = util.clamp((S.DUR - t) / 0.4, 0, 1) end
  local here, a, k = head_at(t)
  -- the 808 on this step: the title thumps with it
  local kick = (here > 0 and on(3, here)) and math.exp(-a / 0.08) or 0
  -- the steps, until they have flown
  local gl = util.clamp(1 - (t - FLY0) / 0.35, 0, 1) * fade
  if gl > 0 then
    if here > 0 then
      screen.level(lv(1 * gl))
      screen.rect(1 + (here - 1) * 8 - 1, GY - 1, 8, 4 * GH)
      screen.fill()
    end
    for m = 1, 4 do
      local ra = util.clamp((t - ROW0 - (m - 1) * ROW_IN) / 0.12, 0, 1)
      if ra > 0 then
        local y = GY + (m - 1) * GH
        for j = 1, 16 do
          if on(m, j) then
            -- lit as the playhead passes it
            local l = 5
            if k >= j - 1 then
              local since = ((k - (j - 1)) % 16) * STEP + a
              l = l + 10 * math.exp(-since / 0.1)
            end
            screen.level(lv(l * ra * gl))
            if m <= 2 then
              screen.rect(1 + (j - 1) * 8, y + 2 - LIFT[j], 6, 2)
            else
              screen.rect(1 + (j - 1) * 8, y, 6, 4)
            end
            screen.fill()
          end
        end
      end
    end
  end
  -- the steps fly up to the title's cells
  for _, c in ipairs(cells) do
    local u = (t - c.t) / FLY
    if u > 0 then
      local e = ease(u)
      local tx, ty = x0 + c[1], TY + c[2]
      local x = c.sx + (tx - c.sx) * e
      local y = c.sy + (ty - c.sy) * e - math.sin(e * math.pi) * 8
      local sz = (u >= 1) and SC or math.max(1, math.floor(SC * e + 0.5))
      screen.level(lv(((u >= 1) and (12 + 3 * kick) or 15) * fade))
      screen.rect(math.floor(x + 0.5), math.floor(y + 0.5), sz, sz)
      screen.fill()
    end
  end
  -- the bottom row, as the grid shows it: the machines (the one shown
  -- bright, the others flickering when they play), the mutes, the patterns
  -- (A1 playing, A2-A4 with notes)
  for j = 1, 16 do
    local ka = util.clamp((t - KEYS0 - (j - 1) * 0.03) / 0.1, 0, 1)
    if ka > 0 then
      local l
      if j == 1 then l = 15
      elseif j <= 4 then l = (here > 0 and on(j, here)) and 9 or 4
      elseif j <= 8 then l = 10
      elseif j == 9 then l = 15
      elseif j <= 12 then l = 6
      else l = 2 end
      screen.level(lv(l * ka * fade))
      screen.rect(1 + (j - 1) * 8, KEYS_Y, 6, 6)
      screen.fill()
    end
  end
  -- the line under it
  if t > SUB0 then
    screen.font_face(1)
    screen.font_size(8)
    screen.level(lv(util.clamp((t - SUB0) / 0.35, 0, 1) * 8 * fade))
    screen.move(64, 61)
    screen.text_center("two 303s, an 808, a 909")
  end
end

return S
