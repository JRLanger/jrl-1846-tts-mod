-- Independent railroad board (Big 4, Michigan Southern) - JRL 1846 - v0.22
-- The build script replaces {{NAME}} with the railroad's name.

BANK_GUID = 'b539bd'
CONFIRM_SECONDS = 4

-- Same look as the buttons on The Bank: tan, ink text, and a red
-- confirm state like its YES button. The Bank is scaled 2.73 and this board
-- 3.11, so a button scale of 0.28 * 2.73 / 3.11 makes them the same size.
TAN = {0.89, 0.84, 0.74}
INK = {0.15, 0.12, 0.09}
WHITE = {1, 1, 1}
CONFIRM_RED = {170/255, 0, 0}
BUTTON_SCALE = 0.28 * 2.73 / 3.11
DISABLED_GREY = {150/255, 150/255, 150/255}

-- The Bank turns the PHASE III button off until the game is set up
phaseEnabled = true

-- The parameters a button is drawn with now: a disabled PHASE III button has
-- no size (no background, no clicks) and grey text
local function shownButton(name)
  local button = buttonParameters[name]
  if name ~= 'phaseButton' or phaseEnabled then return button end
  local shown = {}
  for key, value in pairs(button) do shown[key] = value end
  shown.width, shown.height, shown.font_color = 0, 0, DISABLED_GREY
  return shown
end

function onLoad()
  for _, name in ipairs({'header', 'nameLabel', 'moneyLabel', 'statusLabel', 'phaseButton'}) do
    self.createButton(shownButton(name))
  end
end

-- Called by The Bank: false until the game is set up
function setEnabled(value)
  phaseEnabled = value[1] == true
  self.editButton(shownButton('phaseButton'))
end

-- Called by The Bank when the treasury changes
function updateTreasury(value)
  buttonParameters.moneyLabel.label = '[b]$' .. value[1] .. '[/b]'
  self.editButton(buttonParameters.moneyLabel)
end

-- Called by The Bank: '' while running, 'BOUGHT BY PR' or 'CLOSED' after
function setStatus(value)
  buttonParameters.statusLabel.label = value[1] == '' and '' or '[b]' .. value[1] .. '[/b]'
  self.editButton(buttonParameters.statusLabel)
end

-- PHASE III needs two clicks: the first asks for confirmation
local confirming = false

local function showPhaseButton(confirm)
  local button = buttonParameters.phaseButton
  if confirm then
    button.label, button.color, button.font_color, button.font_size = 'CONFIRM\nPHASE III?', CONFIRM_RED, {1, 1, 1}, 120
  else
    button.label, button.color, button.font_color, button.font_size = 'PHASE III', TAN, INK, 150
  end
  self.editButton(shownButton('phaseButton'))
end

function phaseButtonClick(obj, playerColor)
  if not phaseEnabled then return end
  if not confirming then
    confirming = true
    showPhaseButton(true)
    Wait.time(function()
      if confirming then
        confirming = false
        showPhaseButton(false)
      end
    end, CONFIRM_SECONDS)
    return
  end
  confirming = false
  showPhaseButton(false)
  local bank = getObjectFromGUID(BANK_GUID)
  if bank ~= nil then bank.call('startPhaseIII', {playerColor}) end
end

function noFunction()
end

buttonParameters = {
  header = {index=0, label='', click_function='noFunction', function_owner=self, position={0, 0.1, -0.815}, width=1390, height=116, font_size=50, color=INK, hover_color=INK, press_color=INK},
  -- Starts at the left edge of the header, like the seats' title
  nameLabel = {index=1, label='[b]{{NAME}}[/b]', click_function='noFunction', function_owner=self, position={-1.38 + #'{{NAME}}' * 0.05, 0.11, -0.815}, width=0, height=0, font_size=90, color={1, 1, 1}, font_color=WHITE},
  moneyLabel = {index=2, label='$', click_function='noFunction', function_owner=self, position={1.15, 0.11, -0.815}, width=0, height=0, font_size=90, color={1, 1, 1}, font_color=WHITE},
  statusLabel = {index=3, label='', click_function='noFunction', function_owner=self, position={0, 0.1, 0}, width=0, height=0, font_size=150, color={1, 1, 1}, font_color={170/255, 0, 0}},
  phaseButton = {index=4, label='PHASE III', click_function='phaseButtonClick', function_owner=self, position={1.05, 0.1, 0.8}, width=1000, height=400, font_size=150, color=TAN, font_color=INK, scale={BUTTON_SCALE, BUTTON_SCALE, BUTTON_SCALE},
    tooltip='Start phase III: close the independent railroads nobody bought and return their money to the bank. Click twice to confirm.'},
}
