-- The Bank - JRL 1846 - v0.23
-- Keeps the money of every seat, company and private, pays dividends,
-- counts the shares on each board and keeps the game log.
--
-- Sections:
--   1. Entities and rules data
--   2. Button layout
--   3. Load, save and refresh
--   4. Keypad
--   5. FROM / TO / payout company selection
--   6. Money transfers
--   7. Dividends (7b independents, 7c private income)
--   8. Game log
--   9. Zones and share counting (9b holding and certificate limits,
--      9c presidents, 9d share prices, 9e rounds, 9f price moves,
--      9g President sales, 9h operating order)
--  10. New game
--
-- TODO Add scripted Train Limits
-- TODO Cancel selection process if anything else is clicked
-- TODO Highlight (maybe a blinking effect with color and timers) the selected To/From/PayoutCompany or Entity and cancel the selection after a timer
-- TODO When selecting the payout company clear transfer from/to and vice-versa

----------------------------------------------------------------------------
-- 1. Entities and rules data
----------------------------------------------------------------------------

-- Entity indices. They are also the positions in gameEntities, which is saved.
FIRST_SEAT, LAST_SEAT = 1, 5
FIRST_COMPANY, LAST_COMPANY = 6, 12
FIRST_PRIVATE, LAST_PRIVATE = 13, 14
BANK = 15
STOCK_MARKET = 16

-- Independent railroads: privates that run like small corporations and split
-- their revenue 50/50 with their owner (rule 6.72). These are the names of
-- their private cards, used to find who owns them.
INDEPENDENT_CARDS = {[13] = 'Big 4', [14] = 'Michigan Southern'}
-- Starting treasury, given by the bank when a player gets the card (rule 3.23)
START_TREASURY = {[13] = 40, [14] = 60}
-- Privates with markers. When the card lands on a player board or a corporation
-- charter, Global.lua moves its markers there too (unless they are on the map).
MARKER_PRIVATES = {'Boomtown', 'Steamboat Company', 'Meat Packing Company'}
-- Refreshes a card must stay on a board before it counts as moved there
OWNER_STABLE_TICKS = 2

REFRESH_INTERVAL = 0.5 -- seconds between share counts, zone moves and tooltip updates
MAX_DIGITS = 5         -- longest value the keypad accepts

LIGHT_GREY = {230/255, 230/255, 230/255}
BLACK = {0, 0, 0}
WHITE = {1, 1, 1}

gameEntities = {
  [1]  = {name = 'Seat 1', treasury = 0, board = 'dbf0d5', zone = '1bcaf0', color = WHITE, font_color = BLACK},
  [2]  = {name = 'Seat 2', treasury = 0, board = '1bcbb3', zone = '90cb08', color = WHITE, font_color = BLACK},
  [3]  = {name = 'Seat 3', treasury = 0, board = '78805b', zone = '91956e', color = WHITE, font_color = BLACK},
  [4]  = {name = 'Seat 4', treasury = 0, board = '3f5103', zone = 'fd9fc1', color = WHITE, font_color = BLACK},
  [5]  = {name = 'Seat 5', treasury = 0, board = '28fb48', zone = 'f282f1', color = WHITE, font_color = BLACK},
  [6]  = {name = 'B&O',treasury = 0, board = '69f0bf', zone = 'ac5e99', color = {0.13, 0.34, 0.68},          font_color = WHITE},
  [7]  = {name = 'C&O',treasury = 0, board = '5c9deb', zone = '15e5d5', color = {153/255, 222/255, 249/255}, font_color = BLACK},
  [8]  = {name = 'ER', treasury = 0, board = '755642', zone = '3168d5', color = {255/255, 212/255, 18/255},  font_color = BLACK},
  [9]  = {name = 'GT', treasury = 0, board = 'e229e0', zone = 'b1cba2', color = {244/255, 114/255, 22/255},  font_color = BLACK},
  [10] = {name = 'IC', treasury = 0, board = '12f343', zone = 'a0f3db', color = {54/255, 119/255, 60/255},   font_color = WHITE},
  [11] = {name = 'NY', treasury = 0, board = 'ae2232', zone = '2216e5', color = {27/255, 22/255, 21/255},    font_color = WHITE},
  [12] = {name = 'PR', treasury = 0, board = '8da37d', zone = '80566d', color = {170/255, 0/255, 0/255},     font_color = WHITE},
  [13] = {name = 'B4', treasury = 0, board = '231f80', color = WHITE, font_color = BLACK},
  [14] = {name = 'MS', treasury = 0, board = '36b3f7', color = WHITE, font_color = BLACK},
  [15] = {name = 'BANK', treasury = 0, board = '', color = {77/255, 77/255, 77/255}, font_color = WHITE},
  [16] = {name = 'Stock Market', board = '98515e', zone = 'dd4497'},
}

startingTreasuries = {
  bank    = {[2] = 7000, [3] = 6500, [4] = 7500, [5] = 9000},
  players = {[2] = 600,  [3] = 400,  [4] = 400,  [5] = 400},
}

-- A table with no saved Bank state (the Workshop save) is not set up yet:
-- money and log stay empty until someone picks the number of players.
gameStarted = false
-- Seats and corporations removed at setup (entity = true): their buttons stay disabled
removedEntities = {}
-- Automatic table setup (Global.lua) on the first game. Players who set up
-- by hand or with house rules switch it off: then only the money is set up.
autoSetup = true
autoDraft = true      -- with the automatic setup, 3-5 players: run the private draft too
-- While the private draft runs (Global.lua) cards sit in hands and face down
-- in front of the seats: Big 4 and Michigan Southern are not funded until the reveal
draftRunning = false
NOT_STARTED_MESSAGE = 'Select the number of players on the Bank to set up the game'

function isSeat(entity)
  return type(entity) == 'number' and entity >= FIRST_SEAT and entity <= LAST_SEAT
end

function isCompany(entity)
  return type(entity) == 'number' and entity >= FIRST_COMPANY and entity <= LAST_COMPANY
end

function isIndependent(entity)
  return INDEPENDENT_CARDS[entity] ~= nil
end

-- Corporations and independent railroads can pay out revenue
function canPayOut(entity)
  return isCompany(entity) or isIndependent(entity)
end

-- Seats, companies, privates and the bank have a treasury
function hasTreasury(entity)
  return type(entity) == 'number' and entity >= FIRST_SEAT and entity <= BANK
end

-- Holders are the entities with a zone where share cards are counted
function shareHolders()
  local holders = {}
  for entity = FIRST_SEAT, LAST_COMPANY do table.insert(holders, entity) end
  table.insert(holders, STOCK_MARKET)
  return holders
end

----------------------------------------------------------------------------
-- 2. Button layout
----------------------------------------------------------------------------

-- buttonParameters[name] holds the parameters of each button. The index is the
-- order of creation, which is what editButton uses to find the button.
buttonParameters = {}
local buttonOrder = {}

local function addButton(name, parameters)
  local button = {
    index = #buttonOrder,
    label = '',
    click_function = 'noFunction',
    function_owner = self,
    width = 0,
    height = 0,
    font_size = 150,
    color = LIGHT_GREY,
    font_color = BLACK,
    scale = {0.28, 0.28, 0.28},
  }
  for key, value in pairs(parameters) do button[key] = value end
  buttonParameters[name] = button
  table.insert(buttonOrder, name)
end

-- Entity buttons: a 5 x 3 grid (seats, companies, privates and bank)
for entity = FIRST_SEAT, BANK do
  local data = gameEntities[entity]
  local column, row = (entity - 1) % 5, math.floor((entity - 1) / 5)
  local color, fontColor = LIGHT_GREY, BLACK
  if isCompany(entity) or entity == BANK then
    color, fontColor = data.color, data.font_color
  end
  addButton('entityButton' .. entity, {
    label = data.name, click_function = 'entityButtonPress' .. entity,
    position = {-1.14 + 0.57 * column, 0.1, -1.9 + 0.27 * row},
    width = 920, height = 400, font_size = 250, color = color, font_color = fontColor,
  })
  -- click_function can't pass parameters, so each entity gets its own function
  _G['entityButtonPress' .. entity] = function() selectEntity(entity) end
end

addButton('operationValueLabel', {label = '$', position = {-0.88, 0.1, -0.28}, width = 1300, height = 400, font_size = 250})
addButton('buttonTo', {label = 'TO:', click_function = 'buttonPressTo', position = {0.8, 0.1, -0.82}, width = 1300, height = 400, font_size = 120})
addButton('buttonFrom', {label = 'FROM:', click_function = 'buttonPressFrom', position = {-0.8, 0.1, -0.82}, width = 1300, height = 400, font_size = 120})
addButton('transferButton', {label = 'TRANSFER', click_function = 'buttonPressTransfer', position = {0, 0.1, -0.82}, width = 1300, height = 400, font_size = 120})

-- Keypad: 1-9 in a 3 x 3 grid, then 0, DEL and CLR
for digit = 1, 9 do
  local column, row = (digit - 1) % 3, math.floor((digit - 1) / 3)
  addButton('b' .. digit, {
    label = tostring(digit), click_function = 'keypadButtonPress' .. digit,
    position = {-1.15 + 0.27 * column, 0.1, 0.53 - 0.27 * row},
    width = 400, height = 400, font_size = 300,
  })
end
addButton('b0', {label = '0', click_function = 'keypadButtonPress0', position = {-1.15, 0.1, 0.8}, width = 400, height = 400, font_size = 300})
addButton('bdelete', {label = 'DEL', click_function = 'keypadBackspace', position = {-0.88, 0.1, 0.8}, width = 400, height = 400, tooltip = 'Delete the last digit'})
addButton('bclear', {label = 'CLR', click_function = 'resetOperations', position = {-0.61, 0.1, 0.8}, width = 400, height = 400, tooltip = 'Clear value, FROM, TO and company'})
for digit = 0, 9 do
  _G['keypadButtonPress' .. digit] = function() numberPressed(tostring(digit)) end
end

addButton('bankLabel', {label = 'The Bank', position = {-0.45, 0.1, -2.17}, font_size = 250, alignment = 2})
addButton('bankTreasuryLabel', {label = '$', position = {1.2, 0.1, -2.17}, font_size = 250, alignment = 2})

-- Game log
addButton('gameLogLabel', {position = {0.55, 0.1, 0.18}, alignment = 2})
addButton('nextLogPageButton', {label = '>', click_function = 'nextLogPage', position = {0.82, 0.1, 0.8}, width = 200, height = 200, font_size = 200, color = {230/255, 230/255, 230/255, 0}})
addButton('prevLogPageButton', {label = '<', click_function = 'prevLogPage', position = {0.28, 0.1, 0.8}, width = 200, height = 200, font_size = 200, color = {230/255, 230/255, 230/255, 0}})
addButton('nextLogPageLabel', {label = '>', position = {0.82, 0.1, 0.8}, font_size = 200})
addButton('prevLogPageLabel', {label = '<', position = {0.28, 0.1, 0.8}, font_size = 200})
addButton('logPageLabel', {position = {0.55, 0.1, 0.8}})

