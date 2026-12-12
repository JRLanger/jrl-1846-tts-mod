-- Player board (Seat {{N}}) - JRL 1846 - v0.15
-- The build script replaces {{N}} with the seat number.

function onSave() --Runs every time the game creates an undo/redo point or a save
  return JSON.encode({label = buttonParameters.seatLabel.label})
end

function onLoad(saved_data) --Runs on load or on undo/redo being used
  if saved_data ~= "" and saved_data ~= nil then
    local loaded_data = JSON.decode(saved_data)
    buttonParameters.seatLabel.label = loaded_data.label
  else
    buttonParameters.seatLabel.label = 'Seat {{N}}'
  end
  local ordered = {}
  for _, parameters in pairs(buttonParameters) do table.insert(ordered, parameters) end
  table.sort(ordered, function(a, b) return a.index < b.index end)
  for _, parameters in ipairs(ordered) do self.createButton(parameters) end
end

-- '1 PR share', '2 PR shares'
local function shareText(count, name)
  if count == 1 then return '1 ' .. name .. ' share' end
  return count .. ' ' .. name .. ' shares'
end

-- Called by The Bank when the shares on this board change.
-- list is {{name = 'PR', count = 3}, ...}, only companies with shares.
function setShares(list)
  local label = ''
  for _, item in ipairs(list) do
    label = label .. shareText(item.count, item.name) .. '\n'
  end
  if #list > 0 then
    buttonParameters.sharesLabel.position = {1.15, 0.1, -0.60 + 0.05 * #list}
  end
  buttonParameters.sharesLabel.label = label
  self.editButton(buttonParameters.sharesLabel)
end

function updateTreasury(value)
  buttonParameters.moneyLabel.label = '$' .. value[1]
  self.editButton(buttonParameters.moneyLabel)
end

function changeName()
  self.createInput(seatInput)
  buttonParameters.seatLabel.label = ''
  self.editButton(buttonParameters.seatLabel)
end

function input_func(obj, color, input, stillEditing)
  if not stillEditing then
    if input ~= 'Seat {{N}}' then
      buttonParameters.seatLabel.label = 'S{{N}} - ' .. input
    else
      buttonParameters.seatLabel.label = 'Seat {{N}}'
    end
    self.editButton(buttonParameters.seatLabel)
    self.removeInput(0)
  end
end

function noFunction()
end

buttonParameters = {
  seatLabel = {index=0, label='Seat {{N}}', click_function='noFunction', function_owner=self, position={-0.45, 0.1, -0.8}, width=0, height=0, font_size=200, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}, scale={0.5,0.5,0.5}},
  moneyLabel = {index=1, label='$', click_function='noFunction', function_owner=self, position={1.15, 0.1, -0.8}, width=0, height=0, font_size=200, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}, scale={0.5,0.5,0.5}},
  seatButton = {index=2, label='', click_function='changeName', function_owner=self, position={-0.45, 0.1, -0.8}, width=950, height=200, font_size=200, color={1, 1, 1, 0}, font_color={32/255, 32/255, 32/255}, tooltip = 'Click to enter Player name', scale={0.5,0.5,0.5}},
  sharesLabel = {index=3, label='', click_function='noFunction', function_owner=self, position={1.15, 0.1, -0.25}, width=0, height=0, alignment=2, font_size=100, color={1, 1, 1}, font_color={0/255, 0/255, 0/255}, scale={0.5,0.5,0.5}},
}

seatInput = {value='Seat {{N}}', label='Seat {{N}} Player Name', input_function='input_func', function_owner=self, position={-0.45, 0.1, -0.76}, width=900, height=180, font_size=100}
