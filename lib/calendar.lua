-- The calendar view: today on the left, the month on the right.
local C = {}
local offset = 0                                   -- months from the current one

local function days_in(year, month) return os.date("*t", os.time{year = year, month = month + 1, day = 0, hour = 12}).day end

-- The month as rows of seven {day, inside}, filled out with the neighbours' days.
function C.weeks(year, month, monday_first)
  local wday = os.date("*t", os.time{year = year, month = month, day = 1, hour = 12}).wday   -- 1 = Sunday
  local lead = monday_first and (wday + 5) % 7 or wday - 1
  local count, before = days_in(year, month), days_in(year, month - 1)
  local rows = {}
  for i = 0, math.ceil((lead + count) / 7) * 7 - 1 do
    local day, inside = i - lead + 1, true
    if day < 1 then day, inside = before + day, false
    elseif day > count then day, inside = day - count, false end
    if i % 7 == 0 then rows[#rows + 1] = {} end
    rows[#rows][i % 7 + 1] = {day, inside}
  end
  return rows
end

function C.draw(D, cr, S, now)
  local t = os.date("*t", now)
  D.panel(cr, 20, 20, 116, 192, 22)
  local m = offset == 0 and t or os.date("*t", os.time{year = t.year, month = t.month + offset, day = 1, hour = 12})
  D.label(cr, D.words.months[m.month], 78, 52, {font = D.semibold, size = 16, color = D.P.accent, align = 0.5, width = 78, shrink = 0.7})
  D.icon(cr, 0xf053, 30, 47, 9, D.P.ink, 0.35)
  D.icon(cr, 0xf054, 126, 47, 9, D.P.ink, 0.35)
  D.label(cr, m.year, 78, 70, {size = 12, alpha = D.MUTED, align = 0.5})
  if offset == 0 then
    D.label(cr, t.day, 78, 138, {font = D.semibold, size = 60, align = 0.5})
    D.label(cr, D.words.days[t.wday], 78, 190, {font = D.medium, size = 14, alpha = D.MUTED, align = 0.5, width = 104, shrink = 0.7})
  else                                             -- the way back to today
    D.source(cr, D.P.accent, 1)
    D.disc(cr, 78, 126, 19)
    cairo_fill(cr)
    D.label(cr, t.day, 78, 133, {font = D.semibold, size = 19, align = 0.5, color = D.P.on_accent})
    D.label(cr, D.words.today, 78, 168, {font = D.medium, size = 14, alpha = D.MUTED, align = 0.5})
  end

  local monday = S.week_starts == "monday"
  local names = D.words.days_short
  local x0, step = 173, 43
  for i = 1, 7 do
    local name = names[(i - 1 + (monday and 1 or 0)) % 7 + 1]
    D.label(cr, name, x0 + (i - 1) * step, 44, {font = D.semibold, size = 13, alpha = D.FAINT + 0.06, align = 0.5})
  end
  local rows = C.weeks(m.year, m.month, monday)
  local gap = math.min(32, 138 / (#rows - 1))
  for r, row in ipairs(rows) do
    for i, cell in ipairs(row) do
      local x, y = x0 + (i - 1) * step, 70 + (r - 1) * gap
      local today = offset == 0 and cell[2] and cell[1] == t.day
      if today then
        D.source(cr, D.P.accent, 1)
        D.disc(cr, x, y, 13)
        cairo_fill(cr)
      end
      D.label(cr, cell[1], x, y + 5, {font = D.semibold, size = 14, align = 0.5,
              color = today and D.P.on_accent or nil, alpha = (today or cell[2]) and D.STRONG or 0.20})
    end
  end
end

function C.reset() offset = 0 end

-- x, y in card units. True when the click was on an arrow or the way back.
function C.click(x, y)
  if x < 20 or x > 136 or y < 20 or y > 212 then return false end
  if y < 76 and x <= 48 then offset = offset - 1 return true end
  if y < 76 and x >= 108 then offset = offset + 1 return true end
  if y >= 76 and offset ~= 0 then offset = 0 return true end
  return false
end

return C
