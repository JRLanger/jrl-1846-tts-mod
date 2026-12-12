-- Independent railroad board (Big 4, Michigan Southern) - JRL 1846 - v0.17
-- The build script replaces {{NAME}} with the railroad's name.

BANK_GUID = 'b539bd'
CONFIRM_SECONDS = 4

function onLoad()
  for _, name in ipairs({'nameLabel', 'moneyLabel', 'statusLabel', 'phaseButton'}) do
    self.createButton(buttonParameters[name])
  end
end

-- Called by The Bank when the treasury changes
function updateTreasury(value)
  buttonParameters.moneyLabel.label = '$' .. value[1]
  self.editButton(buttonParameters.moneyLabel)
end

-- Called by The Bank: '' while running, 'BOUGHT BY PR' or 'CLOSED' after
function setStatus(value)
  buttonParameters.statusLabel.label = value[1]
  self.editButton(buttonParameters.statusLabel)
end

-- PHASE III needs two clicks: the first asks for confirmation
local confirming = false

local function showPhaseButton(label, color)
  buttonParameters.phaseButton.label = label
  buttonParameters.phaseButton.color = color
  self.editButton(buttonParameters.phaseButton)
end

function phaseButtonClick(obj, playerColor)
  if not confirming then
    confirming = true
    showPhaseButton('CONFIRM\nPHASE III?', {1, 0.75, 0.75})
    Wait.time(function()
      if confirming then
        confirming = false
        showPhaseButton('PHASE III', {0.9, 0.9, 0.9})
      end
    end, CONFIRM_SECONDS)
    return
  end
  confirming = false
  showPhaseButton('PHASE III', {0.9, 0.9, 0.9})
  local bank = getObjectFromGUID(BANK_GUID)
  if bank ~= nil then bank.call('startPhaseIII', {playerColor}) end
end

function noFunction()
end

buttonParameters = {
  nameLabel = {index=0, label='{{NAME}}', click_function='noFunction', function_owner=self, position={-0.45, 0.1, -0.8}, width=0, height=0, font_size=100, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}},
  moneyLabel = {index=1, label='$', click_function='noFunction', function_owner=self, position={1.15, 0.1, -0.8}, width=0, height=0, font_size=100, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}},
  statusLabel = {index=2, label='', click_function='noFunction', function_owner=self, position={0, 0.1, 0}, width=0, height=0, font_size=150, color={1, 1, 1}, font_color={170/255, 0, 0}},
  phaseButton = {index=3, label='PHASE III', click_function='phaseButtonClick', function_owner=self, position={1.05, 0.1, 0.8}, width=420, height=160, font_size=60, color={0.9, 0.9, 0.9}, font_color={0, 0, 0},
    tooltip='Start phase III: close the independent railroads nobody bought and return their money to the bank. Click twice to confirm.'},
}
