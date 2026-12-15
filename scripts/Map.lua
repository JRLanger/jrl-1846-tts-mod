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
-- -2.46, from z -3.75 (the title) down, one row every 0.5
ORDER_X, ORDER_TOP, ORDER_PITCH = -0.0078, 0.6234, 0.0303
ORDER_ROWS = 9   -- two independents and seven corporations
PARCHMENT = {0.95, 0.9, 0.8}
CONFIRM_RED = {170/255, 0, 0}
DARK = {0.1, 0.1, 0.1}
WHITE = {1, 1, 1}
DONE_GREY = {0.75, 0.73, 0.68}
DONE_TEXT = {0.4, 0.4, 0.4}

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
  p.label = state.label
  p.tooltip = state.tooltip or ''
  p.color = state.confirm and CONFIRM_RED or PARCHMENT
  p.font_color = state.confirm and WHITE or DARK
  self.editButton(p)
end

buttonParameters = {
  roundButton = {index = 0, label = 'NEXT ROUND', click_function = 'roundButtonClick', function_owner = self,
    position = ROUND_BUTTON_POSITION, width = 1800, height = 260, font_size = 150,
    color = PARCHMENT, font_color = DARK, tooltip = ''},
}

-- Called by the Bank. rows: {{name, state, color, font_color}, ...}, with
-- state 'done', 'next' or 'waiting'. No rows hides the panel.
function setOperatingOrder(rows)
  local title = buttonParameters.orderTitle
  title.label = #rows > 0 and 'OPERATING ORDER' or ''
  self.editButton(title)
  for i = 1, ORDER_ROWS do
    local p, row = buttonParameters['orderRow' .. i], rows[i]
    p.width, p.height = row and 760 or 0, row and 220 or 0
    p.label, p.tooltip = '', ''
    if row ~= nil then
      p.label = row.state == 'next' and '> ' .. row.name .. ' <' or row.name
      p.color, p.font_color = row.color, row.font_color
      p.tooltip = row.name .. (row.state == 'next' and ' operates now' or ' has not operated yet') ..
        '.\nIts payout marks it as done; click to mark it by hand'
      if row.state == 'done' then
        p.label = row.name .. ' done'
        p.color, p.font_color = DONE_GREY, DONE_TEXT
        p.tooltip = row.name .. ' has operated.\nClick if it has not'
      end
    end
    self.editButton(p)
  end
end

function noFunction() end

buttonOrder = {'roundButton', 'orderTitle'}
buttonParameters.orderTitle = {index = 1, label = '', click_function = 'noFunction', function_owner = self,
  position = {ORDER_X, 0.6, ORDER_TOP}, width = 0, height = 0, font_size = 95, font_color = DARK, tooltip = ''}
for i = 1, ORDER_ROWS do
  local name = 'orderRow' .. i
  table.insert(buttonOrder, name)
  _G[name .. 'Click'] = function()
    local bank = getObjectFromGUID(BANK)
    if bank ~= nil then bank.call('orderRowPressed', {i}) end
  end
  buttonParameters[name] = {index = i + 1, label = '', click_function = name .. 'Click', function_owner = self,
    position = {ORDER_X, 0.6, ORDER_TOP + i * ORDER_PITCH}, width = 0, height = 0, font_size = 140,
    color = PARCHMENT, font_color = DARK, tooltip = ''}
end