-- Dividends
addButton('buttonPayoutCompany', {label = 'COMPANY:', click_function = 'buttonPressPayoutCompany', position = {-0.93, 0.1, 1.34}, width = 1000, height = 400, font_size = 120})
addButton('payFullButton', {label = 'PAY FULL', click_function = 'payFullDividends', position = {-0.31, 0.1, 1.34}, width = 1000, height = 400})
addButton('payHalfButton', {label = 'PAY HALF', click_function = 'payHalfDividends', position = {0.31, 0.1, 1.34}, width = 1000, height = 400})
addButton('WithholdButton', {label = 'WITHHOLD', click_function = 'withholdDividends', position = {0.93, 0.1, 1.34}, width = 1000, height = 400})

-- Private income, paid at the start of each operating round
addButton('privateIncomeButton', {label = 'PRIVATE INCOME', click_function = 'buttonPressPrivateIncome', position = {0, 0.1, 1.62}, width = 2000, height = 300, font_size = 130})

-- New game: four player count buttons, swapped for YES / NO while asking
addButton('newGameLabel', {label = 'Start a New Game', position = {0, 0.1, 1.88}, font_size = 200})
for playerCount = 2, 5 do
  addButton('buttonPressNewGame' .. playerCount, {
    label = playerCount .. ' Players', click_function = 'buttonPressNewGame' .. playerCount,
    position = {-0.93 + 0.62 * (playerCount - 2), 0.1, 2.15}, width = 1000, height = 400, font_size = 200,
  })
  _G['buttonPressNewGame' .. playerCount] = function() askNewGame(playerCount) end
end
addButton('autoSetupButton', {click_function = 'toggleAutoSetup', position = {0.93, 0.1, 1.88}, font_size = 130,
  tooltip = 'Click to switch. ON: the table is set up for the number of players. OFF: only the money; set up the table by hand or with house rules'})
addButton('autoDraftButton', {click_function = 'toggleAutoDraft', position = {0.31, 0.1, 1.88}, font_size = 130,
  tooltip = 'Click to switch. ON: the private draft runs by itself after the setup (3 to 5 players). OFF: draft the privates by hand'})
addButton('confirmNewGameYes', {click_function = 'confirmNewGame', position = {-0.62, 0.1, 2.15}, font_size = 200, color = {170/255, 0, 0}, font_color = WHITE})
addButton('confirmNewGameNo', {click_function = 'cancelNewGame', position = {0.62, 0.1, 2.15}, font_size = 200})

-- Buttons that work before the game is set up. TTS buttons have no disabled
-- state, so the others are shown disabled: no size (no background, no clicks)
-- and grey text. buttonParameters keeps their real look for later.
local ALWAYS_ON = {
  bankLabel = true, bankTreasuryLabel = true, gameLogLabel = true, logPageLabel = true,
  nextLogPageButton = true, prevLogPageButton = true, nextLogPageLabel = true, prevLogPageLabel = true,
  newGameLabel = true, confirmNewGameYes = true, confirmNewGameNo = true, autoSetupButton = true, autoDraftButton = true,
  buttonPressNewGame2 = true, buttonPressNewGame3 = true, buttonPressNewGame4 = true, buttonPressNewGame5 = true,
}
DISABLED_GREY = {150/255, 150/255, 150/255}

-- The parameters a button is drawn with now
function shownButton(name)
  local button = buttonParameters[name]
  local entity = tonumber(name:match('^entityButton(%d+)$'))
  local removed = entity ~= nil and removedEntities[entity]
  if (gameStarted or ALWAYS_ON[name]) and not removed then return button end
  local shown = {}
  for key, value in pairs(button) do shown[key] = value end
  shown.width, shown.height, shown.font_color = 0, 0, DISABLED_GREY
  return shown
end

function createBankButtons()
  for _, name in ipairs(buttonOrder) do
    self.createButton(shownButton(name))
  end
end

-- Changes some parameters of a button and applies them
function editBankButton(name, changes)
  local button = buttonParameters[name]
  for key, value in pairs(changes or {}) do button[key] = value end
  self.editButton(shownButton(name))
end

-- Redraws every button, and the PHASE III buttons of the independents,
-- after the game is set up or loaded
function showGameButtons()
  for _, name in ipairs(buttonOrder) do
    if not ALWAYS_ON[name] then self.editButton(shownButton(name)) end
  end
  for independent in pairs(INDEPENDENT_CARDS) do
    local board = getObjectFromGUID(gameEntities[independent].board)
    if board ~= nil then board.call('setEnabled', {gameStarted}) end
  end
end

-- This only exists to avoid getting an error msg when clicking buttons that only function as labels
function noFunction()
end

-- Send a warning to the player who clicked, or to everyone
function warn(message, playerColor)
  if playerColor ~= nil then
    broadcastToColor(message, playerColor, {1, 0.4, 0.4})
  else
    broadcastToAll(message, {1, 0.4, 0.4})
  end
end

----------------------------------------------------------------------------
-- 3. Load, save and refresh
----------------------------------------------------------------------------

shareCounts = {}       -- shareCounts[holder][company] = number of shares
lastSharesPushed = {}  -- last share label sent to each board, to skip unchanged updates
lastTooltips = {}      -- last payout tooltips, to skip unchanged updates
privateOwners = {}     -- privateOwners[independent] = seat or company holding its card
zoneCardNames = {}     -- zoneCardNames[holder][card name] = true, from the last refresh
markerCardHolders = {} -- markerCardHolders[private name] = seat or company holding a MARKER_PRIVATES card
gameLog = {}

function onSave()
  return JSON.encode({
    gameEntities = gameEntities,
    gameLog = gameLog,
    independents = independentsForSave(),
    phaseIII = phaseIII,
    incomePaid = incomePaid,
    gamePlayers = gamePlayers,
    currentRound = currentRound,
    roundSet = roundSet,
    operated = operated,
    gameStarted = gameStarted,
    autoSetup = autoSetup,
    autoDraft = autoDraft,
    draftRunning = draftRunning,
    removedEntities = removedEntityList(),
  })
end

function onLoad(saved_data)
  createBankButtons()
  resetOperations()
  if saved_data ~= nil and saved_data ~= '' then
    local loaded_data = JSON.decode(saved_data)
    -- Only the money comes from the save: names, boards, zones and colors come
    -- from this script, so a renamed company (BO -> B&O in v0.22) still works.
    for key, saved in pairs(loaded_data.gameEntities or {}) do
      local entity = gameEntities[tonumber(key)]
      if entity ~= nil and saved.treasury ~= nil then
        entity.treasury = saved.treasury
      end
    end
    gameLog = loaded_data.gameLog or {}
    loadIndependents(loaded_data.independents)
    phaseIII = loaded_data.phaseIII == true
    incomePaid = loaded_data.incomePaid == true
    gamePlayers = loaded_data.gamePlayers
    currentRound = loaded_data.currentRound or 1
    roundSet = loaded_data.roundSet or 1
    operated = loaded_data.operated or {}
    gameStarted = loaded_data.gameStarted ~= false  -- saves before v0.21 had a game going
    autoSetup = loaded_data.autoSetup ~= false
    autoDraft = loaded_data.autoDraft ~= false
    draftRunning = loaded_data.draftRunning == true
    removedEntities = {}
    for _, entity in ipairs(loaded_data.removedEntities or {}) do removedEntities[entity] = true end
    broadcastToAll(gameStarted and 'Save game Loaded' or NOT_STARTED_MESSAGE)
  else
    gameStarted = false
    gameLog = {}
    broadcastToAll(NOT_STARTED_MESSAGE)
  end
  -- Wait one frame so the other boards have created their buttons
  Wait.frames(function()
    showGameButtons()
    showNewGameConfirmation(false)
    updateTreasuryLabels()
    updateLog()
    pushRoundButton()
    pushOperatingOrder()
  end, 1)
  Wait.time(refresh, REFRESH_INTERVAL, -1)
end

-- Runs every REFRESH_INTERVAL seconds
function refresh()
  for _, holder in ipairs(shareHolders()) do syncZone(holder) end
  updateShareCounts()
  if gameStarted and not draftRunning then
    checkIndependents()
    checkPrivateMarkers()
  end
  checkPrices()
  checkPresidentSales()
  checkOperatingOrder()
  payoutTooltipUpdate()
  privateIncomeTooltipUpdate()
end

-- Update the Treasury labels for all entities
function updateTreasuryLabels()
  for entity = FIRST_SEAT, LAST_PRIVATE do
    local board = getObjectFromGUID(gameEntities[entity].board)
    if board ~= nil then
      board.call('updateTreasury', {gameEntities[entity].treasury})
    end
  end
  editBankButton('bankTreasuryLabel', {label = '$' .. gameEntities[BANK].treasury})
end

----------------------------------------------------------------------------
-- 4. Keypad
----------------------------------------------------------------------------

-- Returns the value on the keypad as a number, or nil if there is no valid value
function getOperationValue()
  local value = tonumber(string.match(buttonParameters.operationValueLabel.label, '%d+'))
  if value == nil or value <= 0 then return nil end
  return value
end

function setOperationValue(digits)
  editBankButton('operationValueLabel', {label = '$' .. digits})
  payoutTooltipUpdate()
end

-- Clear the current transfer value
function operationValueClear()
  setOperationValue('')
end

-- Adds a digit to the value
function numberPressed(digit)
  local digits = string.match(buttonParameters.operationValueLabel.label, '%d+') or ''
  if digits == '0' then digits = '' end -- a lone 0 (a $0 run to withhold); no leading zeros
  if #digits >= MAX_DIGITS then return end
  setOperationValue(digits .. digit)
end

-- Removes the last digit typed
function keypadBackspace()
  local digits = string.match(buttonParameters.operationValueLabel.label, '%d+') or ''
  if digits ~= '' then
    setOperationValue(string.sub(digits, 1, -2))
  end
end

----------------------------------------------------------------------------
-- 5. FROM / TO / payout company selection
--
-- Clicking FROM, TO or SELECT COMPANY marks that slot as waiting (-1), and the
-- next entity clicked fills it. Clicking an entity first and the slot after
-- also works (waitForSelection).
----------------------------------------------------------------------------

-- How each selection slot looks when empty and when waiting for a click
local slots = {
  from    = {button = 'buttonFrom',          empty = 'FROM:',           waiting = 'SELECT WHO FROM', prefix = 'FROM:\n'},
  to      = {button = 'buttonTo',            empty = 'TO:',             waiting = 'SELECT WHO TO',   prefix = 'TO:\n'},
  payout  = {button = 'buttonPayoutCompany', empty = 'COMPANY:',        waiting = 'SELECT\nCOMPANY:', prefix = ''},
}
selected = {from = 0, to = 0, payout = 0}

local function showSlot(slot, state)
  local s = slots[slot]
  local changes = {label = s.empty, color = LIGHT_GREY, font_color = BLACK}
  if state == 'waiting' then
    changes = {label = s.waiting, color = WHITE, font_color = BLACK}
  elseif state == 'selected' then
    local data = gameEntities[selected[slot]]
    changes = {label = s.prefix .. data.name, color = data.color, font_color = data.font_color}
  end
  if slot == 'payout' then
    changes.font_size = (state == 'selected') and 250 or 120
  end
  editBankButton(s.button, changes)
end

-- Clear the current transfer value, FROM, TO and payout company
function resetOperations()
  selected = {from = 0, to = 0, payout = 0}
  waitForSelection = false
  for slot in pairs(slots) do showSlot(slot, 'empty') end
  editBankButton('operationValueLabel', {label = '$'})
end

