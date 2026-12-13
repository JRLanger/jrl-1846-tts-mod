-- Global script - JRL 1846 - v0.23
-- Sets up the table for the number of players (rulebook sections 2 and 3, and
-- Tom Lehmann's two player variant). The Bank calls setupTable once, when the
-- players pick the number of players on a table that is not set up yet.
-- The money and the game log stay in The Bank (Bank.lua).
--
-- What setupTable does:
--   * removes privates and corporations at random, by group (rule 2.3);
--     a removed corporation leaves a grey token on its home city
--     (and, with 2 players, a grey blocking token in a second city)
--   * removes trains down to the counts printed on the map (rule 2.4)
--   * gives the Priority Deal card to a random seat (rule 2.1)
--   * 3-5 players: shuffles the privates in play with one player card per
--     player into a face-down draft deck (rule 2.5)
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

-- Private company cards. tokens: markers that go with the card.
PRIVATES = {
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
GROUP_ROW = {'Steamboat Company', 'Meat Packing Company', 'Tunnel Blasting Company',
             'Lake Shore Line', 'Michigan Central', 'Ohio & Indiana'}

PLAYER_CARDS = {'50cd9e', 'd643a3', 'a7faec', '2d90aa', '3a70bf'}   -- Player Card 1-5
PRIORITY_DEAL = '9dbf1b'
SEAT_BOARDS = {'dbf0d5', '1bcbb3', '78805b', '3f5103', '28fb48'}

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

-- Groups that lose items with fewer than 5 players (rule 2.3)
ORANGE = {'Lake Shore Line', 'Michigan Central', 'Ohio & Indiana'}
BLUE = {'Steamboat Company', 'Meat Packing Company', 'Tunnel Blasting Company'}
GREEN = {'C&O', 'ER', 'PR'}
REMOVE_PER_GROUP = {[3] = 2, [4] = 1, [5] = 0}
-- Two player variant: one private from each group, one corporation from each of these
TWO_PLAYER_GROUP_A = {'GT', 'NY', 'ER', 'PR'}
TWO_PLAYER_GROUP_B = {'B&O', 'C&O', 'IC'}

DRAFT_SPOT = {-2.33, -14.68}   -- centre of the private rows under the map
-- The seat boards sit on the raised table rim; the Priority Deal goes on the
-- felt just in front of the seat
PRIORITY_DEAL_Z = -21.8
MAP_Y = 1.2                    -- drop height for tokens on the map
INACTIVE_TINT = {0.45, 0.45, 0.45}   -- tokens of removed corporations

----------------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------------

function onLoad()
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

local function contains(list, item)
  for _, value in ipairs(list) do
    if value == item then return true end
  end
  return false
end

local problems = {}

local function object(guid)
  local found = getObjectFromGUID(guid)
  if found == nil then table.insert(problems, 'Missing piece ' .. guid) end
  return found
end

-- Puts one piece in the Removed at setup bag
local function stow(guid)
  local piece = object(guid)
  local bag = object(REMOVED_BAG)
  if piece ~= nil and bag ~= nil then bag.putObject(piece) end
end

local function placeToken(guid, spot)
  local token = object(guid)
  if token == nil then return end
  token.setPosition({spot[1], MAP_Y, spot[2]})
  token.setRotation({0, 180, 0})
  token.setColorTint(INACTIVE_TINT)
end

----------------------------------------------------------------------------
-- Setup steps
----------------------------------------------------------------------------

-- Removes a corporation: one token on its home city (and one on its blocking
-- city with 2 players), everything else into the bag.
function removeCorporation(name, withBlocking, log)
  local corporation = CORPORATIONS[name]
  placeToken(corporation.tokens[1], corporation.home)
  local used = 1
  local line = 'Removed ' .. name .. ' (token on ' .. corporation.homeCity
  if withBlocking then
    placeToken(corporation.tokens[2], corporation.blocking)
    used = 2
    line = line .. '; blocks ' .. corporation.blockingCity .. ' once green'
  end
  table.insert(log, line .. ')')
  for i = used + 1, #corporation.tokens do stow(corporation.tokens[i]) end
  stow(corporation.supply)
  stow(corporation.shares)
  stow(corporation.charter)
  local zone = getObjectFromGUID(corporation.zone)
  if zone ~= nil then zone.destruct() end
end

function removePrivate(name, log)
  local private = PRIVATES[name]
  stow(private.card)
  for _, token in ipairs(private.tokens or {}) do stow(token) end
  table.insert(log, 'Removed ' .. name)
end

-- Takes cards off the top of each train deck into the bag
function removeTrains(playerCount, log)
  local bag = object(REMOVED_BAG)
  local removed = {}
  for phase, guid in ipairs(TRAIN_DECKS) do
    local deck = object(guid)
    local extra = 0
    if deck ~= nil then extra = deck.getQuantity() - TRAIN_COUNTS[playerCount][phase] end
    for _ = 1, extra do
      local position = deck.getPosition()
      deck.takeObject({
        position = {position.x, position.y + 2, position.z},
        smooth = false,
        callback_function = function(card) if bag ~= nil then bag.putObject(card) end end,
      })
    end
    removed[phase] = math.max(extra, 0)
  end
  local counts = TRAIN_COUNTS[playerCount]
  table.insert(log, 'Trains: ' .. counts[1] .. ' / ' .. counts[2] .. ' / ' .. counts[3] .. ' / ' ..
    (playerCount == 2 and '4' or 'unlimited (6 cards)'))
  return removed
end

function givePriorityDeal(playerCount, log)
  local seat = math.random(playerCount)
  local card = object(PRIORITY_DEAL)
  local board = object(SEAT_BOARDS[seat])
  if card ~= nil and board ~= nil then
    local position = board.getPosition()
    card.setPosition({position.x, 1.2, PRIORITY_DEAL_Z})
    card.setRotation({0, 90, 0})
  end
  table.insert(log, 'Seat ' .. seat .. ' has the Priority Deal')
  return seat
end

-- 3-5 players: privates in play and player cards, face down, in one shuffled deck
function makeDraftDeck(privatesInPlay, playerCount, log)
  local cards = {}
  for _, name in ipairs(privatesInPlay) do
    local card = object(PRIVATES[name].card)
    if card ~= nil then table.insert(cards, card) end
  end
  for i = 1, #PLAYER_CARDS do
    if i <= playerCount then
      local card = object(PLAYER_CARDS[i])
      if card ~= nil then table.insert(cards, card) end
    else
      stow(PLAYER_CARDS[i])
    end
  end
  -- Stack them in random order, then make the deck once they are in place
  local order = pickRandom(cards, #cards)
  for i, card in ipairs(order) do
    card.setPosition({DRAFT_SPOT[1], 1 + 0.05 * i, DRAFT_SPOT[2]})
    card.setRotation({0, 90, 180})
  end
  Wait.frames(function() group(order) end, 5)
  -- TTS forms the deck a little later: name and shuffle it once it is there
  Wait.time(nameDraftDeck, 1)
  table.insert(log, 'Draft deck: ' .. #privatesInPlay .. ' privates and ' .. playerCount .. ' player cards')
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
  broadcastToAll('Draft deck not formed: stack the privates and player cards by hand')
end

-- 2 players: no player cards; the kept privates of the group row close ranks
function layOutTwoPlayerPrivates(keptGroupPrivates, log)
  for _, guid in ipairs(PLAYER_CARDS) do stow(guid) end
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
      card.setPosition({x, y, z})
      for _, guid in ipairs(PRIVATES[name].tokens or {}) do
        local token = getObjectFromGUID(guid)
        if token ~= nil then
          local p = token.getPosition()
          token.setPosition({p.x + x - old.x, p.y, p.z})
        end
      end
    end
  end
  table.insert(log, 'Privates face up: buy them in turn (two player variant)')
end

----------------------------------------------------------------------------
-- Entry point, called by The Bank
----------------------------------------------------------------------------

-- parameters[1] is the number of players (2-5). Returns
-- {log = lines for the game log, removed = names of removed corporations,
--  prioritySeat = seat with the Priority Deal, problems = missing pieces}.
function setupTable(parameters)
  local playerCount = parameters[1]
  problems = {}
  if os ~= nil and os.time ~= nil then math.randomseed(os.time()) end
  local log, removedCorporations = {}, {}
  local twoPlayers = playerCount == 2

  -- Privates: blue square and orange circle groups
  local perGroup = twoPlayers and 1 or REMOVE_PER_GROUP[playerCount]
  local removedOrange, keptOrange = pickRandom(ORANGE, perGroup)
  local removedBlue, keptBlue = pickRandom(BLUE, perGroup)
  for _, name in ipairs(removedBlue) do removePrivate(name, log) end
  for _, name in ipairs(removedOrange) do removePrivate(name, log) end

  -- Corporations
  if twoPlayers then
    removedCorporations = {pickRandom(TWO_PLAYER_GROUP_A, 1)[1], pickRandom(TWO_PLAYER_GROUP_B, 1)[1]}
  else
    removedCorporations = pickRandom(GREEN, perGroup)
  end
  for _, name in ipairs(removedCorporations) do removeCorporation(name, twoPlayers, log) end

  removeTrains(playerCount, log)
  local prioritySeat = givePriorityDeal(playerCount, log)

  local inPlay = {}
  for _, name in ipairs(ALWAYS_IN) do table.insert(inPlay, name) end
  for _, name in ipairs(keptBlue) do table.insert(inPlay, name) end
  for _, name in ipairs(keptOrange) do table.insert(inPlay, name) end
  local keptGroup = {}
  for _, name in ipairs(keptBlue) do table.insert(keptGroup, name) end
  for _, name in ipairs(keptOrange) do table.insert(keptGroup, name) end
  if twoPlayers then
    layOutTwoPlayerPrivates(keptGroup, log)
    table.insert(log, '2 players: up to 70% of a corporation')
    table.insert(log, '2 players: certificate limit 19 (16 after a close)')
    table.insert(log, '2 players: game ends 2 ORs after the last IV train')
  else
    makeDraftDeck(inPlay, playerCount, log)
  end
  for _, problem in ipairs(problems) do table.insert(log, problem) end

  return {log = log, removed = removedCorporations, prioritySeat = prioritySeat, problems = problems}
end
