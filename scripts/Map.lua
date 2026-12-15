-- Map - JRL 1846 - v0.26
-- The NEXT ROUND button under the round circles. The Bank keeps the round
-- and tells this button what to show (setRoundButton).
-- The operating order panel, right of the round circles: one row for each
-- company in this OR. The Bank fills it (setOperatingOrder).

BANK = 'b539bd'

-- Measured live: world x -4.60, z -8.88, under the "Perform the first OR"
-- note below the round circles. The map is turned 180 degrees and TTS
-- mirrors a button's x, so x is minus the positionToLocal x.
ROUND_BUTTON_POSITION = {-0.1373, 0.6, 0.934}
-- The free strip between the round circles and the train boxes: world x
-- -2.36, from z -3.75 (the title) down, one row every 0.5
ORDER_X, ORDER_TOP, ORDER_PITCH = -0.0018, 0.6234, 0.0303
-- Narrow enough to leave the circles and their arrows uncovered
ORDER_WIDTH, ORDER_HEIGHT = 620, 215
ORDER_ROWS = 9   -- two independents and seven corporations
-- The Bank's colors (Bank.lua, section 1)
TAN = {0.89, 0.84, 0.74}
INK = {0.15, 0.12, 0.09}
PALE, PALE_TEXT = {0.94, 0.91, 0.84}, {0.5, 0.45, 0.38}
GOLD = {0.85, 0.6, 0}
CONFIRM_RED = {170/255, 0, 0}
WHITE = {1, 1, 1}

function onLoad()
  -- The map is scaled up 16.5 times: scale the button back down
  local s = self.getScale()
  for _, name in ipairs(buttonOrder) do
    buttonParameters[name].scale = {1 / s.x, 1, 1 / s.z}
    self.createButton(buttonParameters[name])
  end
  Wait.frames(function()
    local bank = getObjectFromGUID(BANK)
    if bank ~= nil then
      bank.call('pushRoundButton')
      bank.call('pushOperatingOrder')
    end
  end, 2)
end

function roundButtonClick(obj, playerColor)
  local bank = getObjectFromGUID(BANK)
  if bank ~= nil then bank.call('nextRoundPressed', {playerColor}) end
end

-- Called by the Bank. state: {label, tooltip, confirm}
function setRoundButton(state)
  local p = buttonParameters.roundButton
  p.label = '[b]' .. state.label .. '[/b]'
  p.tooltip = state.tooltip or ''
  p.color = state.confirm and CONFIRM_RED or INK
  self.editButton(p)
end

buttonParameters = {
  roundButton = {index = 0, label = '[b]NEXT ROUND[/b]', click_function = 'roundButtonClick', function_owner = self,
    position = ROUND_BUTTON_POSITION, width = 1800, height = 260, font_size = 150,
    color = INK, font_color = WHITE, tooltip = ''},
}

-- Called by the Bank. rows: {{name, state, color, font_color}, ...}, with
-- state 'done', 'next' or 'waiting'. No rows hides the panel. A gold frame,
-- like the Bank's selection, marks the company that operates now.
function setOperatingOrder(rows)
  local title = buttonParameters.orderTitle
  title.label = #rows > 0 and '[b]OPERATING ORDER[/b]' or ''
  title.width, title.height = #rows > 0 and ORDER_WIDTH or 0, #rows > 0 and ORDER_HEIGHT or 0
  self.editButton(title)
  local frame = buttonParameters.orderFrame
  frame.width, frame.height = 0, 0
  for i = 1, ORDER_ROWS do
    local p, row = buttonParameters['orderRow' .. i], rows[i]
    p.width, p.height = row and ORDER_WIDTH or 0, row and ORDER_HEIGHT or 0
    p.label, p.tooltip = '', ''
    if row ~= nil then
      p.label = '[b]' .. row.name .. '[/b]'
      if row.state == 'next' then
        frame.width, frame.height = ORDER_WIDTH + 55, ORDER_HEIGHT + 50
        frame.position = {ORDER_X, 0.59, ORDER_TOP + i * ORDER_PITCH}
      end
      p.color, p.font_color = row.color, row.font_color
      p.tooltip = row.name .. (row.state == 'next' and ' operates now' or ' has not operated yet') ..
        '.\nIts payout marks it as done; click to mark it by hand'
      if row.state == 'done' then
        p.label = row.name .. ' done'
        p.color, p.font_color = PALE, PALE_TEXT
        p.tooltip = row.name .. ' has operated.\nClick if it has not'
      end
    end
    self.editButton(p)
  end
  self.editButton(frame)
end

function noFunction() end

buttonOrder = {'roundButton', 'orderTitle', 'orderFrame'}
buttonParameters.orderTitle = {index = 1, label = '', click_function = 'noFunction', function_owner = self,
  position = {ORDER_X, 0.6, ORDER_TOP}, width = 0, height = 0, font_size = 64,
  color = INK, hover_color = INK, press_color = INK, font_color = WHITE, tooltip = ''}
buttonParameters.orderFrame = {index = 2, label = '', click_function = 'noFunction', function_owner = self,
  position = {ORDER_X, 0.59, ORDER_TOP}, width = 0, height = 0, font_size = 100,
  color = GOLD, hover_color = GOLD, press_color = GOLD, font_color = INK, tooltip = ''}
for i = 1, ORDER_ROWS do
  local name = 'orderRow' .. i
  table.insert(buttonOrder, name)
  _G[name .. 'Click'] = function()
    local bank = getObjectFromGUID(BANK)
    if bank ~= nil then bank.call('orderRowPressed', {i}) end
  end
  buttonParameters[name] = {index = i + 2, label = '', click_function = name .. 'Click', function_owner = self,
    position = {ORDER_X, 0.6, ORDER_TOP + i * ORDER_PITCH}, width = 0, height = 0, font_size = 125,
    color = TAN, font_color = INK, tooltip = ''}
end
