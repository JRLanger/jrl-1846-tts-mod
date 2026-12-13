-- Player board (Seat {{N}}) - JRL 1846 - v0.23
-- The build script replaces {{N}} with the seat number.

-- The title shows the seated player's name, set by Global.lua; nothing to save
function onLoad()
  buttonParameters.seatLabel.label = 'Seat {{N}}'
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

-- Longest player name that fits beside 'Seat N - ' without reaching the money
NAME_LENGTH = 13

-- Called by Global.lua with the name of the player sitting in this seat's
-- colour, or nil for an empty seat. parameters[1] is the name.
function setPlayerName(parameters)
  local name = parameters and parameters[1]
  local label = 'Seat {{N}}'
  if name ~= nil and name ~= '' then
    if #name > NAME_LENGTH then name = name:sub(1, NAME_LENGTH - 1):gsub('%s+$', '') .. '…' end
    label = label .. ' - ' .. name
  end
  buttonParameters.seatLabel.label = label
  self.editButton(buttonParameters.seatLabel)
end

function noFunction()
end

buttonParameters = {
  seatLabel = {index=0, label='Seat {{N}}', click_function='noFunction', function_owner=self, position={-0.45, 0.1, -0.8}, width=0, height=0, font_size=200, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}, scale={0.5,0.5,0.5}},
  moneyLabel = {index=1, label='$', click_function='noFunction', function_owner=self, position={1.15, 0.1, -0.8}, width=0, height=0, font_size=200, color={1, 1, 1}, font_color={32/255, 32/255, 32/255}, scale={0.5,0.5,0.5}},
  sharesLabel = {index=2, label='', click_function='noFunction', function_owner=self, position={1.15, 0.1, -0.25}, width=0, height=0, alignment=2, font_size=100, color={1, 1, 1}, font_color={0/255, 0/255, 0/255}, scale={0.5,0.5,0.5}},
}

