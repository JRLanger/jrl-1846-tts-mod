-- Map - JRL 1846 - v0.26
-- The NEXT ROUND button under the round circles. The Bank keeps the round
-- and tells this button what to show (setRoundButton).

BANK = 'b539bd'

-- Measured live: world x -4.60, z -8.88, under the "Perform the first OR"
-- note below the round circles. The map is turned 180 degrees and TTS
-- mirrors a button's x, so x is minus the positionToLocal x.
ROUND_BUTTON_POSITION = {-0.1373, 0.6, 0.934}
PARCHMENT = {0.95, 0.9, 0.8}
CONFIRM_RED = {170/255, 0, 0}
DARK = {0.1, 0.1, 0.1}
WHITE = {1, 1, 1}

function onLoad()
  -- The map is scaled up 16.5 times: scale the button back down
  local s = self.getScale()
  buttonParameters.roundButton.scale = {1 / s.x, 1, 1 / s.z}
  self.createButton(buttonParameters.roundButton)
  Wait.frames(function()
    local bank = getObjectFromGUID(BANK)
    if bank ~= nil then bank.call('pushRoundButton') end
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