-- Starts waiting for an entity click in a slot. Only one slot waits at a time.
local function pressSlot(slot)
  if waitForSelection then
    selected[slot] = -1
    selectEntity(lastSelected)
    return
  end
  for other, value in pairs(selected) do
    if other ~= slot and value == -1 then return end
  end
  selected[slot] = -1
  showSlot(slot, 'waiting')
end

function buttonPressFrom() pressSlot('from') end
function buttonPressTo() pressSlot('to') end
function buttonPressPayoutCompany() pressSlot('payout') end

-- Fills the waiting slot with the entity clicked
function selectEntity(entity)
  local slot = nil
  if selected.from == -1 then
    slot = 'from'
  elseif selected.to == -1 then
    slot = 'to'
  elseif selected.payout == -1 and canPayOut(entity) then
    slot = 'payout'
  end

  if slot == nil then
    lastSelected = entity
    waitForSelection = true
    return
  end
  selected[slot] = entity
  waitForSelection = false
  showSlot(slot, 'selected')
  if slot == 'payout' then payoutTooltipUpdate() end
end

----------------------------------------------------------------------------
-- 6. Money transfers
----------------------------------------------------------------------------

-- Warns and returns false while no game is set up
function requireGame(playerColor)
  if gameStarted then return true end
  warn(NOT_STARTED_MESSAGE, playerColor)
  return false
end

function buttonPressTransfer(obj, playerColor)
  local value = getOperationValue()
  if not requireGame(playerColor) then
    return
  elseif value == nil then
    warn('Type a value greater than $0 first', playerColor)
  elseif not hasTreasury(selected.from) or not hasTreasury(selected.to) then
    warn('Select who pays (FROM) and who receives (TO) first', playerColor)
  elseif selected.from == selected.to then
    warn('FROM and TO are the same', playerColor)
  elseif transferFunds(value, selected.to, selected.from, playerColor) then
    operationValueClear()
  end
end

-- Transfer values between target and source treasury.
-- Only the Bank may go below $0 (that means the Bank is broken).
-- Returns true if the transfer happened.
function transferFunds(transferValue, target, source, playerColor)
  local value = tonumber(transferValue)
  if value == nil or value <= 0 then return false end
  if not hasTreasury(target) or not hasTreasury(source) or target == source then return false end

  local sourceEntity = gameEntities[source]
  local targetEntity = gameEntities[target]
  if source ~= BANK and sourceEntity.treasury < value then
    warn(sourceEntity.name .. ' only has $' .. sourceEntity.treasury .. ', cannot pay $' .. value, playerColor)
    return false
  end

  local bankBefore = gameEntities[BANK].treasury
  targetEntity.treasury = targetEntity.treasury + value
  sourceEntity.treasury = sourceEntity.treasury - value

  updateTreasuryLabels()
  local message = 'Transferred $' .. value .. ' from ' .. sourceEntity.name .. ' to ' .. targetEntity.name
  printToAll(message)
  insertToLog(message)

  if bankBefore >= 0 and gameEntities[BANK].treasury < 0 then
    broadcastToAll('The Bank is broken! ($' .. gameEntities[BANK].treasury .. ')', {1, 0.2, 0.2})
    insertToLog('The Bank is broken')
  end
  return true
end

----------------------------------------------------------------------------
-- 7. Dividends
----------------------------------------------------------------------------

-- Per share and retained values for a run. Runs are multiples of $10.
function payoutValues(kind, runValue)
  if kind == 'payfull' then
    return runValue / 10, 0
  elseif kind == 'payhalf' then
    local half = runValue / 2
    return (half + (half % 10)) / 10, half - (half % 10)
  end
  return 0, runValue -- withhold
end

function payoutTooltipUpdate()
  local runValue = getOperationValue()
  local company = selected.payout
  local full, half, withhold = '', '', ''
  if isIndependent(company) and runValue ~= nil then
    local name = gameEntities[company].name
    local note = name .. ' is an independent railroad: its revenue is always split 50/50 (use PAY HALF)'
    local owner = privateOwners[company]
    local state = independents[company]
    full, withhold = note, note
    if state.status == 'closed' then
      half = name .. ' is closed'
    elseif state.status == 'bought' then
      half = name .. ' was bought by ' .. gameEntities[state.boughtBy].name
    elseif owner == nil then
      half = 'Nobody owns ' .. name .. ' yet'
    elseif not isSeat(owner) then
      half = name .. ' belongs to ' .. gameEntities[owner].name
    else
      half = gameEntities[owner].name .. ' will be paid $' .. runValue / 2 .. '\n' .. name .. ' will keep $' .. runValue / 2
    end
  elseif isCompany(company) and runValue ~= nil and shareCounts[FIRST_SEAT] ~= nil then
    local companyName = gameEntities[company].name
    local perShareFull = payoutValues('payfull', runValue)
    local perShareHalf, retained = payoutValues('payhalf', runValue)

    local fullLines, halfLines = {}, {}
    for seat = FIRST_SEAT, LAST_SEAT do
      local shares = shareCounts[seat][company]
      if shares > 0 then
        table.insert(fullLines, gameEntities[seat].name .. ' will be paid $' .. shares * perShareFull)
        table.insert(halfLines, gameEntities[seat].name .. ' will be paid $' .. shares * perShareHalf)
      end
    end
    local companyShares = shareCounts[company][company]
    if companyShares > 0 then
      table.insert(fullLines, companyName .. ' will be paid $' .. companyShares * perShareFull)
    end
    if companyShares > 0 or retained > 0 then
      table.insert(halfLines, companyName .. ' will be paid $' .. (companyShares * perShareHalf + retained) ..
        '\n($' .. companyShares * perShareHalf .. ' in company shares + $' .. retained .. ' retained)')
    end
    full = table.concat(fullLines, '\n')
    half = table.concat(halfLines, '\n')
    withhold = companyName .. ' will Withhold $' .. runValue
  end
  setTooltip('payFullButton', full)
  setTooltip('payHalfButton', half)
  setTooltip('WithholdButton', withhold)
end

function setTooltip(buttonName, tooltip)
  if lastTooltips[buttonName] ~= tooltip then
    lastTooltips[buttonName] = tooltip
    editBankButton(buttonName, {tooltip = tooltip})
  end
end

function payFullDividends(obj, playerColor) payDividends('payfull', playerColor) end
function payHalfDividends(obj, playerColor) payDividends('payhalf', playerColor) end
function withholdDividends(obj, playerColor) payDividends('withhold', playerColor) end

function payDividends(kind, playerColor)
  local runValue = getOperationValue()
  local company = selected.payout
  if not requireGame(playerColor) then return end
  if not canPayOut(company) then
    warn('Select a company first', playerColor)
    return
  end
  -- A corporation with no train runs $0 (its first OR): type 0 and WITHHOLD
  local typed = tonumber(string.match(buttonParameters.operationValueLabel.label, '%d+'))
  if runValue == nil and kind == 'withhold' and typed == 0 and isCompany(company) then runValue = 0 end
  if runValue == nil then
    warn('Type the run value first (0 and WITHHOLD when it ran nothing)', playerColor)
    return
  end
  if isIndependent(company) then
    payIndependent(company, kind, runValue, playerColor)
    return
  end

  local perShare, retained = payoutValues(kind, runValue)
  -- Count again now, so a share moved in the last half second is counted right
  for seat = FIRST_SEAT, LAST_SEAT do
    transferFunds(countSharesNow(seat, company) * perShare, seat, BANK)
  end
  transferFunds(retained + countSharesNow(company, company) * perShare, company, BANK)
  incomePaid = false
  resetOperations()
  payoutTooltipUpdate()
  markOperated(company)
  payoutPriceMove(company, math.floor(perShare * 10 + 0.5))   -- a whole number, also in Lua 5.3+
end

-- An independent railroad splits its revenue 50/50, with no rounding,
-- between its owner and its own treasury (rule 6.72). It cannot withhold.
function payIndependent(independent, kind, runValue, playerColor)
  local name = gameEntities[independent].name
  if kind ~= 'payhalf' then
    warn(name .. ' is an independent railroad: its revenue is always split 50/50. Use PAY HALF', playerColor)
    return
  end
  local state = independents[independent]
  if state.status == 'closed' then
    warn(name .. ' is closed', playerColor)
    return
  end
  if state.status == 'bought' then
    warn(name .. ' was bought by ' .. gameEntities[state.boughtBy].name .. ': its train now runs for that corporation', playerColor)
    return
  end
  local owner = findPrivateOwnerNow(independent)
  if owner == nil then
    warn('Nobody owns ' .. name .. ': put its private card on a player board', playerColor)
    return
  end
  if not isSeat(owner) then
    warn(name .. ' belongs to ' .. gameEntities[owner].name .. ': its train now runs for that corporation', playerColor)
    return
  end
  transferFunds(runValue / 2, owner, BANK)
  transferFunds(runValue / 2, independent, BANK)
  incomePaid = false
  resetOperations()
  payoutTooltipUpdate()
  markOperated(independent)
end

