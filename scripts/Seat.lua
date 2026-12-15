-- Player board (Seat {{N}}) - JRL 1846 - v0.23
-- The build script replaces {{N}} with the seat number.

-- The title shows the seated player's name, set by Global.lua; nothing to save
function onLoad()
  setTitle('[b]Seat {{N}}[/b]', #'Seat {{N}}')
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
-- list.header is the certificate line ('Certificates 9/12'); list.over is
-- true when the seat is over a limit, item.over marks a share line over the
-- holding limit and list.holding is that limit in percent (60 or 70).
-- Lines stay short: a share card often lies at the top right of the board.
OVER_RED = {170/255, 0, 0}
INK = {0.15, 0.12, 0.09}   -- the Bank's text and header band (Bank.lua, section 1)
WHITE = {1, 1, 1}
-- TTS centres a label's text on its position, whatever the alignment. The
-- lines are right-aligned, and the label moves left by half its width, so
-- every line ends at RIGHT_EDGE: under the right edge of the money ('$240').
-- Measured in TTS: a character of this label is about CHAR_WIDTH wide.
RIGHT_EDGE = 1.33
CHAR_WIDTH = 0.049

function setShares(list)
  local lines = {}
  if list.header ~= nil then table.insert(lines, list.header) end
  for _, item in ipairs(list) do
    table.insert(lines, shareText(item.count, item.name) .. (item.over and (' >' .. (list.holding or 60) .. '%') or ''))
  end
  local label, longest = '', 0
  for _, line in ipairs(lines) do
    label = label .. line .. '\n'
    longest = math.max(longest, #line)
  end
  if #lines > 0 then
    buttonParameters.sharesLabel.position = {RIGHT_EDGE - longest * CHAR_WIDTH / 2, 0.1, -0.60 + 0.05 * #lines}
  end
  buttonParameters.sharesLabel.label = label
  buttonParameters.sharesLabel.font_color = list.over and OVER_RED or INK
  self.editButton(buttonParameters.sharesLabel)
end

function updateTreasury(value)
  buttonParameters.moneyLabel.label = '[b]$' .. value[1] .. '[/b]'
  self.editButton(buttonParameters.moneyLabel)
end

-- The title starts at the left edge of the header: the label is centred on
-- its position, so it moves right by half its width. Measured in TTS: a
-- character of the title is about TITLE_CHAR_WIDTH wide.
TITLE_LEFT = -1.38
TITLE_CHAR_WIDTH = 0.084

function setTitle(label, length)
  buttonParameters.seatLabel.label = label
  buttonParameters.seatLabel.position = {TITLE_LEFT + length * TITLE_CHAR_WIDTH / 2, 0.11, -0.815}
end

-- Longest player name that fits beside 'Seat N - ' without reaching the money
NAME_LENGTH = 13

-- Called by Global.lua with the name of the player sitting in this seat's
-- colour, or nil for an empty seat. parameters[1] is the name.
function setPlayerName(parameters)
  local name = parameters and parameters[1]
  local label, length = '[b]Seat {{N}}[/b]', #'Seat {{N}}'
  if name ~= nil and name ~= '' then
    if #name > NAME_LENGTH then name = name:sub(1, NAME_LENGTH - 1):gsub('%s+$', '') .. '…' end
    label = label .. '  ' .. name
    length = length + 2 + #name     -- TTS counts characters, not bytes
  end
  setTitle(label, length)
  self.editButton(buttonParameters.seatLabel)
end

function noFunction()
end

buttonParameters = {
  header = {index=0, label='', click_function='noFunction', function_owner=self, position={0, 0.1, -0.815}, width=2780, height=232, font_size=100, color=INK, hover_color=INK, press_color=INK, scale={0.5,0.5,0.5}},
  seatLabel = {index=1, label='Seat {{N}}', click_function='noFunction', function_owner=self, position={-0.45, 0.11, -0.815}, width=0, height=0, font_size=180, color={1, 1, 1}, font_color=WHITE, scale={0.5,0.5,0.5}},
  moneyLabel = {index=2, label='$', click_function='noFunction', function_owner=self, position={1.15, 0.11, -0.815}, width=0, height=0, font_size=180, color={1, 1, 1}, font_color=WHITE, scale={0.5,0.5,0.5}},
  sharesLabel = {index=3, label='', click_function='noFunction', function_owner=self, position={1.15, 0.1, -0.25}, width=0, height=0, alignment=4, font_size=100, color={1, 1, 1}, font_color=INK, scale={0.5,0.5,0.5}},
}

