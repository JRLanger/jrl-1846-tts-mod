-- Company charter (B&O, C&O, ER, GT, IC, NY, PR) - JRL 1846 - v0.26
-- The same script runs on all seven company boards.

INK = {0.15, 0.12, 0.09}   -- the Bank's text color (Bank.lua, section 1)
treasury, shares = 0, 0

function onLoad()
  self.createButton(buttonParameters.treasuryLabel)
end

-- One line under the printed 'Treasury': '$290   3 shares'
local function showTreasury()
  local label = '[b]$' .. treasury .. '[/b]'
  if shares > 0 then label = label .. '   ' .. shares .. (shares == 1 and ' share' or ' shares') end
  buttonParameters.treasuryLabel.label = label
  self.editButton(buttonParameters.treasuryLabel)
end

function updateTreasury(value)
  treasury = value[1]
  showTreasury()
end

-- Called by The Bank when the shares the company owns change.
-- list is {{name = 'PR', count = 2}} or {} when the company owns none.
function setShares(list)
  shares = #list > 0 and list[1].count or 0
  showTreasury()
end

function noFunction()
end

buttonParameters = {
  treasuryLabel = {index=0, label='$', click_function='noFunction', function_owner=self, position={0.77, 0.1, -0.4}, width=0, height=0, font_size=135, color={1, 1, 1}, font_color=INK, scale={0.5,0.5,0.5}},
}