----------------------------------------------------------------------------
-- 7b. Independent railroads: starting treasury, purchase and closing
--
-- The Bank watches where the Big 4 and Michigan Southern private cards are:
--   card arrives on a player board  -> the bank gives its starting treasury (once)
--   card arrives on a corporation   -> its treasury goes to that corporation (rule 6.92)
--   PHASE III button (on the independent's board) -> unbought ones close and
--                                      their treasury goes back to the bank (rule 8.1)
-- A card must stay on a board for OWNER_STABLE_TICKS refreshes, and cards held in a
-- player's hand are ignored, so dragging a card across a board does nothing.
----------------------------------------------------------------------------

independents = {}  -- independents[entity] = {funded = bool, status = 'open'|'bought'|'closed', boughtBy = entity}
phaseIII = false
ownerTracking = {known = false, seen = {}, stable = {}, confirmed = {}}
local legacySave = false   -- loaded a save from before v0.17, with no independent state
local lastStatusPushed = {}

function resetIndependents()
  for independent in pairs(INDEPENDENT_CARDS) do
    independents[independent] = {funded = false, status = 'open'}
  end
  phaseIII = false
end
resetIndependents()

-- Saved as a list: JSON turns sparse number keys into strings
function independentsForSave()
  local list = {}
  for independent, state in pairs(independents) do
    table.insert(list, {entity = independent, funded = state.funded, status = state.status, boughtBy = state.boughtBy})
  end
  return list
end

function loadIndependents(list)
  resetIndependents()
  legacySave = (list == nil)
  for _, item in ipairs(list or {}) do
    independents[item.entity] = {funded = item.funded == true, status = item.status or 'open', boughtBy = item.boughtBy}
  end
  ownerTracking = {known = false, seen = {}, stable = {}, confirmed = {}}
  markerTracking = {known = false, seen = {}, stable = {}, confirmed = {}}
end

-- Runs after every share count. The first run only records where the cards are.
function checkIndependents()
  local t = ownerTracking
  if not t.known then
    for independent in pairs(INDEPENDENT_CARDS) do
      local owner = privateOwners[independent]
      t.confirmed[independent], t.seen[independent], t.stable[independent] = owner, owner, OWNER_STABLE_TICKS
      if legacySave then
        -- Older saves: guess the state from the table
        local state = independents[independent]
        state.funded = isSeat(owner) or isCompany(owner) or gameEntities[independent].treasury > 0
        if isCompany(owner) then state.status, state.boughtBy = 'bought', owner end
      end
    end
    t.known, legacySave = true, false
    pushIndependentStatus()
    return
  end

  for independent in pairs(INDEPENDENT_CARDS) do
    local owner = privateOwners[independent]
    if owner == t.seen[independent] then
      t.stable[independent] = t.stable[independent] + 1
    else
      t.seen[independent], t.stable[independent] = owner, 1
    end
    if t.stable[independent] == OWNER_STABLE_TICKS and owner ~= t.confirmed[independent] then
      t.confirmed[independent] = owner
      independentMoved(independent, owner)
    end
  end
end

-- Same for the privates with markers: when a card stays on a new player board
-- or charter (bought in the draft, by hand or by a corporation), its markers
-- follow it. The first run only records where the cards are.
markerTracking = {known = false, seen = {}, stable = {}, confirmed = {}}

function checkPrivateMarkers()
  local t = markerTracking
  for _, name in ipairs(MARKER_PRIVATES) do
    local holder = markerCardHolders[name]
    if not t.known then
      t.confirmed[name], t.seen[name], t.stable[name] = holder, holder, OWNER_STABLE_TICKS
    else
      if holder == t.seen[name] then
        t.stable[name] = t.stable[name] + 1
      else
        t.seen[name], t.stable[name] = holder, 1
      end
      if t.stable[name] == OWNER_STABLE_TICKS and holder ~= t.confirmed[name] then
        t.confirmed[name] = holder
        if holder ~= nil then Global.call('movePrivateMarkers', {name, gameEntities[holder].board}) end
      end
    end
  end
  t.known = true
end

function independentMoved(independent, owner)
  local state = independents[independent]
  if state.status ~= 'open' or owner == nil then return end
  if isSeat(owner) and not state.funded then
    fundIndependent(independent, owner)
  elseif isCompany(owner) then
    buyIndependent(independent, owner)
  end
end

-- Rule 3.23: the independent gets its list price as starting treasury
function fundIndependent(independent, owner)
  local name = gameEntities[independent].name
  independents[independent].funded = true
  transferFunds(START_TREASURY[independent], independent, BANK)
  Global.call('placeIndependentToken', {INDEPENDENT_CARDS[independent]})
  broadcastToAll(name .. ' now belongs to ' .. gameEntities[owner].name .. ' and got its $' .. START_TREASURY[independent] .. ' starting treasury')
end

-- Rule 6.92: the buying corporation gets the independent's treasury, train and token
function buyIndependent(independent, corporation)
  local name = gameEntities[independent].name
  local corporationName = gameEntities[corporation].name
  local state = independents[independent]
  state.status, state.boughtBy, state.funded = 'bought', corporation, true
  local amount = gameEntities[independent].treasury
  if amount > 0 then transferFunds(amount, corporation, independent) end
  insertToLog(corporationName .. ' bought ' .. name)
  broadcastToAll(corporationName .. ' bought ' .. name .. ': its $' .. amount .. ' treasury went to ' .. corporationName ..
    '. Pay the owner with a transfer, move the 2-train to ' .. corporationName .. ' and replace the token.')
  pushIndependentStatus()
end

-- Called by the PHASE III button on an independent's board.
-- Rule 8 and 8.1: unbought independents close; their treasury goes back to the bank.
function startPhaseIII(parameters)
  local playerColor = parameters and parameters[1]
  if not requireGame(playerColor) then return end
  if phaseIII then
    warn('Phase III has already started', playerColor)
    return
  end
  phaseIII = true
  insertToLog('Phase III started')
  broadcastToAll('Phase III: remove the private companies (the Mail Contract stays if a corporation owns it)')
  for independent = FIRST_PRIVATE, LAST_PRIVATE do
    local state = independents[independent]
    if isIndependent(independent) and state.status == 'open' then
      local name = gameEntities[independent].name
      local amount = gameEntities[independent].treasury
      if amount > 0 then transferFunds(amount, BANK, independent) end
      state.status = 'closed'
      insertToLog(name .. ' closed')
      broadcastToAll(name .. ' closed: its $' .. amount .. ' went back to the bank. Remove its train and token.')
    end
  end
  pushIndependentStatus()
end

-- Shows BOUGHT BY / CLOSED on the independents' boards
function pushIndependentStatus()
  for independent in pairs(INDEPENDENT_CARDS) do
    local state = independents[independent]
    local text = ''
    if state.status == 'bought' then
      text = 'BOUGHT BY ' .. gameEntities[state.boughtBy].name
    elseif state.status == 'closed' then
      text = 'CLOSED'
    end
    local board = getObjectFromGUID(gameEntities[independent].board)
    if board ~= nil and lastStatusPushed[independent] ~= text then
      board.call('setStatus', {text})
      lastStatusPushed[independent] = text
    end
  end
end

----------------------------------------------------------------------------
-- 7c. Private income (rules 4.2A and 6.1A)
--
-- At the start of each operating round the bank pays each private company's
-- income to whoever holds its card: a player (seat board) or a corporation
-- (its charter). The independents (Big 4, Michigan Southern) have no income:
-- they operate instead. Phase III removes the privates, so they stop paying.
----------------------------------------------------------------------------

-- Income of each private, as in PRIVATE_INFO in Global.lua (a test checks
-- they match). The Mail Contract ($0) only adds to its owner's routes.
PRIVATE_INCOME = {
  ['Little Miami'] = 15, ['Boomtown'] = 10,
  ['Lake Shore Line'] = 15, ['Michigan Central'] = 15, ['Ohio & Indiana'] = 15,
  ['Steamboat Company'] = 10, ['Meat Packing Company'] = 15, ['Tunnel Blasting Company'] = 20,
  ['Chicago and Western Indiana'] = 10,
}
INCOME_CONFIRM_SECONDS = 4
-- True once the income is paid, false again when a railroad pays out.
-- A second click before that asks for confirmation (a double click).
incomePaid = false
local incomeConfirming = false

-- Who gets what: a list of {holder, total, privates = {names}}, seats first.
-- namesOf(holder) gives the set of card names on that holder's board.
function privateIncomes(namesOf)
  local list, seen = {}, {}
  for holder = FIRST_SEAT, LAST_COMPANY do
    local privates = {}
    for name in pairs(namesOf(holder) or {}) do
      if PRIVATE_INCOME[name] ~= nil and not seen[name] then
        seen[name] = true
        table.insert(privates, name)
      end
    end
    if #privates > 0 then
      table.sort(privates)
      local total = 0
      for _, name in ipairs(privates) do total = total + PRIVATE_INCOME[name] end
      table.insert(list, {holder = holder, total = total, privates = privates})
    end
  end
  return list
end

-- 'Seat 1 $25 (Lake Shore Line $15, Steamboat Company $10)'
local function incomeLine(item)
  local parts = {}
  for _, name in ipairs(item.privates) do table.insert(parts, name .. ' $' .. PRIVATE_INCOME[name]) end
  return gameEntities[item.holder].name .. ' $' .. item.total .. ' (' .. table.concat(parts, ', ') .. ')'
end

-- The button's tooltip shows who will be paid, from the last refresh
function privateIncomeTooltipUpdate()
  if incomeConfirming then return end
  local tooltip
  if phaseIII then
    tooltip = 'Phase III has started: the private companies are gone and pay no income'
  else
    local lines = {'Start of each operating round: the bank pays each private company\'s income to its owner'}
    for _, item in ipairs(privateIncomes(function(holder) return zoneCardNames[holder] end)) do
      table.insert(lines, incomeLine(item))
    end
    tooltip = table.concat(lines, '\n')
  end
  setTooltip('privateIncomeButton', tooltip)
end

local function showIncomeButton(confirm)
  if confirm then
    editBankButton('privateIncomeButton', {label = 'PAY INCOME AGAIN?', color = {170/255, 0, 0}, font_color = WHITE})
  else
    editBankButton('privateIncomeButton', {label = 'PRIVATE INCOME', color = LIGHT_GREY, font_color = BLACK})
  end
end

function buttonPressPrivateIncome(obj, playerColor)
  if not requireGame(playerColor) then return end
  if draftRunning then
    warn('Finish the private draft first', playerColor)
    return
  end
  if phaseIII then
    warn('Phase III has started: the private companies are gone and pay no income', playerColor)
    return
  end
  -- Look again now, so a card moved in the last half second is counted right
  local incomes = privateIncomes(function(holder)
    local _, names = scanZone(holder)
    return names
  end)
  if #incomes == 0 then
    warn('No private company with income is on a player board or a corporation charter', playerColor)
    return
  end
  if incomePaid and not incomeConfirming then
    incomeConfirming = true
    showIncomeButton(true)
    warn('Private income was already paid, and no railroad has paid out since. Click again to pay it again.', playerColor)
    Wait.time(function()
      if incomeConfirming then
        incomeConfirming = false
        showIncomeButton(false)
      end
    end, INCOME_CONFIRM_SECONDS)
    return
  end
  if incomeConfirming then
    incomeConfirming = false
    showIncomeButton(false)
  end

  local lines = {}
  local steamboatOwner = nil
  for _, item in ipairs(incomes) do
    transferFunds(item.total, item.holder, BANK)
    table.insert(lines, incomeLine(item))
    for _, name in ipairs(item.privates) do
      if name == 'Steamboat Company' and isSeat(item.holder) then steamboatOwner = item.holder end
    end
  end
  incomePaid = true
  insertToLog('Private income paid')
  broadcastToAll('Private income: ' .. table.concat(lines, '; '), {1, 1, 1})
  -- Rule notes, Steamboat Company: before a corporation buys it, its owner
  -- assigns the port marker during the private income step
  if steamboatOwner ~= nil then
    broadcastToAll(gameEntities[steamboatOwner].name .. ': you may assign the Steamboat port marker to a corporation or independent now', {1, 1, 1})
  end
  privateIncomeTooltipUpdate()
end

----------------------------------------------------------------------------
-- 8. Game log
----------------------------------------------------------------------------

LOG_LINES_PER_PAGE = 12
logPage = 1

function nextLogPage() updateLog(logPage + 1) end
function prevLogPage() updateLog(logPage - 1) end

-- Adds a line at the top of the log and shows page 1
function insertToLog(message)
  table.insert(gameLog, 1, (#gameLog + 1) .. ' - ' .. message)
  updateLog()
end

-- Shows or hides a log page arrow
local function setLogArrow(buttonName, labelName, enabled)
  local size = enabled and 200 or 0
  editBankButton(buttonName, {width = size, height = size})
  editBankButton(labelName, {font_color = enabled and BLACK or {128/255, 128/255, 128/255}})
end

-- The log label is centred on the Bank, so a line wider than this spills over
-- the keypad and off the Bank: longer entries wrap, continuation indented.
LOG_LINE_WIDTH = 44
LOG_INDENT = '      '

-- Splits one log entry into display lines of at most LOG_LINE_WIDTH characters
function wrapLogEntry(entry)
  local lines, line = {}, ''
  for word in entry:gmatch('%S+') do
    local candidate = line == '' and word or line .. ' ' .. word
    if #candidate <= LOG_LINE_WIDTH or line == '' or line == LOG_INDENT then
      line = line == LOG_INDENT and LOG_INDENT .. word or candidate
    else
      table.insert(lines, line)
      line = LOG_INDENT .. word
    end
  end
  if line ~= '' then table.insert(lines, line) end
  return lines
end

-- Pages of display lines: whole entries, at most LOG_LINES_PER_PAGE lines a page
function logPages()
  local pages, page = {}, {}
  for _, entry in ipairs(gameLog) do
    local lines = wrapLogEntry(entry)
    if #page > 0 and #page + #lines > LOG_LINES_PER_PAGE then
      table.insert(pages, page)
      page = {}
    end
    for _, line in ipairs(lines) do table.insert(page, line) end
  end
  if #page > 0 or #pages == 0 then table.insert(pages, page) end
  return pages
end

-- Shows a page of the log. Without pageToShow it shows page 1.
function updateLog(pageToShow)
  local pages = logPages()
  local totalPages = #pages
  logPage = math.min(math.max(pageToShow or 1, 1), totalPages)

  setLogArrow('prevLogPageButton', 'prevLogPageLabel', logPage > 1)
  setLogArrow('nextLogPageButton', 'nextLogPageLabel', logPage < totalPages)

  editBankButton('logPageLabel', {label = logPage .. ' / ' .. totalPages})
  local text = ''
  for _, line in ipairs(pages[logPage]) do text = text .. line .. '\n' end
  editBankButton('gameLogLabel', {label = text})
end

----------------------------------------------------------------------------
-- 9. Zones and share counting
--
-- Every seat, company and the stock market has a scripting zone that follows
-- its board. Share cards in the zone (loose or in a deck) are counted:
-- 'PR Share' counts 1, 'PR President Share' counts 2.
----------------------------------------------------------------------------

local function closeEnough(a, b)
  return math.abs(a.x - b.x) < 0.01 and math.abs(a.y - b.y) < 0.01 and math.abs(a.z - b.z) < 0.01
end

-- Moves the zone of an entity to its board, only if the board moved
function syncZone(entity)
  local data = gameEntities[entity]
  local board = getObjectFromGUID(data.board)
  local zone = getObjectFromGUID(data.zone or '')
  if board == nil or zone == nil then return end
  local position, rotation = board.getPosition(), board.getRotation()
  if not closeEnough(position, zone.getPosition()) then zone.setPosition(position) end
  if not closeEnough(rotation, zone.getRotation()) then zone.setRotation(rotation) end
end

-- Share value of a card name for one company
function shareOfCard(cardName, company)
  local name = gameEntities[company].name
  if cardName == name .. ' Share' then return 1 end
  if cardName == name .. ' President Share' then return 2 end
  return 0
end

-- Calls fn with the name of every card in the zone of one holder (loose or in a deck)
local function forEachCardName(holder, fn)
  local zone = getObjectFromGUID(gameEntities[holder].zone or '')
  if zone == nil then return end
  for _, object in ipairs(zone.getObjects()) do
    if object.held_by_color ~= nil then
      -- in a player's hand: not on the board yet
    elseif object.type == 'Card' then
      fn(object.getName())
    elseif object.type == 'Deck' then
      for _, card in ipairs(object.getObjects()) do fn(card.name) end
    end
  end
end

-- Counts the shares of every company in the zone of one holder.
-- Also returns the set of card names found, to locate private cards, and the
-- number of certificates (rule 5.41: a share, a President certificate or a
-- private company counts one).
function scanZone(holder)
  local counts, names, certificates = {}, {}, 0
  for company = FIRST_COMPANY, LAST_COMPANY do counts[company] = 0 end
  forEachCardName(holder, function(cardName)
    names[cardName] = true
    local isShare = false
    for company = FIRST_COMPANY, LAST_COMPANY do
      local share = shareOfCard(cardName, company)
      counts[company] = counts[company] + share
      if share > 0 then isShare = true end
    end
    if isShare or PRIVATE_CARDS[cardName] then certificates = certificates + 1 end
  end)
  return counts, names, certificates
end

-- The seat or corporation that holds the private card of an independent railroad, or nil
function findPrivateOwnerNow(independent)
  for holder = FIRST_SEAT, LAST_COMPANY do
    local _, names = scanZone(holder)
    if names[INDEPENDENT_CARDS[independent]] then return holder end
  end
  return nil
end

function countSharesNow(holder, company)
  local counts = scanZone(holder)
  return counts[company]
end

-- Number of shares of a company on a board, from the last refresh.
-- parameters[1] is the holder entity, parameters[2] the company entity.
function countShares(parameters)
  local counts = shareCounts[parameters[1]]
  if counts == nil then return countSharesNow(parameters[1], parameters[2]) end
  return counts[parameters[2]]
end

-- The share list a board shows: a company board only shows its own shares
local function shareList(holder)
  local list = {}
  for company = FIRST_COMPANY, LAST_COMPANY do
    local count = shareCounts[holder][company]
    if count > 0 and (not isCompany(holder) or company == holder) then
      table.insert(list, {name = gameEntities[company].name, count = count})
    end
  end
  return list
end

-- Sends the share list to a board, only if it changed. A seat's list also
-- carries its certificate line (list.header) and list.over when over a limit.
local function pushShares(holder, list)
  local key = (list.header or '') .. (list.over and '!' or '') .. (list.holding or '') .. ';'
  for _, item in ipairs(list) do key = key .. item.count .. item.name .. (item.over and '!' or '') .. ';' end
  if lastSharesPushed[holder] == key then return end
  local board = getObjectFromGUID(gameEntities[holder].board)
  if board ~= nil then
    board.call('setShares', list)
    lastSharesPushed[holder] = key
  end
end

-- Recounts all shares, finds the owners of the independent railroads
-- and updates the labels on the boards that changed
function updateShareCounts()
  local owners, markerHolders = {}, {}
  local lists = {}
  for _, holder in ipairs(shareHolders()) do
    local counts, names, certificates = scanZone(holder)
    shareCounts[holder] = counts
    certificateCounts[holder] = certificates
    zoneCardNames[holder] = names
    for independent, cardName in pairs(INDEPENDENT_CARDS) do
      if names[cardName] and holder ~= STOCK_MARKET and owners[independent] == nil then
        owners[independent] = holder
      end
    end
    for _, cardName in ipairs(MARKER_PRIVATES) do
      if names[cardName] and holder ~= STOCK_MARKET and markerHolders[cardName] == nil then
        markerHolders[cardName] = holder
      end
    end
    lists[holder] = shareList(holder)
  end
  privateOwners = owners
  markerCardHolders = markerHolders
  checkLimits(lists)
  checkPresidents()
  for _, holder in ipairs(shareHolders()) do pushShares(holder, lists[holder]) end
end

----------------------------------------------------------------------------
-- 9b. Holding and certificate limits (rules 5.36, 5.4; 2 player variant)
--
-- The Bank only warns, it never blocks: each seat board shows its
-- certificates and the limit, in red when over a limit, and a message goes
-- out when a seat goes over. A corporation counts as closed (8.2) once none
-- of its shares is on a seat, a charter or the stock market for a while.
----------------------------------------------------------------------------

-- Every private card counts one certificate for a player (5.41). Privates
-- held by corporations are on charters, so they never count (5.42).
PRIVATE_CARDS = {['Big 4'] = true, ['Michigan Southern'] = true, ['Mail Contract'] = true}
for name in pairs(PRIVATE_INCOME) do PRIVATE_CARDS[name] = true end

-- Certificate limit chart (5.4): CERTIFICATE_LIMITS[players][corporations]
CERTIFICATE_LIMITS = {
  [3] = {[4] = 11, [5] = 14},
  [4] = {[4] = 8, [5] = 10, [6] = 12},
  [5] = {[4] = 6, [5] = 8, [6] = 10, [7] = 11},
}
-- Two player variant (Lehmann): 70% and 19 certificates, 16 once a corporation closes
TWO_PLAYER_LIMIT, TWO_PLAYER_LIMIT_AFTER_CLOSE = 19, 16
HOLDING_LIMIT, TWO_PLAYER_HOLDING_LIMIT = 6, 7   -- in shares of 10%
CLOSED_STABLE_TICKS = 6    -- refreshes with no shares before a corporation counts as closed

certificateCounts = {}     -- certificateCounts[holder] = certificates on its board
gamePlayers = nil          -- number of players, set by newGame and saved
local noSharesTicks = {}   -- noSharesTicks[company] = refreshes in a row with no shares found
local limitState = nil     -- limitState[seat] = {certificates = bool, [company] = bool}: over a limit

-- Players in the game: from newGame, or the seats not removed (old saves)
function currentPlayerCount()
  if gamePlayers ~= nil then return gamePlayers end
  local count = 0
  for seat = FIRST_SEAT, LAST_SEAT do
    if not removedEntities[seat] then count = count + 1 end
  end
  return count
end

-- Corporations removed at setup, and those closed since
function corporationsOut()
  local removed, closed = 0, 0
  for company = FIRST_COMPANY, LAST_COMPANY do
    if removedEntities[company] then
      removed = removed + 1
    elseif (noSharesTicks[company] or 0) >= CLOSED_STABLE_TICKS then
      closed = closed + 1
    end
  end
  return removed, closed
end

function certificateLimit()
  local players = currentPlayerCount()
  local removed, closed = corporationsOut()
  if players <= 2 then
    return closed > 0 and TWO_PLAYER_LIMIT_AFTER_CLOSE or TWO_PLAYER_LIMIT
  end
  local chart = CERTIFICATE_LIMITS[math.min(players, 5)]
  local corporations = LAST_COMPANY - FIRST_COMPANY + 1 - removed - closed
  local most = 4
  for row in pairs(chart) do most = math.max(most, row) end
  return chart[math.max(4, math.min(corporations, most))]
end

function holdingLimit()
  return currentPlayerCount() <= 2 and TWO_PLAYER_HOLDING_LIMIT or HOLDING_LIMIT
end

-- Adds the certificate line and the over-limit marks to the seats' share
-- lists, and warns when a seat goes over a limit
function checkLimits(lists)
  if not gameStarted then
    limitState = nil
    return
  end
  for company = FIRST_COMPANY, LAST_COMPANY do
    local total = 0
    for _, holder in ipairs(shareHolders()) do total = total + shareCounts[holder][company] end
    noSharesTicks[company] = total == 0 and (noSharesTicks[company] or 0) + 1 or 0
  end
  local limit, holding = certificateLimit(), holdingLimit()
  local first = limitState == nil   -- after a load: show, but do not warn
  limitState = limitState or {}
  for seat = FIRST_SEAT, LAST_SEAT do
    local list = lists[seat]
    local certificates = certificateCounts[seat]
    local state = limitState[seat] or {}
    limitState[seat] = state
    list.header = 'Certificates ' .. certificates .. '/' .. limit
    list.holding = holding * 10
    local over = certificates > limit
    list.over = over
    if over and not state.certificates and not first and not draftRunning then
      warn(gameEntities[seat].name .. ' holds ' .. certificates .. ' certificates; the limit is ' .. limit .. ' (rule 5.4)')
    end
    state.certificates = over
    for _, item in ipairs(list) do
      local company = nil
      for entity = FIRST_COMPANY, LAST_COMPANY do
        if gameEntities[entity].name == item.name then company = entity end
      end
      local tooMany = item.count > holding
      item.over = tooMany
      if tooMany then list.over = true end
      if tooMany and not state[company] and not first and not draftRunning then
        warn(gameEntities[seat].name .. ' holds ' .. item.count * 10 .. '% of ' .. item.name ..
          '; the limit is ' .. holding * 10 .. '% (rule 5.36)')
      end
      state[company] = tooMany
    end
    for company = FIRST_COMPANY, LAST_COMPANY do
      if (shareCounts[seat][company] or 0) <= holding then state[company] = false end
    end
  end
end

----------------------------------------------------------------------------
-- 9c. Presidents (rules 5.24, 5.34, 5.37)
--
-- When a corporation's President certificate first stays on a seat board,
-- the corporation is launched: Global.lua puts its home token on the map
-- (unless it is already there). When a player holds more of a corporation
-- than its President, the Bank warns that the President certificate changes
-- hands. It never moves the certificates itself.
----------------------------------------------------------------------------

local presidentTracking = nil   -- {seen = {}, stable = {}, confirmed = {}} per company
local presidentWarned = {}      -- presidentWarned[company] = the seat warned about, while it lasts

-- The seat holding the President certificate of a company, from the last refresh, or nil
function presidentSeat(company)
  local cardName = gameEntities[company].name .. ' President Share'
  for seat = FIRST_SEAT, LAST_SEAT do
    if zoneCardNames[seat] ~= nil and zoneCardNames[seat][cardName] then return seat end
  end
  return nil
end

-- The player who should be President instead, or nil: the one with the most
-- shares if that is more than the President's; ties go to the first seat
-- clockwise from the President (5.24).
function presidencyChallenger(company, president)
  local best, bestShares = nil, shareCounts[president][company]
  for step = 1, LAST_SEAT - FIRST_SEAT do
    local seat = (president - FIRST_SEAT + step) % (LAST_SEAT - FIRST_SEAT + 1) + FIRST_SEAT
    local shares = shareCounts[seat] and shareCounts[seat][company] or 0
    if not removedEntities[seat] and shares > bestShares then
      best, bestShares = seat, shares
    end
  end
  return best
end

function checkPresidents()
  if not gameStarted then
    presidentTracking = nil
    return
  end
  local first = presidentTracking == nil   -- after a load or a new game: only record
  presidentTracking = presidentTracking or {seen = {}, stable = {}, confirmed = {}}
  local t = presidentTracking
  for company = FIRST_COMPANY, LAST_COMPANY do
    local president = presidentSeat(company)
    local name = gameEntities[company].name
    if first then
      t.seen[company], t.stable[company], t.confirmed[company] = president, OWNER_STABLE_TICKS, president
    else
      if president == t.seen[company] then
        t.stable[company] = t.stable[company] + 1
      else
        t.seen[company], t.stable[company] = president, 1
      end
      if t.stable[company] == OWNER_STABLE_TICKS and president ~= t.confirmed[company] then
        local before = t.confirmed[company]
        t.confirmed[company] = president
        -- First President on a seat: the corporation is launched (5.34)
        if president ~= nil and before == nil and not draftRunning then
          Global.call('placeHomeToken', {name})
        end
      end
    end

    local challenger = nil
    if president ~= nil then challenger = presidencyChallenger(company, president) end
    if challenger ~= nil and presidentWarned[company] ~= challenger and not first and not draftRunning then
      local message = name .. ': ' .. gameEntities[challenger].name .. ' holds ' .. shareCounts[challenger][company] * 10 ..
        '%, more than the President, ' .. gameEntities[president].name .. ' (' .. shareCounts[president][company] * 10 ..
        '%). Swap the ' .. name .. ' President certificate for two of their shares (rules 5.24, 5.37)'
      warn(message)
      insertToLog(name .. ': ' .. gameEntities[challenger].name .. ' holds more than the President')
    end
    presidentWarned[company] = challenger
  end
end

----------------------------------------------------------------------------
-- 9d. Share prices (rules 4.31, 5.5)
--
-- Players keep one token of each corporation on the share price track at
-- the top of the map. The Bank reads where those tokens are: the column
-- gives the price; in a column, tokens higher up the map came first (4.31).
-- It logs each new price and says it in the chat. Later items (price moves, operating order, issue
-- and redeem) use sharePrice and priceOrder.
----------------------------------------------------------------------------

PRICE_TRACK = {0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 112, 124, 137, 150,
  165, 180, 195, 212, 230, 250, 270, 295, 320, 345, 375, 405, 440, 475, 510, 550}
-- Measured on the map image (6000 x 5176 px over 38.297 x 33.038 units,
-- centred on the Map at x -2.331, z 6.547): the left edge of the $0
-- column, the column width, and the top and bottom edges of the track.
TRACK_X0, TRACK_PITCH = -20.139, 1.1724
TRACK_Z_TOP, TRACK_Z_BOTTOM = 19.517, 14.813
TRACK_MARGIN = 0.3     -- a token may hang this far over the track's edge
SAME_ROW = 0.3         -- tokens closer than this in z are piled up: the lower one came first

sharePrices = {}       -- sharePrices[company] = {price, column, row} from the last refresh
priceTokens = {}       -- priceTokens[company] = {column, x, y, z, object}: its token on the track
local priceTracking = nil   -- {seen = {}, stable = {}, confirmed = {}} columns per company
local priceDoubleWarned = {}
pricesSettled = true   -- false while a price token is held, doubled or still moving

-- The track column (1 to #PRICE_TRACK) under a position, or nil off the track
function priceColumn(position)
  if position.z > TRACK_Z_TOP + TRACK_MARGIN or position.z < TRACK_Z_BOTTOM - TRACK_MARGIN then return nil end
  local width = TRACK_PITCH * #PRICE_TRACK
  local offset = position.x - TRACK_X0
  if offset < -TRACK_MARGIN or offset > width + TRACK_MARGIN then return nil end
  return math.max(1, math.min(#PRICE_TRACK, math.floor(offset / TRACK_PITCH) + 1))
end

-- Corporation tokens on the track: {company, column, x, y, z}. A token in
-- a player's hand does not count; the second result lists the companies
-- with a token in a hand, wherever it is.
function readPriceTokens()
  local companyByToken = {}
  for company = FIRST_COMPANY, LAST_COMPANY do
    companyByToken[gameEntities[company].name .. ' Token'] = company
  end
  local found, held = {}, {}
  for _, object in ipairs(getAllObjects()) do
    local company = companyByToken[object.getName()]
    if company ~= nil and object.held_by_color ~= nil then
      held[company] = true
    elseif company ~= nil then
      local p = object.getPosition()
      local column = priceColumn(p)
      if column ~= nil then
        table.insert(found, {company = company, column = column, x = p.x, y = p.y, z = p.z, object = object})
      end
    end
  end
  return found, held
end

-- Fills sharePrices from the tokens: returns the companies with more than one token
function updateSharePrices(tokens)
  sharePrices = {}
  priceTokens = {}
  local count, doubled = {}, {}
  for _, token in ipairs(tokens) do
    count[token.company] = (count[token.company] or 0) + 1
    if count[token.company] == 2 then table.insert(doubled, token.company) end
  end
  local byColumn = {}
  for _, token in ipairs(tokens) do
    if count[token.company] == 1 then
      byColumn[token.column] = byColumn[token.column] or {}
      table.insert(byColumn[token.column], token)
    end
  end
  for column, list in pairs(byColumn) do
    table.sort(list, function(a, b)
      if math.abs(a.z - b.z) >= SAME_ROW then return a.z > b.z end
      return a.y < b.y
    end)
    for row, token in ipairs(list) do
      sharePrices[token.company] = {price = PRICE_TRACK[column], column = column, row = row}
      priceTokens[token.company] = token
    end
  end
  table.sort(doubled)
  return doubled
end

-- The share price of a company, or nil when its token is not on the track
function sharePrice(company)
  return sharePrices[company] and sharePrices[company].price or nil
end

-- Companies on the track, highest price first; in a column, top first (4.31)
function priceOrder()
  local list = {}
  for company in pairs(sharePrices) do table.insert(list, company) end
  table.sort(list, function(a, b)
    local pa, pb = sharePrices[a], sharePrices[b]
    if pa.column ~= pb.column then return pa.column > pb.column end
    return pa.row < pb.row
  end)
  return list
end

-- Each refresh: read the track, log each price that settled at a new column
function checkPrices()
  local tokens, held = readPriceTokens()
  local doubled = updateSharePrices(tokens)
  if not gameStarted then
    priceTracking = nil
    return
  end
  local first = priceTracking == nil   -- after a load or a new game: only record
  priceTracking = priceTracking or {seen = {}, stable = {}, confirmed = {}}
  local t = priceTracking
  local isDoubled = {}
  pricesSettled = #doubled == 0 and next(held) == nil
  for _, company in ipairs(doubled) do isDoubled[company] = true end
  for company = FIRST_COMPANY, LAST_COMPANY do
    local column = sharePrices[company] and sharePrices[company].column or nil
    if (isDoubled[company] or held[company]) and not first then
      -- two tokens, or a token in a hand (moving along the track): keep the
      -- last price until it settles
      t.seen[company], t.stable[company] = t.confirmed[company], 0
    elseif first then
      t.seen[company], t.stable[company], t.confirmed[company] = column, OWNER_STABLE_TICKS, column
    else
      if column == t.seen[company] then
        t.stable[company] = t.stable[company] + 1
      else
        t.seen[company], t.stable[company] = column, 1
      end
      if t.stable[company] == OWNER_STABLE_TICKS and column ~= t.confirmed[company] then
        local before = t.confirmed[company]
        t.confirmed[company] = column
        if column ~= nil and not draftRunning then
          local name = gameEntities[company].name
          local text = name .. ' share price $' .. PRICE_TRACK[column]
          if before ~= nil then text = text .. ' (was $' .. PRICE_TRACK[before] .. ')' end
          insertToLog(text)
          printToAll(text, {1, 1, 1})
        end
      end
      if t.seen[company] ~= t.confirmed[company] then pricesSettled = false end
    end
  end
  local warned = {}
  for _, company in ipairs(doubled) do
    warned[company] = true
    if not priceDoubleWarned[company] and not first and not draftRunning then
      warn('Two ' .. gameEntities[company].name .. ' tokens on the share price track: the Bank reads no price until one leaves')
    end
  end
  priceDoubleWarned = warned
end

----------------------------------------------------------------------------
-- 9e. Rounds (rule 4): Stock Round, OR 1, OR 2, then the next set
--
-- The NEXT ROUND button under the round circles on the map (Map.lua) calls
-- nextRoundPressed: a first click asks to confirm, a second ends the round.
-- Ending a Stock Round adjusts the share prices (5.52). The Bank moves the
-- Round marker (Global moveRoundMarker) and keeps the round in its save.
----------------------------------------------------------------------------

MAP = '054fbf'
ROUND_CONFIRM_SECONDS = 4
currentRound, roundSet = 1, 1   -- 1 Stock Round, 2 OR 1, 3 OR 2; roundSet counts the Stock Rounds
roundConfirming = false

-- 'Stock Round 2', 'OR 2.1', 'OR 2.2'
function roundName(round, set)
  round, set = round or currentRound, set or roundSet
  if round == 1 then return 'Stock Round ' .. set end
  return 'OR ' .. set .. '.' .. (round - 1)
end

function nextRoundName()
  if currentRound == 3 then return roundName(1, roundSet + 1) end
  return roundName(currentRound + 1, roundSet)
end

function roundButtonState()
  if not gameStarted then
    return {label = 'NEXT ROUND', tooltip = 'Start a game on the Bank first'}
  end
  local tooltip = 'Ends ' .. roundName() .. ' and starts ' .. nextRoundName()
  if currentRound == 1 then
    tooltip = tooltip .. '.\nShare prices move first (5.52): one column left with shares in the Stock Market, one right when players hold 100%'
  end
  if roundConfirming then
    return {label = 'CLICK AGAIN TO CONFIRM', tooltip = tooltip, confirm = true}
  end
  return {label = 'END ' .. string.upper(roundName()), tooltip = tooltip}
end

function pushRoundButton()
  local map = getObjectFromGUID(MAP)
  if map ~= nil then map.call('setRoundButton', roundButtonState()) end
end

function nextRoundPressed(parameters)
  local playerColor = parameters[1]
  if not requireGame(playerColor) then return end
  if draftRunning then
    warn('Finish the private draft first', playerColor)
    return
  end
  if not roundConfirming then
    roundConfirming = true
    pushRoundButton()
    local text = 'Click again to end ' .. roundName()
    local waiting = waitingToOperate()
    if #waiting > 0 then text = text .. '. Not operated yet: ' .. entityNames(waiting) end
    warn(text, playerColor)
    Wait.time(function()
      if roundConfirming then
        roundConfirming = false
        pushRoundButton()
      end
    end, ROUND_CONFIRM_SECONDS)
    return
  end
  roundConfirming = false
  advanceRound()
end

function advanceRound()
  local ended = roundName()
  if currentRound == 1 then
    endOfStockRoundPrices()
    currentRound = 2
  elseif currentRound == 2 then
    currentRound = 3
  else
    currentRound, roundSet = 1, roundSet + 1
  end
  if saleTracking ~= nil then saleTracking.sales = {} end
  insertToLog(ended .. ' ends. ' .. roundName() .. ' begins')
  local line = roundName() .. ' begins'
  if currentRound > 1 then
    incomePaid = false
    if roundSet == 1 and currentRound == 2 then
      line = line .. '. The first OR of the game runs in reverse price order'
    end
    if not phaseIII then line = line .. '. Pay the private income first (PRIVATE INCOME on the Bank)' end
  end
  broadcastToAll(line, {1, 1, 1})
  Global.call('moveRoundMarker', {currentRound})
  pushRoundButton()
  operated = {}
  orderAnnounceTicks = currentRound > 1 and ORDER_ANNOUNCE_TICKS or nil
  pushOperatingOrder()
end

----------------------------------------------------------------------------
-- 9f. Price moves (rules 4.33, 5.22, 5.52, 6.75)
--
-- The Bank moves the corporation's token on the track; the reader (9d) then
-- logs the new price. A token entering a column goes below the tokens
-- already there (4.33). Prices stop at $550; at $0 the corporation closes.
----------------------------------------------------------------------------

-- Measured on the map image: the price numbers take the top 0.67 of the
-- track, then rows of tokens (0.67 wide) one under the other
ROW_TOP_Z, ROW_PITCH, ROW_LOWEST_Z = 18.45, 0.75, 15.2
TOKEN_Y, PILE_STEP = 1.0, 0.15   -- drop height; a full column piles tokens up

-- Columns to move for a payout (6.75): -1 to 3
function priceStepsForPayout(payout, price)
  if payout <= 0 or payout < price / 2 then return -1 end
  if payout < price then return 0 end
  if payout < 2 * price then return 1 end
  if price < 165 or payout < 3 * price then return 2 end
  return 3
end

local STEP_WORDS = {[-1] = 'one column left', [0] = 'price stays', [1] = 'one column right',
  [2] = 'two columns right', [3] = 'three columns right'}

function payoutReason(payout, price, steps)
  if payout <= 0 then return 'no payout: one column left (6.75)' end
  local compared = {[-1] = 'less than half', [0] = 'at least half', [1] = 'at least',
    [2] = 'at least twice', [3] = 'at least three times'}
  return 'paid $' .. payout .. ', ' .. compared[steps] .. ' its $' .. price .. ' price: ' .. STEP_WORDS[steps] .. ' (6.75)'
end

-- Where a token entering a column goes: below the lowest token there, or
-- piled on it when the column is full. others: {y, z} of the tokens staying.
function entrySpot(column, others)
  local x = TRACK_X0 + (column - 0.5) * TRACK_PITCH
  local lowest = nil
  for _, spot in ipairs(others) do
    if lowest == nil or spot.z < lowest.z then lowest = spot end
  end
  if lowest == nil then return {x = x, y = TOKEN_Y, z = ROW_TOP_Z} end
  local z = lowest.z - ROW_PITCH
  if z >= ROW_LOWEST_Z then return {x = x, y = TOKEN_Y, z = z} end
  local top = TOKEN_Y
  for _, spot in ipairs(others) do
    if math.abs(spot.z - lowest.z) < SAME_ROW then top = math.max(top, spot.y + PILE_STEP) end
  end
  return {x = x, y = top, z = lowest.z}
end

-- Moves the price tokens. moves: {{company, steps, reason}, ...}, done in
-- order, so a later token entering the same column goes below an earlier one.
function shiftPrices(moves)
  local spots = {}   -- spots[company] = {column, y, z}, as planned so far
  for company, token in pairs(priceTokens) do
    spots[company] = {column = token.column, y = token.y, z = token.z}
  end
  for _, move in ipairs(moves) do
    local company, name = move.company, gameEntities[move.company].name
    local token = priceTokens[company]
    if token == nil then
      warn(name .. ' has no token on the share price track: ' .. move.reason .. '. Move it by hand')
    else
      local from = spots[company].column
      local to = math.max(1, math.min(#PRICE_TRACK, from + move.steps))
      local reason = move.reason
      if move.steps > 0 and to == from then reason = reason .. ', but it is already at $550' end
      broadcastToAll(name .. ': ' .. reason, {1, 1, 1})
      if to ~= from then
        local others = {}
        for other, spot in pairs(spots) do
          if other ~= company and spot.column == to then table.insert(others, spot) end
        end
        local spot = entrySpot(to, others)
        spots[company] = {column = to, y = spot.y, z = spot.z}
        token.object.setPositionSmooth({spot.x, spot.y, spot.z}, false, false)
        if to == 1 then
          warn(name .. ' share price falls to $0: it closes (5.26, 8). Remove it from the game')
        end
      end
    end
  end
end

-- After a payout (6.75). payout: the dividends of all ten shares.
function payoutPriceMove(company, payout)
  local price = sharePrice(company)
  if price == nil then
    warn(gameEntities[company].name .. ' has no token on the share price track: move its price by hand (6.75)')
    return
  end
  local steps = priceStepsForPayout(payout, price)
  shiftPrices({{company = company, steps = steps, reason = payoutReason(payout, price, steps)}})
end

-- End of a Stock Round (5.52), in stock price order
function endOfStockRoundPrices()
  local moves = {}
  for _, company in ipairs(priceOrder()) do
    local inMarket = shareCounts[STOCK_MARKET] and shareCounts[STOCK_MARKET][company] or 0
    local byPlayers = 0
    for seat = FIRST_SEAT, LAST_SEAT do
      byPlayers = byPlayers + (shareCounts[seat] and shareCounts[seat][company] or 0)
    end
    if inMarket > 0 then
      table.insert(moves, {company = company, steps = -1, reason = 'shares in the Stock Market: one column left (5.52)'})
    elseif byPlayers == 10 and sharePrice(company) < PRICE_TRACK[#PRICE_TRACK] then
      table.insert(moves, {company = company, steps = 1, reason = '100% held by players: one column right (5.52)'})
    end
  end
  shiftPrices(moves)
end

----------------------------------------------------------------------------
-- 9g. President sales (rule 5.22)
--
-- In a Stock Round, when shares go from the President's seat to the Stock
-- Market, the price moves one column left, once per sale. A sale lasts the
-- seller's turn: more shares of that corporation are the same sale until
-- another seat's shares change, the seller buys, the round ends, or
-- SALE_TIMEOUT_TICKS pass with nothing new. The Bank compares each settled
-- state with the last one where all ten shares were on the table (none in a
-- hand), so a share carried slowly to the market still counts.
----------------------------------------------------------------------------

SALE_TIMEOUT_TICKS = 120   -- 60 seconds

saleTracking = nil   -- {seen, stable, baseline, window} per company

local function holdings(company)
  local state = {seats = {}, total = 0, president = presidentSeat(company)}
  for _, holder in ipairs(shareHolders()) do
    local n = shareCounts[holder] and shareCounts[holder][company] or 0
    state.total = state.total + n
    if isSeat(holder) then state.seats[holder] = n end
  end
  state.market = shareCounts[STOCK_MARKET] and shareCounts[STOCK_MARKET][company] or 0
  local key = {state.market, tostring(state.president)}
  for seat = FIRST_SEAT, LAST_SEAT do table.insert(key, state.seats[seat] or 0) end
  state.key = table.concat(key, ',')
  return state
end

function checkPresidentSales()
  if not gameStarted then
    saleTracking = nil
    return
  end
  local first = saleTracking == nil
  saleTracking = saleTracking or {seen = {}, stable = {}, baseline = {}, sales = {}}
  local t = saleTracking
  for company = FIRST_COMPANY, LAST_COMPANY do
    local now = holdings(company)
    local sale = t.sales[company]
    if sale ~= nil then
      sale.ticks = sale.ticks - 1
      if sale.ticks <= 0 then t.sales[company] = nil end
    end
    if first then
      t.seen[company], t.stable[company] = now.key, OWNER_STABLE_TICKS
      if now.total == 10 then t.baseline[company] = now end
    else
      if now.key == (t.seen[company] or '') then
        t.stable[company] = t.stable[company] + 1
      else
        t.seen[company], t.stable[company] = now.key, 1
      end
      local base = t.baseline[company]
      if t.stable[company] == OWNER_STABLE_TICKS and now.total == 10 then
        -- Another seat's shares changed, or a seller bought: those sales are over
        if base ~= nil then
          for seat, n in pairs(now.seats) do
            local before = base.seats[seat] or 0
            if n ~= before then
              for other, open in pairs(t.sales) do
                if seat ~= open.seller or n > before then t.sales[other] = nil end
              end
            end
          end
        end
        if base ~= nil and now.market > base.market and base.president ~= nil
            and now.seats[base.president] < base.seats[base.president]
            and currentRound == 1 and not draftRunning then
          local sold = now.market - base.market
          local shares = sold == 1 and '1 share' or (sold .. ' shares')
          local seller = gameEntities[base.president].name
          local name = gameEntities[company].name
          local open = t.sales[company]
          if open == nil or open.seller ~= base.president then
            t.sales[company] = {seller = base.president, ticks = SALE_TIMEOUT_TICKS}
            insertToLog(seller .. ' (President) sold ' .. shares .. ' of ' .. name)
            shiftPrices({{company = company, steps = -1, reason = seller .. ', the President, sold ' .. shares .. ': one column left (5.22)'}})
          else
            open.ticks = SALE_TIMEOUT_TICKS
            insertToLog(seller .. ' (President) sold ' .. shares .. ' more of ' .. name .. ' in the same sale')
            broadcastToAll(name .. ': ' .. seller .. ' sold ' .. shares .. ' more in the same sale: the price moves only once (5.22)', {1, 1, 1})
          end
        end
        t.baseline[company] = now
      end
    end
  end
end

----------------------------------------------------------------------------
-- 9h. Operating order (rules 4.2, 4.31, 4.32)
--
-- In an OR the Michigan Southern operates, then the Big 4, then the
-- corporations by share price, highest first; the first OR of the game runs
-- them lowest first. Ties go top to bottom in a column, both ways. The order
-- is worked out again as prices move: the next corporation is always picked
-- among those that have not operated. A payout (also a WITHHOLD) marks a
-- company as operated; a click on its name in the panel on the map (Map.lua)
-- marks or unmarks it by hand.
----------------------------------------------------------------------------

OPERATING_INDEPENDENTS = {14, 13}   -- Michigan Southern, then Big 4 (4.2 B)
ORDER_ANNOUNCE_TICKS = 4            -- settled refreshes before the order is announced

operated = {}              -- companies that operated in this OR, in that order
orderAnnounceTicks = nil   -- counts down to the announcement at the start of an OR
local lastOrderPushed = nil

function entityNames(list)
  local names = {}
  for _, entity in ipairs(list) do table.insert(names, gameEntities[entity].name) end
  return table.concat(names, ', ')
end

-- Companies still to operate in this OR, next one first
function waitingToOperate()
  local list, done = {}, {}
  if not gameStarted or draftRunning or currentRound == 1 then return list end
  for _, company in ipairs(operated) do done[company] = true end
  for _, independent in ipairs(OPERATING_INDEPENDENTS) do
    local state = independents[independent]
    if state ~= nil and state.funded and state.status == 'open' and not done[independent] then
      table.insert(list, independent)
    end
  end
  local corporations = {}
  for _, company in ipairs(priceOrder()) do
    if not done[company] and sharePrice(company) > 0 then table.insert(corporations, company) end
  end
  if roundSet == 1 and currentRound == 2 then
    table.sort(corporations, function(a, b)
      local pa, pb = sharePrices[a], sharePrices[b]
      if pa.column ~= pb.column then return pa.column < pb.column end
      return pa.row < pb.row
    end)
  end
  for _, company in ipairs(corporations) do table.insert(list, company) end
  return list
end

-- The rows of the panel: those that operated, then those waiting
function operatingOrderRows()
  local rows = {}
  if not gameStarted or currentRound == 1 then return rows end
  for _, company in ipairs(operated) do table.insert(rows, {company = company, state = 'done'}) end
  for i, company in ipairs(waitingToOperate()) do
    table.insert(rows, {company = company, state = i == 1 and 'next' or 'waiting'})
  end
  for _, row in ipairs(rows) do
    local entity = gameEntities[row.company]
    row.name, row.color, row.font_color = entity.name, entity.color, entity.font_color
  end
  return rows
end

-- Sends the panel to the map
function pushOperatingOrder()
  local rows = operatingOrderRows()
  lastOrderPushed = orderKey(rows)
  local map = getObjectFromGUID(MAP)
  if map ~= nil then map.call('setOperatingOrder', rows) end
end

function orderKey(rows)
  local key = {}
  for _, row in ipairs(rows) do table.insert(key, row.company .. row.state) end
  return table.concat(key, ',')
end

-- Each refresh: redraw the panel when the order changed, and announce the
-- order of a new OR once the price tokens have settled (5.52 moves them)
function checkOperatingOrder()
  if not gameStarted or not pricesSettled then
    if orderAnnounceTicks ~= nil then orderAnnounceTicks = ORDER_ANNOUNCE_TICKS end
    return
  end
  if orderKey(operatingOrderRows()) ~= lastOrderPushed then pushOperatingOrder() end
  if orderAnnounceTicks == nil then return end
  orderAnnounceTicks = orderAnnounceTicks - 1
  if orderAnnounceTicks > 0 then return end
  orderAnnounceTicks = nil
  local waiting = waitingToOperate()
  if #waiting == 0 then return end
  local text = roundName() .. ' order: ' .. entityNames(waiting)
  insertToLog(text)
  broadcastToAll(text, {1, 1, 1})
end

-- A company paid out or withheld: it operated. Says who is next.
function markOperated(company)
  if currentRound == 1 then return end
  for _, other in ipairs(operated) do
    if other == company then return end
  end
  table.insert(operated, company)
  pushOperatingOrder()
  local waiting = waitingToOperate()
  local name = gameEntities[company].name
  local after = isIndependent(company) and '' or ', after ' .. name .. ' buys its trains'
  if #waiting > 0 then
    broadcastToAll('Next to operate: ' .. gameEntities[waiting[1]].name .. after, {1, 1, 1})
  else
    broadcastToAll(name .. ' is the last to operate in ' .. roundName(), {1, 1, 1})
  end
end

-- A click on a row of the panel marks the company as operated, or takes the
-- mark away. parameters: {row}
function orderRowPressed(parameters)
  local row = operatingOrderRows()[parameters[1]]
  if row == nil then return end
  if row.state ~= 'done' then
    markOperated(row.company)
    return
  end
  for i, company in ipairs(operated) do
    if company == row.company then table.remove(operated, i) break end
  end
  pushOperatingOrder()
end

----------------------------------------------------------------------------
-- 10. New game
----------------------------------------------------------------------------

pendingPlayerCount = nil

-- Asks for confirmation before resetting the game
function askNewGame(playerCount)
  if not gameStarted then
    -- Nothing to lose yet: set up the game right away
    newGame(playerCount)
    return
  end
  pendingPlayerCount = playerCount
  showNewGameConfirmation(true)
end

function confirmNewGame()
  local playerCount = pendingPlayerCount
  showNewGameConfirmation(false)
  if playerCount ~= nil then newGame(playerCount) end
end

function cancelNewGame()
  showNewGameConfirmation(false)
end

-- Swaps the four player count buttons for YES / NO buttons, and back
function showNewGameConfirmation(show)
  for playerCount = 2, 5 do
    if show then
      editBankButton('buttonPressNewGame' .. playerCount, {width = 0, height = 0, label = ''})
    else
      editBankButton('buttonPressNewGame' .. playerCount, {width = 1000, height = 400, label = playerCount .. ' Players'})
    end
  end
  local yesNo = {confirmNewGameYes = 'YES', confirmNewGameNo = 'NO'}
  for name, label in pairs(yesNo) do
    if show then
      editBankButton(name, {width = 1000, height = 400, label = label})
    else
      editBankButton(name, {width = 0, height = 0, label = ''})
    end
  end
  if show then
    editBankButton('newGameLabel', {label = 'Start a new ' .. pendingPlayerCount .. ' players game? Money and log reset; the table stays', position = {0, 0.1, 1.88}})
  else
    pendingPlayerCount = nil
  end
  showAutoSetup()
end

-- The automatic setup switch is only there before the game starts; the label
-- above the player count buttons makes room for it
function showAutoSetup()
  if gameStarted or pendingPlayerCount ~= nil then
    editBankButton('autoSetupButton', {width = 0, height = 0, label = ''})
    editBankButton('autoDraftButton', {width = 0, height = 0, label = ''})
    if pendingPlayerCount == nil then
      editBankButton('newGameLabel', {label = 'Start a New Game', position = {0, 0.1, 1.88}})
    end
    return
  end
  editBankButton('autoSetupButton', {width = 1000, height = 260, label = 'Auto setup: ' .. (autoSetup and 'ON' or 'OFF')})
  -- Without the automatic setup there is no draft deck to draft from
  if autoSetup then
    editBankButton('autoDraftButton', {width = 1000, height = 260, label = 'Auto draft: ' .. (autoDraft and 'ON' or 'OFF')})
    editBankButton('newGameLabel', {label = 'Number of players', position = {-0.62, 0.1, 1.88}})
  else
    editBankButton('autoDraftButton', {width = 0, height = 0, label = ''})
    editBankButton('newGameLabel', {label = 'Select the number of players', position = {-0.31, 0.1, 1.88}})
  end
end

function toggleAutoDraft()
  if gameStarted or not autoSetup then return end
  autoDraft = not autoDraft
  showAutoSetup()
  broadcastToAll(autoDraft and 'Automatic draft ON: the private draft runs by itself after the setup'
    or 'Automatic draft OFF: draft the privates by hand', {1, 1, 1})
end

function toggleAutoSetup()
  if gameStarted then return end
  autoSetup = not autoSetup
  showAutoSetup()
  broadcastToAll(autoSetup and 'Automatic setup ON: the table will be set up for the number of players'
    or 'Automatic setup OFF: only the money will be set up', {1, 1, 1})
end

-- Removed seats and corporations as a list of entities, for the save
function removedEntityList()
  local list = {}
  for entity = FIRST_SEAT, LAST_COMPANY do
    if removedEntities[entity] then table.insert(list, entity) end
  end
  return list
end

-- Global.lua sets up the table step by step and reports each step here.
-- parameters[1] is the line for the log.
function setupLog(parameters)
  insertToLog(parameters[1])
end

-- The draft (Global.lua) pauses the independents' funding. parameters[1]: true or false
function setDraftRunning(parameters)
  draftRunning = parameters[1] == true
end

-- A seat pays for a private won in the draft (rule 3.23).
-- parameters: seat, price, private name. Returns true if paid.
function draftPay(parameters)
  local seat, price, name = parameters[1], parameters[2], parameters[3]
  local paid = transferFunds(price, BANK, seat)
  if paid then insertToLog(gameEntities[seat].name .. ' bought ' .. name .. ' for $' .. price) end
  return paid
end

-- A seat or corporation put away by the setup. parameters[1] is its name.
function setupRemoved(parameters)
  for entity = FIRST_SEAT, LAST_COMPANY do
    if gameEntities[entity].name == parameters[1] then
      removedEntities[entity] = true
      editBankButton('entityButton' .. entity)
    end
  end
end

-- Resets treasury values and sets up a new game. On a table that is not set
-- up yet it also removes pieces for the number of players; later new games
-- only reset the money (reload the save to change the number of players).
function newGame(playerCount)
  broadcastToAll('Starting new ' .. playerCount .. ' players game')
  local firstGame = not gameStarted
  gameStarted = true
  gamePlayers = playerCount
  showGameButtons()
  showNewGameConfirmation(false)
  gameLog = {}
  insertToLog('Starting new ' .. playerCount .. ' players game')
  for entity = FIRST_SEAT, BANK do
    gameEntities[entity].treasury = 0
  end
  gameEntities[BANK].treasury = startingTreasuries.bank[playerCount]
  insertToLog('Bank size set to $' .. startingTreasuries.bank[playerCount])
  for seat = FIRST_SEAT, playerCount do
    transferFunds(startingTreasuries.players[playerCount], seat, BANK)
  end
  resetIndependents()
  pushIndependentStatus()
  incomePaid = false
  currentRound, roundSet = 1, 1
  roundConfirming = false
  operated = {}
  orderAnnounceTicks = nil
  saleTracking = nil
  if not firstGame then Global.call('moveRoundMarker', {currentRound}) end
  pushRoundButton()
  pushOperatingOrder()
  resetOperations()
  updateTreasuryLabels()
  -- The first game on this table also sets up the pieces (Global.lua)
  if firstGame and autoSetup then
    Global.call('setupTable', {playerCount, autoDraft})
  elseif firstGame then
    insertToLog('Automatic setup off: set up the table by hand. Hands are past the table edge, behind each seat')
  end
end
