-- Global script - JRL 1846 - v0.23
-- Sets up the table for the number of players (rulebook sections 2 and 3, and
-- Tom Lehmann's two player variant). The Bank calls setupTable once, when the
-- players pick the number of players on a table that is not set up yet.
-- The money and the game log stay in The Bank (Bank.lua).
--
-- The setup runs as a slow sequence of steps, so players can follow it: each
-- step moves its pieces smoothly, then writes a line in the Bank's log and
-- on screen.
--
-- What setupTable does:
--   * puts the seat boards not in use away and spreads the others along the table
--   * removes privates and corporations at random, by group (rule 2.3);
--     a removed corporation leaves a grey token on its home city
--     (and, with 2 players, a grey blocking token in a second city)
--   * closes up the charter grid
--   * removes trains down to the counts printed on the map (rule 2.4)
--   * seating draw: shuffles the seated players into seats 1 to N and gives
--     the Priority Deal to seat 1 (rule 2.1); without exactly N seated
--     players it leaves them and gives the Priority Deal to a random seat
--   * 3-5 players: shuffles the privates in play with one player card per
--     player into a face-down draft deck (rule 2.5), then runs the draft
--     (rule 3, see "Private draft" below)
--   * 2 players: leaves the privates face up, in one row
-- Removed pieces go into the "Removed at setup" bag, not out of the game.

----------------------------------------------------------------------------
-- Pieces, by GUID (build.py checks that each one is in the save)
----------------------------------------------------------------------------

REMOVED_BAG = 'ba9001'

-- home and blocking are map spots {x, z}: the home city circle (the one with
-- the corporation's logo) and, for the two player variant, the blocking city.
CORPORATIONS = {
  ['B&O'] = {charter = '69f0bf', zone = 'ac5e99', shares = '9f6c6c', supply = 'c6eb22',
             tokens = {'b0a001', 'b0a002', 'b0a003', 'b0a004'},
             home = {2.93, 1.24}, homeCity = 'Wheeling', blocking = {-5.12, -1.15}, blockingCity = 'Cincinnati'},
  ['C&O'] = {charter = '5c9deb', zone = '15e5d5', shares = '482be2', supply = 'fc8e1c',
             tokens = {'d93057', 'f3c2d9', '91812e', 'c89def'},
             home = {-2.51, -2.44}, homeCity = 'Huntington', blocking = {-5.12, -1.15}, blockingCity = 'Cincinnati'},
  ER      = {charter = '755642', zone = '3168d5', shares = 'a79b60', supply = 'c88e6c',
             tokens = {'30e3b2', 'bc8660', '4104b0', '5e6378'},
             home = {5.18, 6.17}, homeCity = 'Salamanca', blocking = {3.92, 7.38}, blockingCity = 'Erie'},
  GT      = {charter = 'e229e0', zone = 'b1cba2', shares = '1975ad', supply = 'dd21b8',
             tokens = {'ac81a2', '99c8d1', '1ba70e'},
             home = {-1.16, 12.72}, homeCity = 'Port Huron', blocking = {-3.20, 8.48}, blockingCity = 'Toledo'},
  IC      = {charter = '12f343', zone = 'a0f3db', shares = '8b17b5', supply = 'f643ef',
             tokens = {'8a4d53', '4a8648', '75e6db', 'ba5871'},
             home = {-17.99, -6.74}, homeCity = 'Cairo', blocking = {-12.52, 0.82}, blockingCity = 'Terre Haute'},
  NY      = {charter = 'ae2232', zone = '2216e5', shares = 'bee6e3', supply = '278d54',
             tokens = {'8d9226', '182dd8', 'b7f1ed', '92f87a'},
             home = {3.47, 8.18}, homeCity = 'Erie', blocking = {0.96, 6.76}, blockingCity = 'Cleveland'},
  PR      = {charter = '8da37d', zone = '80566d', shares = '81fd22', supply = '64aa09',
             tokens = {'de813b', '193971', '2e3fbd', '61d506', '6f70d7'},
             home = {3.93, 3.71}, homeCity = 'Homewood', blocking = {-6.98, 6.78}, blockingCity = 'Fort Wayne'},
}

-- Charter grid on the left of the map (same numbers as layout.py): two
-- columns, filled row by row in this order; Big 4 and Michigan Southern sit
-- in the row under the last charter.
CHARTER_ORDER = {'NY', 'IC', 'GT', 'B&O', 'C&O', 'ER', 'PR'}
CHARTER_COLUMNS = {-40.0, -29.5}
CHARTER_ROW0_Z = 19.95
CHARTER_PITCH = 7.0
-- Independent boards by column; home is the printed token circle on the map.
INDEPENDENT_BOARDS = {
  {name = 'Big 4', board = '231f80', train = '5c5afc', token = '92e068', home = {-10.47, 1.42}},   -- Indianapolis (G9)
  {name = 'Michigan Southern', board = '36b3f7', train = '94f183', token = '45a20f', home = {-3.02, 10.41}},   -- Detroit (C15)
}

-- Private company cards. tokens: markers that go with the card.
PRIVATES = {
  ['Little Miami'] = {card = 'ae0418'},
  ['Boomtown'] = {card = 'ae0419', tokens = {'ae0420', 'ae0421'}},
  ['Big 4']                       = {card = 'd44637'},
  ['Michigan Southern']           = {card = 'e5ffba'},
  ['Chicago and Western Indiana'] = {card = '0b55c4'},
  ['Mail Contract']               = {card = '4a6215'},
  ['Steamboat Company']           = {card = '9b78bd', tokens = {'91f9d9', '590e53'}},
  ['Meat Packing Company']        = {card = '4cfc24', tokens = {'0d5d21', 'f89b95'}},
  ['Tunnel Blasting Company']     = {card = '045d33'},
  ['Lake Shore Line']             = {card = 'e7b9ac'},
  ['Michigan Central']            = {card = 'ccde9a'},
  ['Ohio & Indiana']              = {card = 'c3c9ad'},
}
ALWAYS_IN = {'Big 4', 'Michigan Southern', 'Chicago and Western Indiana', 'Mail Contract'}
-- The row under the map with the blue square and orange circle privates, in table order
GROUP_ROW = {'Boomtown', 'Steamboat Company', 'Meat Packing Company', 'Tunnel Blasting Company',
             'Lake Shore Line', 'Michigan Central', 'Ohio & Indiana', 'Little Miami'}

PLAYER_CARDS = {'50cd9e', 'd643a3', 'a7faec', '2d90aa', '3a70bf'}   -- Player Card 1-5
PRIORITY_DEAL = '9dbf1b'
SEAT_BOARDS = {'dbf0d5', '1bcbb3', '78805b', '3f5103', '28fb48'}
SEAT_ZONES = {'1bcaf0', '90cb08', '91956e', 'fd9fc1', 'f282f1'}
SEAT_COLORS = {'White', 'Red', 'Green', 'Yellow', 'Blue'}   -- player hand of each seat
-- Colors players pass through while the seating draw swaps them around
SPARE_COLORS = {'Brown', 'Orange', 'Teal', 'Purple', 'Pink'}
-- The 5 seats fill the table edge at 21.3 apart; fewer seats share the same length
TABLE_LENGTH = 5 * 21.3
BANK = 'b539bd'

-- Train decks (phase I-IV) and the cards each one keeps, by number of players.
-- The save holds the 5 player game (7, 6, 5, 6). Phase IV is unlimited with
-- 3-5 players; the two player variant has only 4.
TRAIN_DECKS = {'7b3479', 'a30b56', '1df6a8', 'efb4b9'}
TRAIN_COUNTS = {
  [2] = {5, 5, 3, 4},
  [3] = {5, 4, 3, 6},
  [4] = {6, 5, 4, 6},
  [5] = {7, 6, 5, 6},
}

-- Second-edition setup groups (rule 2.3)
ORANGE = {'Little Miami', 'Lake Shore Line', 'Michigan Central', 'Ohio & Indiana'}
BLUE = {'Boomtown', 'Steamboat Company', 'Meat Packing Company', 'Tunnel Blasting Company'}
GREEN = {'C&O', 'ER', 'PR'}
REMOVE_PRIVATES = {[2] = 2, [3] = 3, [4] = 2, [5] = 1}
REMOVE_CORPORATIONS = {[3] = 2, [4] = 1, [5] = 0}
-- Two player variant: keep two privates from each group, one corporation from each of these
TWO_PLAYER_GROUP_A = {'GT', 'NY', 'ER', 'PR'}
TWO_PLAYER_GROUP_B = {'B&O', 'C&O', 'IC'}

DRAFT_SPOT = {-2.33, -14.68}   -- centre of the private rows under the map
-- The seat boards sit on the raised table rim; the Priority Deal goes on the
-- felt just in front of the seat
PRIORITY_DEAL_Z = -21.8
MAP_Y = 1.2                    -- drop height for tokens on the map
INACTIVE_TINT = {0.45, 0.45, 0.45}   -- tokens of removed corporations

-- Pace of the setup, in seconds
STEP_DELAY = 2.0     -- between steps
MOVE_TIME = 1.2      -- for a piece to glide to its spot before it goes in the bag
STAGGER = 0.25       -- between pieces of the same step

----------------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------------

function onSave()
  if draft == nil or not (draft.active or draft.waiting) then return '' end
  return JSON.encode({draft = draft})
end

-- Seat board titles show who sits in each seat's colour
function refreshSeatNames()
  local seated = {}
  for _, color in ipairs(getSeatedPlayers and getSeatedPlayers() or {}) do seated[color] = true end
  for seat, guid in ipairs(SEAT_BOARDS) do
    local board = getObjectFromGUID(guid)
    if board ~= nil then
      local color = SEAT_COLORS[seat]
      local name = seated[color] and Player[color] and Player[color].steam_name or nil
      board.call('setPlayerName', {name})
    end
  end
end

-- TTS events: names follow players sitting down, leaving and changing colour
-- (a frame later, once TTS has updated the seats)
function onPlayerChangeColor() Wait.frames(refreshSeatNames, 1) end
function onPlayerConnect() Wait.frames(refreshSeatNames, 1) end
function onPlayerDisconnect() Wait.frames(refreshSeatNames, 1) end

function onLoad(savedData)
  Wait.frames(refreshSeatNames, 1)
  if savedData ~= nil and savedData ~= '' then
    local saved = JSON.decode(savedData)
    if saved ~= nil and saved.draft ~= nil and saved.draft.active then
      draft = saved.draft
      Wait.time(resumeDraft, 1)
    elseif saved ~= nil and saved.draft ~= nil and saved.draft.waiting then
      draft = saved.draft
      Wait.time(showDraftWaiting, 1)
    end
  end
end

-- Picks count items at random from list. Returns picked, kept (both in list order).
function pickRandom(list, count)
  local order = {}
  for i = 1, #list do order[i] = i end
  for i = #order, 2, -1 do
    local j = math.random(i)
    order[i], order[j] = order[j], order[i]
  end
  local chosen = {}
  for i = 1, count do chosen[order[i]] = true end
  local picked, kept = {}, {}
  for i, item in ipairs(list) do
    table.insert(chosen[i] and picked or kept, item)
  end
  return picked, kept
end

-- A copy of list in random order
function shuffled(list)
  local copy = {}
  for i, item in ipairs(list) do copy[i] = item end
  for i = #copy, 2, -1 do
    local j = math.random(i)
    copy[i], copy[j] = copy[j], copy[i]
  end
  return copy
end

local function contains(list, item)
  for _, value in ipairs(list) do
    if value == item then return true end
  end
  return false
end

local function join(list)
  if #list <= 1 then return list[1] or '' end
  return table.concat(list, ', ', 1, #list - 1) .. ' and ' .. list[#list]
end

-- Tells the players: a line in the Bank's log and a message on screen
local function announce(line)
  broadcastToAll(line, {1, 1, 1})
  local bank = getObjectFromGUID(BANK)
  if bank ~= nil then bank.call('setupLog', {line}) end
end

local function object(guid)
  local found = getObjectFromGUID(guid)
  if found == nil then announce('Setup: piece ' .. guid .. ' is missing, skipped') end
  return found
end

local function bagSpot(height)
  local bag = getObjectFromGUID(REMOVED_BAG)
  if bag == nil then return nil end
  local p = bag.getPosition()
  return {p.x, p.y + (height or 3), p.z}
end

CRUISE_Y = 4     -- pieces cross the table at this height, above every board and piece
HOVER_Y = 6      -- the pieces of a board that moves wait here while it crosses

-- Moves a piece without touching anything on the way: locked (so nothing
-- pushes it and it pushes nothing), up, across at CRUISE_Y, down to (x, y, z).
-- Sliding along the table pushed boards and tokens out of place. Then the
-- piece gets its lock back and after() runs.
local function travel(piece, x, y, z, rotation, after)
  local wasLocked = piece.getLock()
  local from = piece.getPosition()
  piece.setLock(true)
  piece.setPositionSmooth({from.x, CRUISE_Y, from.z}, false, false)
  Wait.time(function()
    piece.setPositionSmooth({x, CRUISE_Y, z}, false, false)
    if rotation ~= nil then piece.setRotationSmooth(rotation, false, false) end
    Wait.time(function()
      piece.setPositionSmooth({x, y, z}, false, false)
      Wait.time(function()
        piece.setLock(wasLocked)
        if after ~= nil then after() end
      end, MOVE_TIME)
    end, MOVE_TIME)
  end, MOVE_TIME)
end

-- Takes a piece over the table to the Removed at setup bag, then puts it in.
-- delay: seconds to wait before it starts moving.
local function stow(guid, delay)
  local piece = object(guid)
  if piece == nil then return end
  Wait.time(function()
    local spot = bagSpot()
    if spot == nil then return end
    travel(piece, spot[1], spot[2], spot[3], nil, function()
      piece.setLock(false)   -- the seat boards are locked
      local bag = getObjectFromGUID(REMOVED_BAG)
      if bag ~= nil then bag.putObject(piece) end
    end)
  end, delay or 0)
end

local function stowAll(guids)
  for i, guid in ipairs(guids) do stow(guid, (i - 1) * STAGGER) end
end

local function glide(piece, x, y, z, rotation)
  piece.setPositionSmooth({x, y, z}, false, false)
  if rotation ~= nil then piece.setRotationSmooth(rotation, false, false) end
end

local function placeToken(guid, spot, tint)
  local token = object(guid)
  if token == nil then return end
  if tint ~= nil then token.setColorTint(tint) end
  travel(token, spot[1], MAP_Y, spot[2], {0, 180, 0})
end

-- Rule 3.23: an independent's token goes on the map when a player owns it:
-- Big 4 on Indianapolis (G9), Michigan Southern on Detroit (C15). The Bank
-- calls this when it gives the starting treasury, so an independent nobody
-- bought keeps its token on its board. parameters[1] is the name.
function placeIndependentToken(parameters)
  for _, independent in ipairs(INDEPENDENT_BOARDS) do
    if independent.name == parameters[1] then placeToken(independent.token, independent.home) end
  end
end

-- The map, in table coordinates (layout.py): markers on it stay where they are
MAP_AREA = {x0 = -21.48, x1 = 16.82, z0 = -9.97, z1 = 23.07}
-- Where a private's markers go, from the centre of its card (a card lies
-- sideways, 3.06 x 2.14): side by side on its lower half
MARKER_OFFSETS = {{-0.7, -0.45}, {0.7, -0.45}}
MARKER_LIFT = 0.3   -- markers drop onto the card from this height above it

function onMap(position)
  return position.x >= MAP_AREA.x0 and position.x <= MAP_AREA.x1
    and position.z >= MAP_AREA.z0 and position.z <= MAP_AREA.z1
end

-- The Bank calls this when a private's card stays on a new player board or
-- charter. Its markers go onto the card, except markers on the map: a player
-- already placed those. parameters: private name, GUID of the board (used if
-- the card is inside a deck and cannot be found).
function movePrivateMarkers(parameters)
  local private = PRIVATES[parameters[1]]
  if private == nil or private.tokens == nil then return end
  local anchor = getObjectFromGUID(private.card) or getObjectFromGUID(parameters[2] or '')
  if anchor == nil then return end
  local a = anchor.getPosition()
  for i, guid in ipairs(private.tokens) do
    local token = getObjectFromGUID(guid)
    local offset = MARKER_OFFSETS[i] or MARKER_OFFSETS[1]
    if token ~= nil and not onMap(token.getPosition()) then
      travel(token, a.x + offset[1], a.y + MARKER_LIFT, a.z + offset[2])
    end
  end
end

-- Rule 5.34: a launched corporation's home token (its first token, on the
-- charter) goes on its home city. The Bank calls this when the President
-- certificate first stays on a seat board. A token already on the map stays.
-- parameters[1] is the corporation's name.
function placeHomeToken(parameters)
  local corporation = CORPORATIONS[parameters[1]]
  if corporation == nil then return end
  local token = getObjectFromGUID(corporation.tokens[1])
  if token == nil or onMap(token.getPosition()) then return end
  placeToken(corporation.tokens[1], corporation.home)
  announce(parameters[1] .. ' launched: its home token goes on ' .. corporation.homeCity)
end

-- Round marker spots on the round circles, measured on the map image:
-- Stock Round, OR 1, OR 2. The Bank calls moveRoundMarker({round}).
ROUND_MARKER = 'b0820d'
ROUND_SPOTS = {{-5.55, -5.75}, {-3.88, -4.78}, {-3.88, -6.72}}

function moveRoundMarker(parameters)
  local spot = ROUND_SPOTS[parameters[1]]
  local marker = getObjectFromGUID(ROUND_MARKER)
  if spot == nil or marker == nil then return end
  marker.setPositionSmooth({spot[1], MAP_Y, spot[2]}, false, false)
end

-- Phase marker spots, on the circles over the train boxes (layout.py)
PHASE_MARKER = '18e8a9'
PHASE_SPOTS = {{-1.11, -4.15}, {3.40, -4.15}, {7.91, -4.15}, {12.42, -4.15}}
-- Train cards that phase out: the I trains in phase III, the II trains in IV
PHASED_TRAINS = {
  [3] = {['2 Train'] = true, ['Big 4 2-train'] = true, ['Michigan Southern 2-train'] = true},
  [4] = {['3/5 or 4 Train'] = true},
}

-- The card with this GUID: fn(card), also when it is inside a deck
local function withCard(guid, fn)
  local card = getObjectFromGUID(guid)
  if card ~= nil then fn(card) return end
  for _, deck in ipairs(getAllObjects()) do
    if deck.type == 'Deck' then
      for _, inside in ipairs(deck.getObjects()) do
        if inside.guid == guid then
          local p = deck.getPosition()
          deck.takeObject({guid = guid, position = {p.x, p.y + 2, p.z}, smooth = false, callback_function = fn})
          return
        end
      end
    end
  end
end

local function putAway(piece)
  local spot = bagSpot()
  if spot == nil then return end
  travel(piece, spot[1], spot[2], spot[3], nil, function()
    piece.setLock(false)
    local bag = getObjectFromGUID(REMOVED_BAG)
    if bag ~= nil then bag.putObject(piece) end
  end)
end

-- Turns a phased out train sideways. From a deck it lands beside the others.
local function turnSideways(guid)
  local loose = getObjectFromGUID(guid) ~= nil
  withCard(guid, function(card)
    local r, p = card.getRotation(), card.getPosition()
    if not loose then card.setPositionSmooth({p.x, p.y, p.z - 1}, false, false) end
    card.setRotationSmooth({r.x, r.y + 90, r.z}, false, false)
  end)
end

-- The cards with these names: {guid, onCharter}, also inside decks
local function findTrains(names)
  local onCharter, found = {}, {}
  for _, corporation in pairs(CORPORATIONS) do
    local zone = getObjectFromGUID(corporation.zone)
    for _, o in ipairs(zone ~= nil and zone.getObjects() or {}) do onCharter[o.getGUID()] = true end
  end
  for _, o in ipairs(getAllObjects()) do
    if o.type == 'Card' and names[o.getName()] then
      table.insert(found, {guid = o.getGUID(), onCharter = onCharter[o.getGUID()] == true})
    elseif o.type == 'Deck' then
      for _, inside in ipairs(o.getObjects()) do
        if names[inside.name] then table.insert(found, {guid = inside.guid, onCharter = onCharter[o.getGUID()] == true}) end
      end
    end
  end
  return found
end

-- The Bank calls this when a phase begins (rule 9). parameters: phase;
-- closed, the names of the independents nobody bought; keepMail, true when a
-- corporation owns the Mail Contract.
--   III: the privates go into the bag (their markers stay), with the train
--        and token of a closed independent; the 2 trains turn sideways
--   IV:  the markers and the 2 trains go into the bag; the II trains turn
-- A phased out train that no corporation owns goes into the bag at once.
function changePhase(parameters)
  local phase = parameters.phase
  local marker = getObjectFromGUID(PHASE_MARKER)
  if marker ~= nil then travel(marker, PHASE_SPOTS[phase][1], MAP_Y, PHASE_SPOTS[phase][2]) end
  local away, sideways = {}, {}
  if phase == 3 then
    for name, private in pairs(PRIVATES) do
      if name ~= 'Mail Contract' or not parameters.keepMail then table.insert(away, private.card) end
    end
    for _, independent in ipairs(INDEPENDENT_BOARDS) do
      if contains(parameters.closed, independent.name) then table.insert(away, independent.token) end
    end
  elseif phase == 4 then
    for _, private in pairs(PRIVATES) do
      for _, token in ipairs(private.tokens or {}) do table.insert(away, token) end
    end
    for _, train in ipairs(findTrains(PHASED_TRAINS[3])) do table.insert(away, train.guid) end
  end
  for _, train in ipairs(PHASED_TRAINS[phase] ~= nil and findTrains(PHASED_TRAINS[phase]) or {}) do
    local owned = train.onCharter
    for _, independent in ipairs(phase == 3 and INDEPENDENT_BOARDS or {}) do
      -- Bought, but its train was never moved to the corporation
      if independent.train == train.guid and not contains(parameters.closed, independent.name) then owned = true end
    end
    table.insert(owned and sideways or away, train.guid)
  end
  -- One after the other: a deck changes when a card leaves it
  for i, guid in ipairs(sideways) do Wait.time(function() turnSideways(guid) end, (i - 1) * STAGGER) end
  for i, guid in ipairs(away) do
    Wait.time(function() withCard(guid, putAway) end, (#sideways + i - 1) * STAGGER)
  end
end

-- The final scores (10.3), in a window for everyone. The Bank calls
-- showScores({scores = {{seat, name, cash, shares, privates, total, winner}}}),
-- best first. Each player closes it for themself.
SCORE_ROWS = 5
SCORE_PANEL_TOP, SCORE_ROW_HEIGHT = 150, 44   -- in UI pixels
scoreViewers = {}

function showScores(parameters)
  local scores = parameters.scores
  for i = 1, SCORE_ROWS do
    local score, row = scores[i], 'score' .. i
    UI.setAttribute(row, 'active', score ~= nil and 'true' or 'false')
    if score ~= nil then
      local player = Player[SEAT_COLORS[score.seat]]
      local name = player ~= nil and player.seated and player.steam_name or nil
      UI.setAttribute(row, 'color', score.winner and '#D99900' or '#EFE9DC')
      UI.setValue(row .. 'Name', score.name .. (name ~= nil and ' - ' .. name or ''))
      UI.setValue(row .. 'Cash', '$' .. score.cash)
      UI.setValue(row .. 'Shares', '$' .. score.shares)
      UI.setValue(row .. 'Privates', score.privates > 0 and '$' .. score.privates or '-')
      UI.setValue(row .. 'Total', '$' .. score.total)
    end
  end
  scoreViewers = {'Grey', 'Black'}
  for _, color in ipairs(getSeatedPlayers()) do
    if not contains(scoreViewers, color) then table.insert(scoreViewers, color) end
  end
  UI.setAttribute('scorePanel', 'height', tostring(SCORE_PANEL_TOP + #scores * SCORE_ROW_HEIGHT))
  UI.setAttribute('scorePanel', 'visibility', table.concat(scoreViewers, '|'))
  UI.setAttribute('scorePanel', 'active', 'true')
end

function closeScores(player)
  for i = #scoreViewers, 1, -1 do
    if scoreViewers[i] == player.color then table.remove(scoreViewers, i) end
  end
  if #scoreViewers == 0 then
    UI.setAttribute('scorePanel', 'active', 'false')   -- an empty list would show it to everyone
  else
    UI.setAttribute('scorePanel', 'visibility', table.concat(scoreViewers, '|'))
  end
end

-- x of a seat when playerCount seats share the table edge evenly
function seatX(seat, playerCount)
  local pitch = TABLE_LENGTH / playerCount
  return (seat - (playerCount + 1) / 2) * pitch
end

----------------------------------------------------------------------------
-- Setup steps. Each returns the line that tells the players what it did.
----------------------------------------------------------------------------

function removeSeats(playerCount)
  local unused = {}
  for seat = playerCount + 1, #SEAT_BOARDS do
    table.insert(unused, 'Seat ' .. seat)
    local zone = getObjectFromGUID(SEAT_ZONES[seat])
    if zone ~= nil then zone.destruct() end
    local bank = getObjectFromGUID(BANK)
    if bank ~= nil then bank.call('setupRemoved', {'Seat ' .. seat}) end
  end
  local guids = {}
  for seat = playerCount + 1, #SEAT_BOARDS do table.insert(guids, SEAT_BOARDS[seat]) end
  stowAll(guids)
  -- The seats in play, and their players' hands, spread along the table edge
  for seat = 1, playerCount do
    local x = seatX(seat, playerCount)
    local board = object(SEAT_BOARDS[seat])
    if board ~= nil then
      local p = board.getPosition()
      Wait.time(function() glide(board, x, p.y, p.z) end, MOVE_TIME)
    end
    local player = Player ~= nil and Player[SEAT_COLORS[seat]] or nil
    if player ~= nil then
      local hand = player.getHandTransform()
      if hand ~= nil then
        hand.position.x = x
        player.setHandTransform(hand)
      end
    end
  end
  return 'Seats not in use put away: ' .. join(unused) .. '; seats 1 to ' .. playerCount .. ' spread along the table'
end

function removePrivate(name, group)
  local private = PRIVATES[name]
  local guids = {private.card}
  for _, token in ipairs(private.tokens or {}) do table.insert(guids, token) end
  stowAll(guids)
  return 'Removed ' .. name .. ' (' .. group .. ' group)'
end

-- Removes a corporation: one grey token on its home city (and one on its
-- blocking city with 2 players), everything else into the bag.
function removeCorporation(name, withBlocking)
  local corporation = CORPORATIONS[name]
  local bank = getObjectFromGUID(BANK)
  if bank ~= nil then bank.call('setupRemoved', {name}) end
  placeToken(corporation.tokens[1], corporation.home, INACTIVE_TINT)
  local used = 1
  local line = 'Removed ' .. name .. ': grey token on its home, ' .. corporation.homeCity
  if withBlocking then
    placeToken(corporation.tokens[2], corporation.blocking, INACTIVE_TINT)
    used = 2
    line = line .. '; grey token in ' .. corporation.blockingCity .. ' blocks it once the city is green'
  end
  local guids = {}
  for i = used + 1, #corporation.tokens do table.insert(guids, corporation.tokens[i]) end
  table.insert(guids, corporation.supply)
  table.insert(guids, corporation.shares)
  table.insert(guids, corporation.charter)
  local zone = getObjectFromGUID(corporation.zone)
  if zone ~= nil then zone.destruct() end
  Wait.time(function() stowAll(guids) end, MOVE_TIME)
  return line
end

PIECE_LIFT = 0.6   -- pieces land this much above where they were, and drop onto their board

-- Moves a board and the pieces on it so the board ends at (x, z): the pieces
-- rise and wait in the air, the board crosses and lands, then the pieces come
-- down onto it. (Sliding them together left pieces under boards.)
local function moveBoard(boardGuid, pieceGuids, x, z)
  local board = object(boardGuid)
  if board == nil then return end
  local from = board.getPosition()
  local dx, dz = x - from.x, z - from.z
  if math.abs(dx) < 0.01 and math.abs(dz) < 0.01 then return end
  -- Where each piece goes, read before anything moves
  local moves = {}
  for _, guid in ipairs(pieceGuids) do
    local piece = getObjectFromGUID(guid)
    if piece ~= nil then
      local p = piece.getPosition()
      table.insert(moves, {piece = piece, x = p.x + dx, y = p.y + PIECE_LIFT, z = p.z + dz})
    end
  end
  for _, move in ipairs(moves) do
    local p = move.piece.getPosition()
    move.wasLocked = move.piece.getLock()
    move.piece.setLock(true)
    move.piece.setPositionSmooth({p.x, HOVER_Y, p.z}, false, false)
  end
  Wait.time(function()
    travel(board, x, from.y, z, nil, function()
      for _, move in ipairs(moves) do move.piece.setPositionSmooth({move.x, HOVER_Y, move.z}, false, false) end
      Wait.time(function()
        for _, move in ipairs(moves) do move.piece.setPositionSmooth({move.x, move.y, move.z}, false, false) end
        Wait.time(function()
          for _, move in ipairs(moves) do move.piece.setLock(move.wasLocked) end
        end, MOVE_TIME)
      end, MOVE_TIME)
    end)
  end, MOVE_TIME)
end

-- After removals: the charters left fill the grid with no gaps
function closeCharterGaps(removedCorporations)
  local slot = 0
  for _, name in ipairs(CHARTER_ORDER) do
    if not contains(removedCorporations, name) then
      local c = CORPORATIONS[name]
      local column, row = slot % 2 + 1, math.floor(slot / 2)
      local pieces = {c.shares}
      for _, token in ipairs(c.tokens) do table.insert(pieces, token) end
      moveBoard(c.charter, pieces, CHARTER_COLUMNS[column], CHARTER_ROW0_Z - row * CHARTER_PITCH)
      slot = slot + 1
    end
  end
  local row = math.ceil(slot / 2)
  for column, independent in ipairs(INDEPENDENT_BOARDS) do
    moveBoard(independent.board, {independent.train, independent.token}, CHARTER_COLUMNS[column], CHARTER_ROW0_Z - row * CHARTER_PITCH)
  end
  return 'Charters closed up: ' .. slot .. ' corporations in play'
end

-- Takes the extra cards off the top of each train deck into the bag
function removeTrains(playerCount)
  local counts = TRAIN_COUNTS[playerCount]
  local delay = 0
  for phase, guid in ipairs(TRAIN_DECKS) do
    local deck = object(guid)
    local extra = 0
    if deck ~= nil then extra = deck.getQuantity() - counts[phase] end
    for _ = 1, extra do
      Wait.time(function()
        local spot = bagSpot(3)
        if spot == nil then return end
        deck.takeObject({
          position = spot,
          smooth = true,
          callback_function = function(card)
            Wait.time(function()
              local bag = getObjectFromGUID(REMOVED_BAG)
              if bag ~= nil then bag.putObject(card) end
            end, MOVE_TIME)
          end,
        })
      end, delay)
      delay = delay + STAGGER
    end
  end
  return 'Trains for ' .. playerCount .. ' players: ' .. counts[1] .. ' / ' .. counts[2] .. ' / ' .. counts[3] ..
    ' / ' .. (playerCount == 2 and '4' or 'unlimited')
end

function removePlayerCards(playerCount)
  local guids, numbers = {}, {}
  for i = playerCount + 1, #PLAYER_CARDS do
    table.insert(guids, PLAYER_CARDS[i])
    table.insert(numbers, tostring(i))
  end
  if playerCount == 2 then
    guids, numbers = PLAYER_CARDS, {}
  end
  stowAll(guids)
  if playerCount == 2 then return 'Player cards put away: no draft with 2 players' end
  return 'Player cards in play: 1 to ' .. playerCount .. ' (removed ' .. join(numbers) .. ')'
end

-- Seating draw (rule 2.1): the players at the table are shuffled into seats
-- 1 to playerCount, which is the play order. Returns true if it drew; when
-- the number of seated players is not playerCount it leaves everyone where
-- they are.
function seatingDraw(playerCount)
  local seated = {}
  for _, color in ipairs(getSeatedPlayers and getSeatedPlayers() or {}) do
    if color ~= 'Grey' and color ~= 'Black' then table.insert(seated, color) end
  end
  if #seated ~= playerCount then
    return false, 'No seating draw: ' .. #seated .. ' of ' .. playerCount .. ' players seated (all must sit down' ..
      ' before picking the number of players). Play order is the seat order'
  end
  -- A Player object belongs to a color, not to a person: track each person's color
  local drawn = shuffled(seated)   -- every player's color, in random order
  local current, names = {}, {}
  for seat, color in ipairs(drawn) do
    current[seat] = color
    names[seat] = 'Seat ' .. seat .. ' ' .. (Player[color].steam_name or color)
  end
  -- Move everyone out of the seat colors first, so no two players need the same color
  local targets = {}
  for seat = 1, playerCount do targets[SEAT_COLORS[seat]] = true end
  local free = {}
  local taken = {}
  for _, color in ipairs(seated) do taken[color] = true end
  for _, color in ipairs(SPARE_COLORS) do
    if not taken[color] then table.insert(free, color) end
  end
  for seat, color in ipairs(current) do
    if targets[color] then
      local spare = table.remove(free, 1)
      Player[color].changeColor(spare)
      current[seat] = spare
    end
  end
  Wait.time(function()
    for seat, color in ipairs(current) do Player[color].changeColor(SEAT_COLORS[seat]) end
  end, 0.5)
  return true, 'Seating draw (play order): ' .. join(names)
end

function givePriorityDeal(playerCount, firstSeat)
  local seat = firstSeat or math.random(playerCount)
  prioritySeat = seat
  local card = object(PRIORITY_DEAL)
  local board = object(SEAT_BOARDS[seat])
  if card ~= nil and board ~= nil then
    glide(card, seatX(seat, playerCount), 1.2, PRIORITY_DEAL_Z, {0, 90, 0})
  end
  if firstSeat ~= nil then return seat, 'Seat ' .. seat .. ', the first player, gets the Priority Deal' end
  return seat, 'Seat ' .. seat .. ' gets the Priority Deal'
end

-- 3-5 players: privates in play and player cards, face down, in one shuffled deck
function makeDraftDeck(privatesInPlay, playerCount)
  local cards = {}
  for _, name in ipairs(privatesInPlay) do
    local card = object(PRIVATES[name].card)
    if card ~= nil then table.insert(cards, card) end
  end
  for i = 1, playerCount do
    local card = object(PLAYER_CARDS[i])
    if card ~= nil then table.insert(cards, card) end
  end
  -- One by one onto a stack in random order, then make the deck once they are in place
  local order = shuffled(cards)
  for i, card in ipairs(order) do
    Wait.time(function()
      glide(card, DRAFT_SPOT[1], 1 + 0.05 * i, DRAFT_SPOT[2], {0, 90, 180})
    end, (i - 1) * STAGGER)
  end
  Wait.time(function()
    group(order)
    -- TTS forms the deck a little later: name and shuffle it once it is there
    Wait.time(nameDraftDeck, 1)
  end, (#order - 1) * STAGGER + MOVE_TIME)
  return 'Draft deck: ' .. #privatesInPlay .. ' privates and ' .. playerCount .. ' player cards, shuffled face down'
end

function nameDraftDeck()
  for _, found in ipairs(getAllObjects()) do
    local p = found.getPosition()
    if found.type == 'Deck' and math.abs(p.x - DRAFT_SPOT[1]) < 1 and math.abs(p.z - DRAFT_SPOT[2]) < 1 then
      found.setName('Private Draft')
      found.shuffle()
      return
    end
  end
  announce('Draft deck not formed: stack the privates and player cards by hand')
end

-- The kept privates of the group row close ranks, face up
function closePrivateRow(keptGroupPrivates)
  local z, y = nil, nil
  for _, name in ipairs(keptGroupPrivates) do
    local card = getObjectFromGUID(PRIVATES[name].card)
    if card ~= nil then
      local p = card.getPosition()
      z, y = p.z, p.y
      break
    end
  end
  -- Same spacing as the table layout, centred under the map
  local centre, pitch = DRAFT_SPOT[1], 3.86
  local kept = {}
  for _, name in ipairs(GROUP_ROW) do
    if contains(keptGroupPrivates, name) then table.insert(kept, name) end
  end
  for i, name in ipairs(kept) do
    local card = getObjectFromGUID(PRIVATES[name].card)
    if card ~= nil and z ~= nil then
      local old = card.getPosition()
      local x = centre + (i - (#kept + 1) / 2) * pitch
      glide(card, x, y, z)
      for _, guid in ipairs(PRIVATES[name].tokens or {}) do
        local token = getObjectFromGUID(guid)
        if token ~= nil then
          local p = token.getPosition()
          glide(token, p.x + x - old.x, p.y, p.z)
        end
      end
    end
  end
end

-- 2 players: the privates stay face up; players buy them in turn
function layOutTwoPlayerPrivates(keptGroupPrivates)
  closePrivateRow(keptGroupPrivates)
  return 'Privates face up: players buy them in turn (two player variant)'
end

-- The automatic draft waits for a player: first everyone can look at the
-- privates (face up under the map) and the corporations in play. The draft
-- deck is made when someone presses Start draft or Draft by hand.
function waitForDraftStart(keptGroupPrivates, inPlay, playerCount)
  closePrivateRow(keptGroupPrivates)
  draft = {active = false, waiting = true, playerCount = playerCount, inPlay = inPlay}
  showDraftWaiting()
  return 'Table ready: look at the privates and corporations in play, then press Start draft at the top of the screen'
end

DRAFT_WAIT_WIDTH, DRAFT_RUN_WIDTH = '790', '640'   -- the status panel, with and without Start draft

function showDraftWaiting()
  UI.setValue('draftStatusText', 'Look at the privates and corporations in play')
  UI.setAttribute('draftStart', 'active', 'true')
  UI.setAttribute('draftStatus', 'width', DRAFT_WAIT_WIDTH)
  UI.setAttribute('draftStatus', 'active', 'true')
end

-- Ends the wait: the privates in play and player cards become the draft deck.
-- Returns the seconds until the deck is formed and shuffled, or nil.
local function endDraftWait()
  if draft == nil or not draft.waiting then return nil end
  local playerCount, inPlay = draft.playerCount, draft.inPlay
  draft = nil
  UI.setAttribute('draftStart', 'active', 'false')
  UI.setAttribute('draftStatus', 'width', DRAFT_RUN_WIDTH)
  announce(makeDraftDeck(inPlay, playerCount))
  return (#inPlay + playerCount - 1) * STAGGER + MOVE_TIME + 2, playerCount
end

-- Start draft button (everyone)
function beginDraft(player)
  local settle, playerCount = endDraftWait()
  if settle == nil then return end
  UI.setValue('draftStatusText', 'Shuffling the draft deck')
  Wait.time(function() startDraft(playerCount) end, settle)
end

----------------------------------------------------------------------------
-- Entry point, called by The Bank
----------------------------------------------------------------------------

-- Runs the steps one after the other, STEP_DELAY seconds apart
function runSteps(steps, index)
  index = index or 1
  if steps[index] == nil then return end
  local line = steps[index]()
  if line ~= nil then announce(line) end
  Wait.time(function() runSteps(steps, index + 1) end, STEP_DELAY)
end

-- parameters[1] is the number of players (2-5). Decides everything at once,
-- then plays the steps. Returns what it decided: {removed = removed
-- corporations, removedPrivates = removed privates}.
function setupTable(parameters)
  local playerCount = parameters[1]
  local autoDraft = parameters[2] ~= false
  if os ~= nil and os.time ~= nil then math.randomseed(os.time()) end
  local twoPlayers = playerCount == 2

  local privateRemovals = REMOVE_PRIVATES[playerCount]
  local removedOrange, keptOrange = pickRandom(ORANGE, privateRemovals)
  local removedBlue, keptBlue = pickRandom(BLUE, privateRemovals)
  local removedCorporations
  if twoPlayers then
    removedCorporations = {pickRandom(TWO_PLAYER_GROUP_A, 1)[1], pickRandom(TWO_PLAYER_GROUP_B, 1)[1]}
  else
    removedCorporations = pickRandom(GREEN, REMOVE_CORPORATIONS[playerCount])
  end

  local keptGroup, inPlay = {}, {}
  for _, name in ipairs(keptBlue) do table.insert(keptGroup, name) end
  for _, name in ipairs(keptOrange) do table.insert(keptGroup, name) end
  for _, name in ipairs(ALWAYS_IN) do table.insert(inPlay, name) end
  for _, name in ipairs(keptGroup) do table.insert(inPlay, name) end

  local steps = {}
  local function step(fn) table.insert(steps, fn) end
  local drew = false
  step(function() return 'Setting up the table for ' .. playerCount .. ' players' end)
  step(function()
    local line
    drew, line = seatingDraw(playerCount)
    return line
  end)
  if playerCount < #SEAT_BOARDS then step(function() return removeSeats(playerCount) end) end
  for _, name in ipairs(removedBlue) do step(function() return removePrivate(name, 'blue square') end) end
  for _, name in ipairs(removedOrange) do step(function() return removePrivate(name, 'orange circle') end) end
  for _, name in ipairs(removedCorporations) do step(function() return removeCorporation(name, twoPlayers) end) end
  if #removedCorporations > 0 then step(function() return closeCharterGaps(removedCorporations) end) end
  step(function() return removeTrains(playerCount) end)
  step(function() return removePlayerCards(playerCount) end)
  step(function()
    local _, line = givePriorityDeal(playerCount, drew and 1 or nil)
    return line
  end)
  if twoPlayers then
    step(function() return layOutTwoPlayerPrivates(keptGroup) end)
    step(function() return '2 players: up to 70% of a corporation; certificate limit 19 (16 after a corporation closes)' end)
    step(function() return '2 players: buying the last phase IV train ends the game after the next 2 ORs' end)
    step(function() return 'Table ready: buy the privates, Priority Deal player first' end)
  else
    if autoDraft then
      step(function() return waitForDraftStart(keptGroup, inPlay, playerCount) end)
    else
      step(function() return makeDraftDeck(inPlay, playerCount) end)
      step(function() return 'Table ready: draft the privates by hand (rule 3.2). ' .. HAND_DRAW_HELP end)
    end
  end
  runSteps(steps)

  local removedPrivates = {}
  for _, name in ipairs(removedBlue) do table.insert(removedPrivates, name) end
  for _, name in ipairs(removedOrange) do table.insert(removedPrivates, name) end
  return {removed = removedCorporations, removedPrivates = removedPrivates}
end

----------------------------------------------------------------------------
-- Private draft (rules 3.2 to 3.23), 3-5 players
--
-- Turns go in reverse seat order, starting with the seat before the Priority
-- Deal seat. A turn deals players + 2 cards from the bottom of the draft deck
-- face down in a row; a panel only that player sees lists them, and the
-- card they keep goes face down to their pick spot in front of their seat.
-- The others go back on top of the deck in random order (dealing from the
-- bottom and returning to the top is the same as rule 3.2's "shuffle and add
-- to the bottom"). The mod's hands are tiny hidden zones, so the cards lie face
-- down on the table and only the panel shows their names.. The draft ends when no private is left, or with the last
-- private auction (3.22). Then everyone reveals and pays (3.23).
-- A seat whose color nobody sits in is played by the host.
----------------------------------------------------------------------------

PRICES = {
  ['Little Miami'] = 40, ['Boomtown'] = 40,
  ['Lake Shore Line'] = 40, ['Michigan Central'] = 40, ['Ohio & Indiana'] = 40,
  ['Steamboat Company'] = 40, ['Meat Packing Company'] = 60, ['Tunnel Blasting Company'] = 60,
  ['Chicago and Western Indiana'] = 60, ['Mail Contract'] = 80,
  ['Big 4'] = 100, ['Michigan Southern'] = 140,   -- list price plus debt, all to the bank
}
-- What each private does, as printed on its card, for players new to the game
PRIVATE_INFO = {
  ['Little Miami'] = {income = 15,
    text = 'If no track exists from Cincinnati (H12) to Dayton (G13), the owning corporation may lay/upgrade one extra $0 cost tile in each of these hexes that adds connecting track.'},
  ['Boomtown'] = {income = 10,
    text = 'The owning corporation may place a $20 token in Cincinnati (H12), to add $20 to all of its routes run to this location.'},
  ['Michigan Southern'] = {price = '$60 + $80 debt',   -- independent railroad: no income, it splits its revenue
    text = 'Starts with $60 in treasury, a 2 train, and a token in Detroit (C15). Splits revenue evenly with owner.'},
  ['Big 4'] = {price = '$40 + $60 debt',
    text = 'Starts with $40 in treasury, a 2 train, and a token in Indianapolis (G9). Splits revenue evenly with owner.'},
  ['Lake Shore Line'] = {income = 15,
    text = 'The owning corporation may make an extra $0 cost tile upgrade of either Cleveland (E17) or Toledo (D14), but not both.'},
  ['Tunnel Blasting Company'] = {income = 20,
    text = 'Reduces, for the owning corporation, the cost of laying all mountain tiles and tunnel/pass hexsides by $20.'},
  ['Meat Packing Company'] = {income = 15,
    text = 'The owning corporation may place a $30 marker in either St. Louis (I1) or Chicago (D6), to add $30 to all routes run to this location.'},
  ['Chicago and Western Indiana'] = {income = 10,
    text = 'Reserves a token slot in Chicago (D6), in which the owning corporation may place an extra token at no cost.'},
  ['Michigan Central'] = {income = 15,
    text = "The owning corporation may lay up to two extra $0 cost yellow tiles in the MC's reserved hexes (B10, B12)."},
  ['Ohio & Indiana'] = {income = 15,
    text = "The owning corporation may lay up to two extra $0 cost yellow tiles in the O&I's reserved hexes (F14, F16)."},
  ['Steamboat Company'] = {income = 10,
    text = 'Place or shift the port marker among port locations (B8, C5, D14, G19, I1). Add $20 per port symbol to all routes run to this location by the owning (or assigned) company.'},
  ['Mail Contract'] = {income = 0,
    text = 'Adds $10 per location visited by any one train of the owning corporation. Never closes once purchased by a corporation.'},
}

-- 'Mail Contract: $80, income $0' and the card text; a player card buys nothing
function cardInfo(name)
  local info = PRIVATE_INFO[name]
  if info == nil then
    return name, 'Keep this to buy no private with this pick.'
  end
  local price = info.price and ('$' .. PRICES[name] .. ' (' .. info.price .. ')') or ('$' .. PRICES[name])
  local income = info.income and (', income $' .. info.income) or ''
  return name .. ': ' .. price .. income, info.text
end

DEAL_DELAY = 1.5        -- for dealt cards to land before the panel shows
CARD_PITCH = 3.4        -- dealt cards and picks lie one card width apart, so they never stack into a deck
DEAL_ROW_Z = -17.1      -- the turn's cards lie face down in a row just below the draft deck, centred on it
PICK_ROW_PITCH = 2.3    -- a seat's 4th pick and later go in a second row, towards the map
MAX_PICK_BUTTONS = 7
PICK_PANEL_TOP = 84      -- title and padding, in UI pixels
PICK_ROW_HEIGHT = 96     -- a card's button and its text

draft = nil
-- Players who draft by hand know how; they only need to find their hand
HAND_DRAW_HELP = 'Your hand is past the table edge, behind your seat'

local function isBlank(name) return name:find('^Player Card') ~= nil end

local function draftStatus(text)
  UI.setValue('draftStatusText', text)
end

-- The seat's own color if someone sits there, otherwise the host's
function colorForSeat(seat)
  local color = SEAT_COLORS[seat]
  local seated = getSeatedPlayers and getSeatedPlayers() or {}
  for _, c in ipairs(seated) do if c == color then return color end end
  for _, c in ipairs(SEAT_COLORS) do
    for _, s in ipairs(seated) do if s == c then return c end end
  end
  return seated[1] or color
end

local function seatLabel(seat)
  local color = colorForSeat(seat)
  local name = Player[color] and Player[color].steam_name
  if color ~= SEAT_COLORS[seat] then return 'Seat ' .. seat .. ' (played by ' .. (name or color) .. ')' end
  return 'Seat ' .. seat .. (name and (' (' .. name .. ')') or '')
end

-- The draft deck, or its last card, on the draft spot
function draftPile()
  for _, found in ipairs(getAllObjects()) do
    local p = found.getPosition()
    if (found.type == 'Deck' or found.type == 'Card') and math.abs(p.x - DRAFT_SPOT[1]) < 1 and math.abs(p.z - DRAFT_SPOT[2]) < 1 then
      return found
    end
  end
  return nil
end

-- Names of the cards in the pile
local function pileNames(pile)
  local names = {}
  if pile == nil then return names end
  if pile.type == 'Deck' then
    for _, c in ipairs(pile.getObjects()) do table.insert(names, c.name) end
  else
    table.insert(names, pile.getName())
  end
  return names
end

local function bankCall(name, parameters)
  local bank = getObjectFromGUID(BANK)
  if bank ~= nil then return bank.call(name, parameters) end
end

function currentSeat() return draft.order[draft.turn] end

local function advanceTurn()
  draft.turn = draft.turn % #draft.order + 1
end

-- Picks: rows of 3 beside the Priority Deal spot, towards the middle of the table
local function pickSpot(seat, index)
  local x = seatX(seat, draft.playerCount)
  local side = x > 1 and -1 or 1
  return {x + side * (5 + ((index - 1) % 3) * CARD_PITCH), 1.3, PRIORITY_DEAL_Z + math.floor((index - 1) / 3) * PICK_ROW_PITCH}
end

-- While the draft runs, players cannot pick up, flip or move the draft cards,
-- and hovering shows no tooltip (a locked card still showed its name).
-- A face-down card always hides its name and face.
local function setTouchable(object, touchable)
  if object == nil then return end
  object.interactable = touchable
  object.tooltip = touchable
  object.hide_when_face_down = true
end

-- Every draft card still in play: the pile, the turn's cards and the picks
local function draftObjects()
  local list = {}
  local pile = draftPile()
  if pile ~= nil then table.insert(list, pile) end
  for _, c in ipairs(draft.dealt or {}) do table.insert(list, findCard(c.guid)) end
  for _, picks in pairs(draft.picks or {}) do
    for _, pick in ipairs(picks) do table.insert(list, findCard(pick.guid)) end
  end
  if draft.auction ~= nil then table.insert(list, findCard(draft.auction.guid)) end
  return list
end

local function protectDraft(protect)
  for _, object in ipairs(draftObjects()) do setTouchable(object, not protect) end
end

function pickSpotFor(seat, index) return pickSpot(seat, index) end

-- A draft card by GUID: loose on the table, or taken out of a deck it fell into
function findCard(guid)
  local card = getObjectFromGUID(guid)
  if card ~= nil then return card end
  for _, found in ipairs(getAllObjects()) do
    if found.type == 'Deck' then
      for _, inside in ipairs(found.getObjects()) do
        if inside.guid == guid then
          local p = found.getPosition()
          return found.takeObject({guid = guid, position = {p.x, p.y + 2, p.z}, smooth = false})
        end
      end
    end
  end
  return nil
end

function startDraft(playerCount)
  local order = {}
  local first = ((prioritySeat or 1) - 2) % playerCount + 1   -- the seat to the right of the Priority Deal
  for i = 0, playerCount - 1 do table.insert(order, (first - 1 - i) % playerCount + 1) end
  draft = {active = true, playerCount = playerCount, order = order, turn = 1, phase = 'pick', dealt = {}, picks = {},
           prioritySeat = prioritySeat or 1}
  for seat = 1, playerCount do draft.picks[seat] = {} end
  bankCall('setDraftRunning', {true})
  UI.setAttribute('draftStatus', 'active', 'true')
  setTouchable(draftPile(), false)
  announce('Private draft: ' .. seatLabel(order[1]) .. ' starts, then in reverse seat order')
  nextDraftTurn()
end

-- Starts the next turn, or ends the draft (rule 3.21's end conditions)
function nextDraftTurn()
  if draft == nil or not draft.active then return end
  local names = pileNames(draftPile())
  local privates, blanks = 0, 0
  for _, name in ipairs(names) do
    if isBlank(name) then blanks = blanks + 1 else privates = privates + 1 end
  end
  if privates == 0 then return revealDraft() end
  if privates == 1 and blanks == 0 then return startAuction() end
  local count = math.min(draft.playerCount + 2, #names)
  dealDraftCards(currentSeat(), count)
end

-- Deals count cards from the bottom of the pile, face down in a row
function dealDraftCards(seat, count)
  local pile = draftPile()
  draft.phase, draft.dealt = 'pick', {}
  local total = pile.type == 'Deck' and pile.getQuantity() or 1
  for i = 1, count do
    local card
    local spot = {DRAFT_SPOT[1] + (i - (count + 1) / 2) * CARD_PITCH, 1.3, DEAL_ROW_Z}
    if pile.type == 'Card' then
      card = pile
      card.setPositionSmooth(spot, false, false)
    elseif i == total then
      card = pile.remainder   -- the deck turned into its last card
      if card ~= nil then card.setPositionSmooth(spot, false, false) end
    else
      card = pile.takeObject({top = false, position = spot, rotation = {0, 90, 180}, smooth = true})
    end
    if card ~= nil then
      setTouchable(card, false)
      table.insert(draft.dealt, {guid = card.getGUID(), name = card.getName()})
    end
  end
  draftStatus('Private draft: ' .. seatLabel(seat) .. ' is choosing')
  Wait.time(showPickPanel, DEAL_DELAY)
end

function showPickPanel()
  local seat = currentSeat()
  local color = colorForSeat(seat)
  UI.setValue('draftTitle', 'Seat ' .. seat .. ': keep one card. The others go back to the deck.')
  for i = 1, MAX_PICK_BUTTONS do
    local card = draft.dealt[i]
    if card ~= nil then
      local label, text = cardInfo(card.name)
      UI.setAttribute('draftPick' .. i, 'text', label)
      UI.setValue('draftInfo' .. i, text)
    end
    UI.setAttribute('draftPick' .. i, 'active', card ~= nil and 'true' or 'false')
    UI.setAttribute('draftInfo' .. i, 'active', card ~= nil and 'true' or 'false')
  end
  -- The panel grows with the cards dealt: title, then a button and its text per card
  UI.setAttribute('draftPanel', 'height', tostring(PICK_PANEL_TOP + #draft.dealt * PICK_ROW_HEIGHT))
  UI.setAttribute('draftPanel', 'visibility', color)
  UI.setAttribute('draftPanel', 'active', 'true')
end

-- Button in the pick panel
function draftPick(player, value, id)
  if draft == nil or draft.phase ~= 'pick' or #draft.dealt == 0 then return end
  local seat = currentSeat()
  if player ~= nil and player.color ~= colorForSeat(seat) then return end
  local index = tonumber(tostring(id):match('(%d+)$'))
  local chosen = draft.dealt[index]
  if chosen == nil then return end
  UI.setAttribute('draftPanel', 'active', 'false')

  -- The kept card, face down, to the seat's pick spot
  local picks = draft.picks[seat]
  table.insert(picks, {guid = chosen.guid, name = chosen.name})
  local card = findCard(chosen.guid)
  if card ~= nil then
    setTouchable(card, false)
    card.setRotation({0, 90, 180})
    card.setPositionSmooth(pickSpot(seat, #picks), false, false)
  end

  -- The others back on top of the deck, in random order
  local others = {}
  for i, c in ipairs(draft.dealt) do if i ~= index then table.insert(others, c.guid) end end
  draft.dealt = {}
  returnToPile(shuffled(others))

  announce('Seat ' .. seat .. ' kept a card')
  advanceTurn()
  Wait.time(nextDraftTurn, MOVE_TIME + 1)
end

-- Puts cards face down on top of the draft pile
function returnToPile(guids)
  local pile = draftPile()
  local cards = {}
  for _, guid in ipairs(guids) do
    local card = findCard(guid)
    if card ~= nil then table.insert(cards, card) end
  end
  if #cards == 0 then return end
  if pile ~= nil and pile.type == 'Deck' then
    for _, card in ipairs(cards) do
      card.setRotation({0, 90, 180})
      pile.putObject(card)
    end
    return
  end
  -- No deck left (none, or a single card): stack them and make a deck
  local stack = {}
  if pile ~= nil then table.insert(stack, pile) end
  for _, card in ipairs(cards) do table.insert(stack, card) end
  for i, card in ipairs(stack) do
    card.setRotation({0, 90, 180})
    card.setPosition({DRAFT_SPOT[1], 1 + 0.05 * i, DRAFT_SPOT[2]})
  end
  if #stack > 1 then
    Wait.frames(function()
      group(stack)
      Wait.frames(function() setTouchable(draftPile(), false) end, 5)
    end, 5)
  end
end

-- Rule 3.22: the last private, face up, offered in turn at $10 less per pass
function startAuction()
  local card = draftPile()
  draft.phase = 'auction'
  draft.auction = {guid = card.getGUID(), name = card.getName(), price = PRICES[card.getName()] or 0}
  card.setRotation({0, 90, 0})
  announce('Last private: ' .. draft.auction.name .. '. ' .. seatLabel(currentSeat()) .. ' may buy it for $' .. draft.auction.price .. ' or pass')
  showAuctionPanel()
end

function showAuctionPanel()
  local seat = currentSeat()
  local a = draft.auction
  draftStatus('Last private: ' .. a.name .. ' for $' .. a.price .. ', offered to ' .. seatLabel(seat))
  UI.setValue('auctionTitle', 'Seat ' .. seat .. ': buy ' .. a.name .. ' for $' .. a.price .. '?')
  local label, text = cardInfo(a.name)
  UI.setValue('auctionInfo', label .. ' (list price). ' .. text)
  UI.setAttribute('auctionBuy', 'text', a.price == 0 and 'Take it (free)' or ('Buy for $' .. a.price))
  UI.setAttribute('auctionPass', 'active', a.price == 0 and 'false' or 'true')
  UI.setAttribute('auctionPass', 'text', 'Pass ($' .. math.max(a.price - 10, 0) .. ' to the next player)')
  UI.setAttribute('auctionPanel', 'visibility', colorForSeat(seat))
  UI.setAttribute('auctionPanel', 'active', 'true')
end

function auctionBuy(player)
  if draft == nil or draft.phase ~= 'auction' then return end
  local seat = currentSeat()
  if player ~= nil and player.color ~= colorForSeat(seat) then return end
  UI.setAttribute('auctionPanel', 'active', 'false')
  local a = draft.auction
  local picks = draft.picks[seat]
  table.insert(picks, {guid = a.guid, name = a.name, price = a.price})
  local card = findCard(a.guid)
  if card ~= nil then card.setPositionSmooth(pickSpot(seat, #picks), false, false) end
  announce('Seat ' .. seat .. ' buys ' .. a.name .. ' for $' .. a.price)
  Wait.time(revealDraft, MOVE_TIME + 1)
end

function auctionPass(player)
  if draft == nil or draft.phase ~= 'auction' then return end
  local seat = currentSeat()
  if player ~= nil and player.color ~= colorForSeat(seat) then return end
  if draft.auction.price == 0 then return end   -- at $0 it must be taken
  draft.auction.price = draft.auction.price - 10
  announce('Seat ' .. seat .. ' passes: ' .. draft.auction.name .. ' now $' .. draft.auction.price)
  advanceTurn()
  showAuctionPanel()
end

-- Rule 3.23: picks face up onto the seat boards, each seat pays, player cards leave
function revealDraft()
  if draft == nil or not draft.active then return end
  draft.phase = 'reveal'
  UI.setAttribute('draftPanel', 'active', 'false')
  UI.setAttribute('auctionPanel', 'active', 'false')
  announce('Draft over: everyone reveals and pays')
  local leftovers = {}
  for _, name in ipairs(pileNames(draftPile())) do table.insert(leftovers, name) end
  local pile = draftPile()
  if pile ~= nil then
    setTouchable(pile, true)
    stow(pile.getGUID())
  end
  for seat = 1, draft.playerCount do
    local board = getObjectFromGUID(SEAT_BOARDS[seat])
    local bought, slot = {}, 0
    for _, pick in ipairs(draft.picks[seat]) do
      local card = findCard(pick.guid)
      setTouchable(card, true)
      if isBlank(pick.name) then
        stow(pick.guid)
      else
        slot = slot + 1
        local price = pick.price or PRICES[pick.name] or 0
        if card ~= nil and board ~= nil then
          local b = board.getPosition()
          card.setRotation({0, 90, 0})
          card.setPositionSmooth({b.x - 3.4 + ((slot - 1) % 3) * 3.4, b.y + 0.5, b.z - 1.2 + math.floor((slot - 1) / 3) * 2.4}, false, false)
        end
        if price > 0 then
          local paid = bankCall('draftPay', {seat, price, pick.name})
          if paid == false then announce('Seat ' .. seat .. ' cannot pay $' .. price .. ' for ' .. pick.name .. ': settle it by hand') end
        end
        table.insert(bought, pick.name .. ' ($' .. price .. ')')
      end
    end
    announce('Seat ' .. seat .. ': ' .. (#bought > 0 and join(bought) or 'no private'))
  end
  draft.active, draft.phase = false, 'done'
  -- Let the cards land on the seats before the Bank funds Big 4 and Michigan Southern
  Wait.time(function()
    bankCall('setDraftRunning', {false})
    UI.setAttribute('draftStatus', 'active', 'false')
  end, MOVE_TIME + 0.5)
  announce('First stock round: ' .. seatLabel(draft.prioritySeat) .. ' has the Priority Deal')
end

-- Button for everyone: stop the automation, players finish by hand
function stopDraft(player)
  if draft ~= nil and draft.waiting then
    endDraftWait()
    UI.setAttribute('draftStatus', 'active', 'false')
    announce('Draft by hand (rule 3.2): ' .. HAND_DRAW_HELP)
    return
  end
  if draft == nil or not draft.active then return end
  -- The turn's cards go back on the deck, so the draft by hand starts clean
  if draft.phase == 'pick' and #draft.dealt > 0 then
    local guids = {}
    for _, c in ipairs(draft.dealt) do table.insert(guids, c.guid) end
    returnToPile(shuffled(guids))
    draft.dealt = {}
  end
  protectDraft(false)
  draft.active = false
  UI.setAttribute('draftPanel', 'active', 'false')
  UI.setAttribute('auctionPanel', 'active', 'false')
  UI.setAttribute('draftStatus', 'active', 'false')
  bankCall('setDraftRunning', {false})
  announce('Automatic draft stopped' .. (player and player.steam_name and (' by ' .. player.steam_name) or '') .. ': finish the draft by hand')
  announce('Draft by hand: ' .. HAND_DRAW_HELP)
end

-- After loading a save in the middle of a draft
function resumeDraft()
  if draft == nil or not draft.active then return end
  UI.setAttribute('draftStatus', 'active', 'true')
  bankCall('setDraftRunning', {true})
  protectDraft(true)
  if draft.phase == 'auction' then return showAuctionPanel() end
  if draft.phase == 'pick' and #draft.dealt > 0 then return showPickPanel() end
  nextDraftTurn()
end
