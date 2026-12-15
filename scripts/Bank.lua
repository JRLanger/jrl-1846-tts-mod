-- The Bank - JRL 1846 - v0.23
-- Keeps the money of every seat, company and private, pays dividends,
-- counts the shares on each board and keeps the game log.
--
-- Sections:
--   1. Entities and rules data
--   2. Button layout
--   3. Load, save and refresh
--   4. Keypad
--   5. Selection and payment buttons
--   6. Money transfers
--   7. Dividends (7b independents, 7c private income)
--   8. Game log
--   9. Zones and share counting (9b holding and certificate limits,
--      9c presidents, 9d share prices, 9e rounds, 9f price moves,
--      9g share trades, 9i issue and redeem, 9h operating order,
--      9j phases and trains, 9k game end)
--  10. New game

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

BLACK = {0, 0, 0}
WHITE = {1, 1, 1}
-- The Bank's look: parchment, ink and gold, like the map. Button labels take
-- BBCode: [b]bold[/b] and [RRGGBB]color[-].
INK = {0.15, 0.12, 0.09}              -- text, and the header band
TAN = {0.89, 0.84, 0.74}              -- a button that works
PALE, PALE_TEXT = {0.94, 0.91, 0.84}, {0.5, 0.45, 0.38}   -- a payment that is not possible now
CREAM = {0.97, 0.95, 0.91}            -- panels under the text
VEIL = {0.97, 0.95, 0.91, 0.7}        -- fades the drawing on the board to a watermark
GOLD = {0.85, 0.6, 0}                 -- the selected seat or company
CONFIRM_RED = {170/255, 0, 0}
UP_GREEN, DOWN_RED, MUTED = '1E6B2E', 'A01818', '8A7A60'   -- BBCode colors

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

-- 18 or 12.5, never 18.0
function money(value)
  if value == math.floor(value) then return string.format('$%d', value) end
  return '$' .. value
end

-- '1 PR share', '2 PR shares'
function sharesText(count, name)
  return count .. ' ' .. name .. (count == 1 and ' share' or ' shares')
end

-- Where a share lies, in words
function holderName(holder)
  if holder == STOCK_MARKET then return 'the Stock Market' end
  if isCompany(holder) then return 'the ' .. gameEntities[holder].name .. ' charter' end
  return gameEntities[holder].name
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
    color = TAN,
    font_color = INK,
    scale = {0.28, 0.28, 0.28},
  }
  for key, value in pairs(parameters) do button[key] = value end
  buttonParameters[name] = button
  table.insert(buttonOrder, name)
end

-- A flat panel: a button that does nothing and does not react to the mouse
local function addPanel(name, position, width, height, color)
  addButton(name, {position = position, width = width, height = height, color = color, hover_color = color, press_color = color})
end

-- TTS draws a button 0.00058 wide on the board per unit of width. The content runs from
-- x -1.39 to 1.39, in two columns: the keypad and the payments.
addPanel('veil', {0, 0.08, 0.105}, 4960, 7480, VEIL)
addPanel('header', {0, 0.08, -2.178}, 4960, 345, INK)
addButton('bankLabel', {label = '[b]THE BANK[/b]', position = {-1.0, 0.1, -2.178}, font_size = 220, font_color = WHITE})
addButton('bankTreasuryLabel', {label = '$', position = {1.1, 0.1, -2.178}, font_size = 250, font_color = WHITE})

-- The gold frame of the selected seat or company: a larger button just under it
addButton('selectionFrame', {position = {0, 0.09, 0}, color = GOLD, hover_color = GOLD, press_color = GOLD})

-- Two rows of seven with each treasury: the seats, Big 4 and Michigan
-- Southern, then the corporations
local function entityPosition(entity, y)
  local row, column = 0, entity - FIRST_SEAT
  if isCompany(entity) then
    row, column = 1, entity - FIRST_COMPANY
  elseif isIndependent(entity) then
    column = LAST_SEAT + entity - FIRST_PRIVATE
  end
  return {-1.206 + 0.402 * column, y, -1.84 + 0.335 * row}
end
for entity = FIRST_SEAT, LAST_PRIVATE do
  local data = gameEntities[entity]
  addButton('entityButton' .. entity, {
    label = data.name, click_function = 'entityButtonPress' .. entity, position = entityPosition(entity, 0.1),
    width = 640, height = 510, font_size = 180,
    color = isCompany(entity) and data.color or TAN, font_color = isCompany(entity) and data.font_color or INK,
    tooltip = 'Select ' .. data.name,
  })
  -- click_function can't pass parameters, so each entity gets its own function
  _G['entityButtonPress' .. entity] = function(obj, playerColor) selectEntity(entity, playerColor) end
end

-- A band in the colors of the selected company: whose payments are below
addPanel('selectedLabel', {0, 0.1, -1.16}, 4795, 420, PALE)
buttonParameters.selectedLabel.font_size = 230

-- The amount and the keypad
addPanel('operationValueLabel', {-0.975, 0.1, -0.85}, 1434, 440, WHITE)
buttonParameters.operationValueLabel.label = '$'
buttonParameters.operationValueLabel.font_size = 300
for digit = 1, 9 do
  local column, row = (digit - 1) % 3, math.floor((digit - 1) / 3)
  addButton('b' .. digit, {
    label = tostring(digit), click_function = 'keypadButtonPress' .. digit,
    position = {-1.265 + 0.29 * column, 0.1, 0.005 - 0.285 * row},
    width = 435, height = 440, font_size = 280,
  })
end
addButton('b0', {label = '0', click_function = 'keypadButtonPress0', position = {-1.265, 0.1, 0.29}, width = 435, height = 440, font_size = 280})
addButton('bdelete', {label = 'DEL', click_function = 'keypadBackspace', position = {-0.975, 0.1, 0.29}, width = 435, height = 440, tooltip = 'Delete the last digit'})
addButton('bclear', {label = 'CLR', click_function = 'clearPressed', position = {-0.685, 0.1, 0.29}, width = 435, height = 440, tooltip = 'Clear the amount. Click again to clear the selection'})
for digit = 0, 9 do
  _G['keypadButtonPress' .. digit] = function() numberPressed(tostring(digit)) end
end

-- Payments of the selected seat or company (section 5 writes their text)
PAYMENT_WIDTH, PAYMENT_HEIGHT = 3241, 440
addButton('payFullButton', {click_function = 'payFullDividends', position = {0.45, 0.1, -0.85}, width = PAYMENT_WIDTH, height = PAYMENT_HEIGHT, font_size = 165})
addButton('payHalfButton', {click_function = 'payHalfDividends', position = {0.45, 0.1, -0.565}, width = PAYMENT_WIDTH, height = PAYMENT_HEIGHT, font_size = 165})
addButton('WithholdButton', {click_function = 'withholdDividends', position = {0.45, 0.1, -0.28}, width = PAYMENT_WIDTH, height = PAYMENT_HEIGHT, font_size = 165})
addButton('paysBankButton', {label = '[b]PAYS[/b]\nTHE BANK', click_function = 'paysBank', position = {-0.19, 0.1, 0.1475}, width = 1030, height = 930, font_size = 180})
addButton('getsButton', {label = '[b]GETS[/b]\nFROM BANK', click_function = 'getsFromBank', position = {0.45, 0.1, 0.1475}, width = 1030, height = 930, font_size = 180})
addButton('paysAnotherButton', {label = '[b]PAYS[/b]\nANOTHER', click_function = 'paysAnother', position = {1.09, 0.1, 0.1475}, width = 1030, height = 930, font_size = 180})

-- In an OR a corporation also issues and redeems shares (section 9i): the
-- three PAYS buttons get lower and leave a row for these two
PAYS_LOOK = {}
for i, name in ipairs({'paysBankButton', 'getsButton', 'paysAnotherButton'}) do
  local x = -0.19 + 0.64 * (i - 1)
  PAYS_LOOK[name] = {
    tall = {position = {x, 0.1, 0.1475}, height = 930, font_size = 180},
    low = {position = {x, 0.1, 0.005}, height = PAYMENT_HEIGHT, font_size = 165},
  }
end
addButton('issueButton', {click_function = 'issuePressed', position = {-0.03, 0.1, 0.29}, font_size = 160})
addButton('redeemButton', {click_function = 'redeemPressed', position = {0.93, 0.1, 0.29}, font_size = 160})

-- The prices of a corporation being launched (section 9c), in the place of its payments
LAUNCH_PRICES = {40, 50, 60, 70, 80, 90, 100, 112, 124, 137, 150}
addPanel('launchTitle', {0.45, 0.1, -0.85}, 0, 0, CREAM)
buttonParameters.launchTitle.font_size = 165
for i = 1, #LAUNCH_PRICES + 1 do
  local column, row = (i - 1) % 3, math.floor((i - 1) / 3)
  local name = i <= #LAUNCH_PRICES and 'launchButton' .. LAUNCH_PRICES[i] or 'launchByHandButton'
  addButton(name, {click_function = i <= #LAUNCH_PRICES and 'launchAt' .. LAUNCH_PRICES[i] or 'launchByHand',
    position = {-0.19 + 0.64 * column, 0.1, -0.565 + 0.285 * row}, font_size = 160})
  if i <= #LAUNCH_PRICES then
    _G['launchAt' .. LAUNCH_PRICES[i]] = function(obj, playerColor) launchPressed(LAUNCH_PRICES[i], playerColor) end
  end
end

-- Game log
addButton('logTitle', {label = '[b]LOG[/b]', position = {-1.28, 0.1, 0.6}, font_size = 170})
addButton('nextLogPageButton', {label = '>', click_function = 'nextLogPage', position = {1.3, 0.1, 0.6}, font_size = 200, color = {1, 1, 1, 0}})
addButton('prevLogPageButton', {label = '<', click_function = 'prevLogPage', position = {0.84, 0.1, 0.6}, font_size = 200, color = {1, 1, 1, 0}})
addButton('nextLogPageLabel', {label = '>', position = {1.3, 0.1, 0.6}, font_size = 200})
addButton('prevLogPageLabel', {label = '<', position = {0.84, 0.1, 0.6}, font_size = 200})
addButton('logPageLabel', {position = {1.07, 0.1, 0.6}})
addPanel('gameLogLabel', {0, 0.1, 1.2}, 4795, 1720, CREAM)
buttonParameters.gameLogLabel.font_size, buttonParameters.gameLogLabel.alignment = 175, 2

-- The bottom of the board: PRIVATE INCOME, UNDO and NEW GAME during a game. The
-- rest shows before a game and after a click on NEW GAME (section 10).
FOOTER_Z, FOOTER_TOP_Z, FOOTER_LOW_Z = 2.0, 1.86, 2.12
addButton('privateIncomeButton', {click_function = 'buttonPressPrivateIncome', position = {-0.897, 0.1, FOOTER_Z}, font_size = 170})
addButton('undoButton', {click_function = 'undoPressed', position = {0.138, 0.1, FOOTER_Z}, font_size = 140})
addButton('newGameButton', {click_function = 'buttonPressNewGame', position = {1.035, 0.1, FOOTER_Z}, font_size = 170,
  tooltip = 'Start a new game: asks for the number of players'})
addButton('newGameLabel', {position = {0, 0.1, FOOTER_TOP_Z}, font_size = 180})
for playerCount = 2, 5 do
  addButton('buttonPressNewGame' .. playerCount, {click_function = 'buttonPressNewGame' .. playerCount, position = {0, 0.1, FOOTER_LOW_Z}, font_size = 180})
  _G['buttonPressNewGame' .. playerCount] = function() askNewGame(playerCount) end
end
addButton('autoSetupButton', {click_function = 'toggleAutoSetup', position = {1.04, 0.1, FOOTER_TOP_Z}, font_size = 130,
  tooltip = 'Click to switch. ON: the table is set up for the number of players. OFF: only the money; set up the table by hand or with house rules'})
addButton('autoDraftButton', {click_function = 'toggleAutoDraft', position = {0.35, 0.1, FOOTER_TOP_Z}, font_size = 130,
  tooltip = 'Click to switch. ON: the private draft runs by itself after the setup (3 to 5 players). OFF: draft the privates by hand'})
addButton('confirmNewGameYes', {click_function = 'confirmNewGame', position = {-0.7, 0.1, FOOTER_LOW_Z}, font_size = 200, color = CONFIRM_RED, font_color = WHITE})
addButton('confirmNewGameNo', {click_function = 'cancelNewGame', position = {0.7, 0.1, FOOTER_LOW_Z}, font_size = 200})

-- Buttons that work before the game is set up. TTS buttons have no disabled
-- state, so the others are shown disabled: no size (no background, no clicks)
-- and grey text. buttonParameters keeps their real look for later.
local ALWAYS_ON = {
  veil = true, header = true, logTitle = true,
  bankLabel = true, bankTreasuryLabel = true, gameLogLabel = true, logPageLabel = true,
  nextLogPageButton = true, prevLogPageButton = true, nextLogPageLabel = true, prevLogPageLabel = true,
  newGameLabel = true, newGameButton = true, confirmNewGameYes = true, confirmNewGameNo = true, autoSetupButton = true, autoDraftButton = true,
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

-- The same, but only when something changes: for what each refresh redraws
function setBankButton(name, changes)
  local button = buttonParameters[name]
  for key, value in pairs(changes) do
    if button[key] ~= value then
      editBankButton(name, changes)
      return
    end
  end
end

-- Redraws every button after the game is set up or loaded
function showGameButtons()
  for _, name in ipairs(buttonOrder) do
    if not ALWAYS_ON[name] then self.editButton(shownButton(name)) end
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
privateOwners = {}     -- privateOwners[independent] = seat or company holding its card
zoneCardNames = {}     -- zoneCardNames[holder][card name] = true, from the last refresh
markerCardHolders = {} -- markerCardHolders[private name] = seat or company holding a MARKER_PRIVATES card
gameLog = {}

function onSave()
  return JSON.encode({
    gameEntities = gameEntities,
    gameLog = gameLog,
    independents = independentsForSave(),
    gamePhase = gamePhase,
    incomePaid = incomePaid,
    gamePlayers = gamePlayers,
    currentRound = currentRound,
    roundSet = roundSet,
    operated = operated,
    undoHistory = undoHistory,
    launched = launchedList(),
    tradeReturns = tradeReturns,
    issues = issues,
    bankBroken = bankBroken,
    endSet = endSet,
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
    -- Saves from before the phases were automatic only know phase III
    gamePhase = loaded_data.gamePhase or (loaded_data.phaseIII and 3 or 1)
    incomePaid = loaded_data.incomePaid == true
    gamePlayers = loaded_data.gamePlayers
    currentRound = loaded_data.currentRound or 1
    roundSet = loaded_data.roundSet or 1
    operated = loaded_data.operated or {}
    undoHistory = loaded_data.undoHistory or {}
    tradeReturns = loaded_data.tradeReturns or {}
    issues = loaded_data.issues or {}
    bankBroken, endSet = loaded_data.bankBroken == true, loaded_data.endSet
    launched, launchedUnknown = {}, loaded_data.launched == nil
    for _, company in ipairs(loaded_data.launched or {}) do launched[company] = true end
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
    showNewGameArea()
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
    checkPhase()
  end
  checkPrices()
  checkShareTrades()
  checkOperatingOrder()
  updatePayments()
  privateIncomeTooltipUpdate()
end

-- Shows every treasury, on the boards and on the Bank's buttons
function updateTreasuryLabels()
  for entity = FIRST_SEAT, LAST_PRIVATE do
    local data = gameEntities[entity]
    local board = getObjectFromGUID(data.board)
    if board ~= nil then board.call('updateTreasury', {data.treasury}) end
    local inGame = gameStarted and not removedEntities[entity]
    setBankButton('entityButton' .. entity, {label = inGame and '[b]' .. data.name .. '[/b]\n' .. money(data.treasury) or data.name})
  end
  setBankButton('bankTreasuryLabel', {label = money(gameEntities[BANK].treasury)})
  updatePayments()
end

----------------------------------------------------------------------------
-- 4. Keypad
----------------------------------------------------------------------------

-- The number typed, also 0, or nil when nothing is typed
function typedValue()
  return tonumber(string.match(buttonParameters.operationValueLabel.label, '%d+'))
end

-- The number typed if it is more than $0, or nil
function getOperationValue()
  local value = typedValue()
  if value == nil or value <= 0 then return nil end
  return value
end

function setOperationValue(digits)
  editBankButton('operationValueLabel', {label = '$' .. digits})
  updatePayments()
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
-- 5. Selection and payment buttons
--
-- A click on a seat or company selects it: it gets a gold frame and stays
-- selected, also after a payment. The payment buttons then act for it with
-- the amount typed, and show what will happen. A payment that is not possible
-- is pale; a click on it says why. PAYS ANOTHER waits for a click on who
-- receives the money.
----------------------------------------------------------------------------

selected = nil           -- the selected seat, company or independent
local framed = nil       -- where the gold frame is
pickingReceiver = false  -- PAYS ANOTHER waits for a click on the receiver

-- A seat or company was clicked
function selectEntity(entity, playerColor)
  if pickingReceiver and entity ~= selected then
    pickingReceiver = false
    makeTransfer(entity, selected, playerColor)
    updatePayments()
    return
  end
  pickingReceiver = false
  selected = entity
  updatePayments()
end

-- Clears the amount and the selection
function resetOperations()
  selected = nil
  pickingReceiver = false
  operationValueClear()
end

-- CLR: the amount first, then the selection
function clearPressed()
  if typedValue() == nil and not pickingReceiver then
    resetOperations()
    return
  end
  pickingReceiver = false
  operationValueClear()
end

-- What a corporation's payout does to its price, or '' with no token
local function pricePreview(company, payout)
  local now = sharePrices[company]
  if now == nil then return '' end
  local column = math.max(1, math.min(#PRICE_TRACK, now.column + priceStepsForPayout(payout, now.price)))
  if column == now.column then return ', price stays $' .. now.price end
  local up = column > now.column
  return ', [' .. (up and UP_GREEN or DOWN_RED) .. ']price ' .. (up and 'up' or 'down') .. ' to $' .. PRICE_TRACK[column] .. '[-]'
end

-- Why the selected company cannot pay out the typed run, or nil
function runProblem(kind)
  local run = typedValue()
  if run == nil then return 'Type the run value first' .. (kind == 'withhold' and ' (0 when it ran nothing)' or '') end
  if run % 10 ~= 0 then return 'A run is always a multiple of $10' end
  if run == 0 and kind ~= 'withhold' then return 'A run of $0 can only be withheld' end
  return nil
end

-- Why an independent cannot run for its owner, or nil
function independentProblem(independent, owner)
  local name, state = gameEntities[independent].name, independents[independent]
  if state == nil or state.status == 'closed' then return name .. ' is closed' end
  if state.status == 'bought' then
    return name .. ' was bought by ' .. gameEntities[state.boughtBy].name .. ': its train now runs for that corporation'
  end
  if owner == nil then return 'Nobody owns ' .. name .. ': put its private card on a player board' end
  if not isSeat(owner) then
    return name .. ' belongs to ' .. gameEntities[owner].name .. ': its train now runs for that corporation'
  end
  return nil
end

-- 'Seat 1 $72', for each holder paid by a run
local function payoutLines(company, perShare, retained, countOf)
  local lines = {}
  for seat = FIRST_SEAT, LAST_SEAT do
    local shares = countOf(seat, company)
    if shares > 0 and perShare > 0 then table.insert(lines, gameEntities[seat].name .. ' ' .. money(shares * perShare)) end
  end
  local own = countOf(company, company) * perShare + retained
  if own > 0 then table.insert(lines, gameEntities[company].name .. ' ' .. money(own)) end
  return lines
end

local PAYMENT_TITLES = {payfull = 'PAY FULL', payhalf = 'PAY HALF', withhold = 'WITHHOLD'}
local HIDDEN = {label = '', tooltip = '', width = 0, height = 0}

local function showPayment(name, title, result, problem)
  setBankButton(name, {
    label = '[b]' .. title .. '[/b]\n' .. (problem or result), width = PAYMENT_WIDTH, height = PAYMENT_HEIGHT,
    color = problem and PALE or TAN, font_color = problem and PALE_TEXT or INK,
  })
end

-- The three dividend buttons for the selected company
local function updateDividendButtons()
  if isSeat(selected) or launchingSeat(selected) ~= nil then
    for _, name in ipairs({'payFullButton', 'payHalfButton', 'WithholdButton'}) do setBankButton(name, HIDDEN) end
  elseif isIndependent(selected) then
    -- Always split 50/50 with the owner (6.72): one button
    local owner = privateOwners[selected]
    local problem, result = independentProblem(selected, owner) or runProblem(), ''
    if problem == nil then
      local half = money(typedValue() / 2)
      result = gameEntities[owner].name .. ' ' .. half .. ', ' .. gameEntities[selected].name .. ' ' .. half
    end
    -- The long reasons are for the click; the button has room for the first part
    showPayment('payFullButton', 'SPLIT 50/50', result, problem and problem:match('^[^:]+'))
    setBankButton('payFullButton', {tooltip = 'An independent railroad always splits its run with its owner'})
    setBankButton('payHalfButton', HIDDEN)
    setBankButton('WithholdButton', HIDDEN)
  else
    for name, kind in pairs({payFullButton = 'payfull', payHalfButton = 'payhalf', WithholdButton = 'withhold'}) do
      local problem = selected == nil and 'Select a company first' or runProblem(kind)
      local result, tooltip = '', ''
      if problem == nil then
        local perShare, retained = payoutValues(kind, typedValue())
        if typedValue() == 0 then
          result = 'ran nothing'
        elseif kind == 'withhold' then
          result = 'keeps ' .. money(retained)
        else
          result = money(perShare) .. ' a share' .. (retained > 0 and ', keeps ' .. money(retained) or '')
        end
        result = result .. pricePreview(selected, perShare * 10)
        tooltip = table.concat(payoutLines(selected, perShare, retained, countShown), '\n')
      end
      showPayment(name, PAYMENT_TITLES[kind], result, problem)
      setBankButton(name, {tooltip = tooltip})
    end
  end
end

-- The price grid, while the selected corporation waits for its launch price
local function updateLaunchButtons(seat)
  if seat == nil then
    setBankButton('launchTitle', HIDDEN)
    for _, price in ipairs(LAUNCH_PRICES) do setBankButton('launchButton' .. price, HIDDEN) end
    setBankButton('launchByHandButton', HIDDEN)
    return
  end
  local name, payer = gameEntities[selected].name, gameEntities[seat].name
  setBankButton('launchTitle', {width = PAYMENT_WIDTH, height = PAYMENT_HEIGHT, label = '[b]LAUNCH ' .. name .. '[/b]\n' .. payer .. ' pays twice the share price'})
  for _, price in ipairs(LAUNCH_PRICES) do
    local possible = gameEntities[seat].treasury >= 2 * price
    setBankButton('launchButton' .. price, {
      label = '[b]$' .. price .. '[/b]\npays $' .. 2 * price, width = 1030, height = PAYMENT_HEIGHT,
      color = possible and TAN or PALE, font_color = possible and INK or PALE_TEXT,
      tooltip = payer .. ' pays $' .. 2 * price .. ' into the ' .. name .. ' treasury (5.34)' ..
        (name == 'IC' and '.\nThe bank adds a $' .. price .. ' bonus (5.35)' or ''),
    })
  end
  setBankButton('launchByHandButton', {label = 'BY HAND', width = 1030, height = PAYMENT_HEIGHT,
    tooltip = 'You move the money and the price token yourselves'})
end

-- ISSUE and REDEEM one share of the selected corporation, in an OR
function updateIssueButtons(visible)
  if not visible then
    setBankButton('issueButton', HIDDEN)
    setBankButton('redeemButton', HIDDEN)
    return
  end
  for name, kind in pairs({issueButton = 'issue', redeemButton = 'redeem'}) do
    local terms = shareTerms(kind, selected, 1, saleState(selected))
    local result = terms.problem
    if result == nil then
      result = (kind == 'issue' and 'gets ' or 'pays ') .. money(terms.amount) .. ', up to ' .. terms.limit
      if terms.forced then result = 'for a train: ' .. money(terms.amount) end
    end
    setBankButton(name, {
      label = '[b]' .. (kind == 'issue' and 'ISSUE' or 'REDEEM') .. ' 1 SHARE[/b]\n' .. result,
      width = 1583, height = PAYMENT_HEIGHT, tooltip = terms.tooltip,
      color = terms.problem and PALE or TAN, font_color = terms.problem and PALE_TEXT or INK,
    })
  end
end

-- Shares of a company on a board, from the last refresh
function countShown(holder, company)
  return shareCounts[holder] and shareCounts[holder][company] or 0
end

-- Redraws the selection and the payment buttons. Runs after each click and
-- each refresh (shares and prices move); only edits what changed.
function updatePayments()
  local amount = getOperationValue()
  local text, band, bandText = 'Click a seat or a company', PALE, PALE_TEXT
  local launchSeat = launchingSeat(selected)
  if selected ~= nil then
    local data = gameEntities[selected]
    text = '[b]' .. data.name .. '[/b]   ' .. money(data.treasury)
    band, bandText = buttonParameters['entityButton' .. selected].color, buttonParameters['entityButton' .. selected].font_color
    if sharePrice(selected) ~= nil then text = text .. '   share price $' .. sharePrice(selected) end
    if launchSeat ~= nil then text = '[b]' .. data.name .. '[/b]   choose its share price' end
    if pickingReceiver then
      text, band, bandText = '[b]' .. data.name .. '[/b] pays ' .. money(amount or 0) .. ' to: click who receives', GOLD, INK
    end
    setBankButton('selectionFrame', {width = 715, height = 585})
    if framed ~= selected then
      framed = selected
      editBankButton('selectionFrame', {position = entityPosition(selected, 0.09)})
    end
  else
    setBankButton('selectionFrame', {width = 0, height = 0})
  end
  setBankButton('selectedLabel', {label = text, color = band, hover_color = band, press_color = band, font_color = bandText})
  updateDividendButtons()
  updateLaunchButtons(launchSeat)
  local ready = selected ~= nil and amount ~= nil
  local canPay = ready and gameEntities[selected].treasury >= amount
  local withShares = launchSeat == nil and isCompany(selected) and gameStarted and not draftRunning and currentRound > 1
  updateIssueButtons(withShares)
  local function showPays(name, label, possible)
    if launchSeat ~= nil then
      setBankButton(name, HIDDEN)
      return
    end
    local place = PAYS_LOOK[name][withShares and 'low' or 'tall']
    setBankButton(name, {label = label, color = possible and TAN or PALE, font_color = possible and INK or PALE_TEXT,
      width = 1030, height = place.height, position = place.position, font_size = place.font_size})
  end
  showPays('paysBankButton', '[b]PAYS[/b]\nTHE BANK', canPay)
  showPays('getsButton', '[b]GETS[/b]\nFROM BANK', ready)
  showPays('paysAnotherButton', '[b]PAYS[/b]\nANOTHER', canPay)
  if pickingReceiver then setBankButton('paysAnotherButton', {label = '[b]CANCEL[/b]', color = GOLD, font_color = INK}) end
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

-- Moves the typed amount. Returns true if it was paid; the selection stays.
function makeTransfer(target, source, playerColor)
  if not requireGame(playerColor) then return false end
  if selected == nil then
    warn('Select a seat or a company first', playerColor)
    return false
  end
  local value = getOperationValue()
  if value == nil then
    warn('Type a value greater than $0 first', playerColor)
    return false
  end
  startAction()
  local paid = transferFunds(value, target, source, playerColor)
  if paid then
    finishAction('Transferred ' .. money(value) .. ' from ' .. gameEntities[source].name .. ' to ' .. gameEntities[target].name,
      money(value) .. ' ' .. gameEntities[source].name .. ' to ' .. gameEntities[target].name)
    operationValueClear()
  else
    cancelAction()
  end
  return paid
end

function paysBank(obj, playerColor)
  pickingReceiver = false
  makeTransfer(BANK, selected, playerColor)
  updatePayments()
end

function getsFromBank(obj, playerColor)
  pickingReceiver = false
  makeTransfer(selected, BANK, playerColor)
  updatePayments()
end

-- The next seat or company clicked receives the money (selectEntity)
function paysAnother(obj, playerColor)
  if pickingReceiver then
    pickingReceiver = false
  elseif not requireGame(playerColor) then
    return
  elseif selected == nil then
    warn('Select a seat or a company first', playerColor)
  elseif getOperationValue() == nil then
    warn('Type a value greater than $0 first', playerColor)
  elseif gameEntities[selected].treasury < getOperationValue() then
    warn(gameEntities[selected].name .. ' only has ' .. money(gameEntities[selected].treasury), playerColor)
  else
    pickingReceiver = true
  end
  updatePayments()
end

-- Transfer values between target and source treasury.
-- Only the Bank may go below $0; at $0 it is broken (section 9k).
-- quiet: no chat or log line; the caller writes one for the whole payment.
-- Returns true if the transfer happened.
function transferFunds(transferValue, target, source, playerColor, quiet)
  local value = tonumber(transferValue)
  if value == nil or value <= 0 then return false end
  if not hasTreasury(target) or not hasTreasury(source) or target == source then return false end

  local sourceEntity = gameEntities[source]
  local targetEntity = gameEntities[target]
  if source ~= BANK and sourceEntity.treasury < value then
    warn(sourceEntity.name .. ' only has ' .. money(sourceEntity.treasury) .. ', cannot pay ' .. money(value), playerColor)
    return false
  end

  targetEntity.treasury = targetEntity.treasury + value
  sourceEntity.treasury = sourceEntity.treasury - value
  recordMoney(source, target, value)

  updateTreasuryLabels()
  local message = 'Transferred ' .. money(value) .. ' from ' .. sourceEntity.name .. ' to ' .. targetEntity.name
  if not quiet then
    printToAll(message)
    insertToLog(message)
  end

  if not bankBroken and gameEntities[BANK].treasury <= 0 then breakBank() end
  return true
end

----------------------------------------------------------------------------
-- 6b. Undo
--
-- Each action (a transfer, a payout, the private income, the end of a round,
-- a share trade with its price drop, a launch) records what it changes between
-- startAction and finishAction. The UNDO button takes back the last one:
-- the money, the price tokens, the mark in the operating order, the round.
-- A first click names the action and asks to confirm. The log keeps both
-- lines. Cards and shares are never moved.
-- Money that moves outside an action (an independent is funded or bought,
-- the draft, phase III) goes with cards on the table, so it clears the list.
----------------------------------------------------------------------------

UNDO_LIMIT = 20
UNDO_CONFIRM_SECONDS = 4
undoHistory = {}       -- saved; the last action at the end
undoAction = nil       -- the action being recorded
undoConfirming = nil   -- the action a first click asked to undo

function startAction()
  undoAction = {money = {}, prices = {}, incomePaid = incomePaid}
end

-- text: for the log and the chat. short: for the button.
function finishAction(text, short)
  undoAction.text, undoAction.short = text, short
  table.insert(undoHistory, undoAction)
  if #undoHistory > UNDO_LIMIT then table.remove(undoHistory, 1) end
  undoAction, undoConfirming = nil, nil
  showUndoButton()
end

function cancelAction()
  undoAction = nil
end

function clearUndo()
  undoHistory, undoConfirming = {}, nil
  showUndoButton()
end

function recordMoney(source, target, value)
  if undoAction == nil then
    clearUndo()
  else
    table.insert(undoAction.money, {source = source, target = target, value = value})
  end
end

function recordPrice(company, token, to)
  if undoAction == nil then return end
  table.insert(undoAction.prices, {company = company, from = token.column, to = to, x = token.x, y = token.y, z = token.z})
end

function showUndoButton()
  local last = undoHistory[#undoHistory]
  local visible = gameStarted and pendingPlayerCount == nil and not choosingPlayers
  local look = {label = '', width = 0, height = 0, color = PALE, font_color = PALE_TEXT, tooltip = 'Nothing to undo'}
  if visible then look.label, look.width, look.height = '[b]UNDO[/b]', 1700, 430 end
  if visible and last ~= nil then
    look.label = look.label .. '\n' .. last.short
    look.color, look.font_color = TAN, INK
    look.tooltip = 'Take back: ' .. last.text .. '.\nClick twice to confirm'
    if undoConfirming ~= nil then
      look.label = '[b]CLICK AGAIN TO UNDO[/b]\n' .. last.short
      look.color, look.font_color = CONFIRM_RED, WHITE
    end
  end
  setBankButton('undoButton', look)
end

function undoPressed(obj, playerColor)
  if not requireGame(playerColor) then return end
  local last = undoHistory[#undoHistory]
  if last == nil then
    warn('Nothing to undo', playerColor)
    return
  end
  if undoConfirming ~= last then
    undoConfirming = last
    showUndoButton()
    warn('Click again to undo: ' .. last.text, playerColor)
    Wait.time(function()
      if undoConfirming == last then
        undoConfirming = nil
        showUndoButton()
      end
    end, UNDO_CONFIRM_SECONDS)
    return
  end
  table.remove(undoHistory)
  undoConfirming = nil
  undoLast(last)
  showUndoButton()
end

function undoLast(last)
  for _, item in ipairs(last.money) do
    gameEntities[item.target].treasury = gameEntities[item.target].treasury - item.value
    gameEntities[item.source].treasury = gameEntities[item.source].treasury + item.value
  end
  if last.broke ~= nil then
    gameEntities[BANK].treasury = gameEntities[BANK].treasury - last.broke.added
    bankBroken, endSet = false, last.broke.endSet
  end
  incomePaid = last.incomePaid
  insertToLog('Undone: ' .. last.text)
  broadcastToAll('Undone: ' .. last.text, {1, 1, 1})
  undoPrices(last.prices)
  if last.marked ~= nil then
    for i, company in ipairs(operated) do
      if company == last.marked then table.remove(operated, i) break end
    end
  end
  -- Selling again is a new sale, with its own price drop
  if last.sale ~= nil and saleTracking ~= nil then saleTracking.sales[last.sale] = nil end
  if last.trade ~= nil then
    local trade = last.trade
    table.insert(tradeReturns, {company = trade.company, from = trade.to, to = trade.from, count = trade.count})
    if not isSeat(trade.from) and not isSeat(trade.to) then
      moveShares(trade.company, trade.to, trade.from, trade.count)   -- issued or redeemed
    else
      broadcastToAll('Now move ' .. sharesText(trade.count, gameEntities[trade.company].name) .. ' back from ' ..
        holderName(trade.to) .. ' to ' .. holderName(trade.from) .. ': no money moves', {1, 1, 1})
    end
  end
  if last.issue ~= nil then setIssue(last.issue.company, last.issue.before) end
  if last.launch ~= nil then
    -- Back to choosing the price
    launched[last.launch] = nil
    selected = last.launch
  end
  if last.round ~= nil then
    currentRound, roundSet, operated = last.round.current, last.round.set, last.round.operated
    issues = last.round.issues or {}
    orderAnnounceTicks = nil
    Global.call('moveRoundMarker', {currentRound})
  end
  roundConfirming, pickingReceiver = false, false
  pushRoundButton()
  pushOperatingOrder()
  updateTreasuryLabels()
  updatePayments()
end

-- Puts each token back on its exact spot, unless somebody moved it since
function undoPrices(prices)
  local tokens = {}
  for _, token in ipairs(readPriceTokens()) do
    tokens[token.company] = tokens[token.company] or {}
    table.insert(tokens[token.company], token)
  end
  for _, price in ipairs(prices) do
    local list = tokens[price.company] or {}
    local token = list[1]
    -- The Bank's own move may still be under way
    if price.placed then
      returnPriceToken(price.company, list)
    elseif #list == 1 and (token.column == price.to or token.object.isSmoothMoving()) then
      token.object.setPositionSmooth({price.x, price.y + UNDO_DROP, price.z}, false, false)
    else
      warn('The ' .. gameEntities[price.company].name .. ' price token was moved: put it back on $' .. PRICE_TRACK[price.from] .. ' by hand')
    end
  end
end

-- Puts the price token of an undone launch back on its supply above the track
function returnPriceToken(company, list)
  local token = #list == 1 and list[1].object or nil
  local supply, loose = nil, nil
  for _, object in ipairs(getAllObjects()) do
    if object.getName() == gameEntities[company].name .. ' Token' then
      if onTokenSupply(object.getPosition()) and object ~= token then supply = object end
      if object.isSmoothMoving() then loose = object end
    end
  end
  token = token or loose      -- it may still be on its way to the track
  if token == nil then
    warn('Take the ' .. gameEntities[company].name .. ' token off the share price track by hand')
  elseif supply ~= nil then
    supply.putObject(token)
  else
    token.setPositionSmooth({TRACK_X0 + TRACK_PITCH * #PRICE_TRACK / 2, TOKEN_Y, TOKEN_SUPPLY_Z}, false, false)
  end
end

UNDO_DROP = 0.1   -- above the spot, so a token lands on the pile it came from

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

function payFullDividends(obj, playerColor) payDividends('payfull', playerColor) end
function payHalfDividends(obj, playerColor) payDividends('payhalf', playerColor) end
function withholdDividends(obj, playerColor) payDividends('withhold', playerColor) end

function payDividends(kind, playerColor)
  local company = selected
  if not requireGame(playerColor) then return end
  pickingReceiver = false
  if not canPayOut(company) then
    warn('Select a company first', playerColor)
    updatePayments()
    return
  end
  if isIndependent(company) then kind = 'split' end
  local problem = runProblem(kind)
  if problem ~= nil then
    warn(problem, playerColor)
    return
  end
  if kind == 'split' then
    payIndependent(company, typedValue(), playerColor)
    return
  end

  startAction()
  local run = typedValue()
  local name = gameEntities[company].name
  local perShare, retained = payoutValues(kind, run)
  -- Count again now, so a share moved in the last half second is counted right
  local counts = {}
  local function countNow(holder) return counts[holder] end
  for seat = FIRST_SEAT, LAST_SEAT do counts[seat] = countSharesNow(seat, company) end
  counts[company] = countSharesNow(company, company)
  for seat = FIRST_SEAT, LAST_SEAT do
    transferFunds(counts[seat] * perShare, seat, BANK, nil, true)
  end
  transferFunds(retained + counts[company] * perShare, company, BANK, nil, true)

  local text
  if run == 0 then
    text = name .. ' ran nothing'
  elseif kind == 'withhold' then
    text = name .. ' ran ' .. money(run) .. ' and withheld it'
  else
    text = name .. ' ran ' .. money(run) .. ' and paid ' .. (kind == 'payfull' and 'full' or 'half') .. ': ' .. money(perShare) .. ' a share'
    if retained > 0 then text = text .. ', kept ' .. money(retained) end
  end
  insertToLog(text)
  local lines = payoutLines(company, perShare, retained, countNow)
  printToAll(text .. (#lines > 0 and ' (' .. table.concat(lines, ', ') .. ')' or ''))
  incomePaid = false
  operationValueClear()
  markOperated(company)
  payoutPriceMove(company, math.floor(perShare * 10 + 0.5))   -- a whole number, also in Lua 5.3+
  finishAction(text, name .. ' ran ' .. money(run))
end

-- An independent railroad splits its revenue 50/50, with no rounding,
-- between its owner and its own treasury (rule 6.72). It cannot withhold.
function payIndependent(independent, run, playerColor)
  local owner = findPrivateOwnerNow(independent)
  local problem = independentProblem(independent, owner)
  if problem ~= nil then
    warn(problem, playerColor)
    return
  end
  startAction()
  transferFunds(run / 2, owner, BANK, nil, true)
  transferFunds(run / 2, independent, BANK, nil, true)
  local half = money(run / 2)
  local text = gameEntities[independent].name .. ' ran ' .. money(run) .. ': ' .. half .. ' to ' .. gameEntities[owner].name ..
    ', ' .. half .. ' to ' .. gameEntities[independent].name
  insertToLog(text)
  printToAll(text)
  incomePaid = false
  operationValueClear()
  markOperated(independent)
  finishAction(text, gameEntities[independent].name .. ' ran ' .. money(run))
end

----------------------------------------------------------------------------
-- 7b. Independent railroads: starting treasury, purchase and closing
--
-- The Bank watches where the Big 4 and Michigan Southern private cards are:
--   card arrives on a player board  -> the bank gives its starting treasury (once)
--   card arrives on a corporation   -> its treasury goes to that corporation (rule 6.92)
--   phase III begins (section 9j) -> unbought ones close and their treasury
--                                      goes back to the bank (rule 8.1)
-- A card must stay on a board for OWNER_STABLE_TICKS refreshes, and cards held in a
-- player's hand are ignored, so dragging a card across a board does nothing.
----------------------------------------------------------------------------

independents = {}  -- independents[entity] = {funded = bool, status = 'open'|'bought'|'closed', boughtBy = entity}
ownerTracking = {known = false, seen = {}, stable = {}, confirmed = {}}
local legacySave = false   -- loaded a save from before v0.17, with no independent state
local lastStatusPushed = {}

function resetIndependents()
  for independent in pairs(INDEPENDENT_CARDS) do
    independents[independent] = {funded = false, status = 'open'}
  end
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
  clearUndo()
  local amount = gameEntities[independent].treasury
  if amount > 0 then transferFunds(amount, corporation, independent) end
  insertToLog(corporationName .. ' bought ' .. name)
  broadcastToAll(corporationName .. ' bought ' .. name .. ': its $' .. amount .. ' treasury went to ' .. corporationName ..
    '. Pay the owner with a transfer, move the 2-train to ' .. corporationName .. ' and replace the token.')
  pushIndependentStatus()
end

-- Phase III: unbought independents close, and their treasury goes back to the
-- bank (8, 8.1). Returns the card names of the closed ones.
function closeIndependents()
  local closed = {}
  for independent = FIRST_PRIVATE, LAST_PRIVATE do
    local state = independents[independent]
    if isIndependent(independent) and state.status == 'open' then
      local name = gameEntities[independent].name
      local amount = gameEntities[independent].treasury
      if amount > 0 then transferFunds(amount, BANK, independent) end
      state.status = 'closed'
      table.insert(closed, INDEPENDENT_CARDS[independent])
      insertToLog(name .. ' closed')
      broadcastToAll(name .. ' closed: its $' .. amount .. ' went back to the bank', {1, 1, 1})
    end
  end
  pushIndependentStatus()
  return closed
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
incomeConfirming = false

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
  if gamePhase >= 3 then
    tooltip = 'Phase III has started: the private companies are gone and pay no income'
  else
    local lines = {'Start of each operating round: the bank pays each private company\'s income to its owner'}
    for _, item in ipairs(privateIncomes(function(holder) return zoneCardNames[holder] end)) do
      table.insert(lines, incomeLine(item))
    end
    tooltip = table.concat(lines, '\n')
  end
  setBankButton('privateIncomeButton', {tooltip = tooltip})
end

local function showIncomeButton(confirm)
  if confirm then
    editBankButton('privateIncomeButton', {label = 'PAY INCOME AGAIN?', color = {170/255, 0, 0}, font_color = WHITE})
  else
    editBankButton('privateIncomeButton', {label = 'PRIVATE INCOME', color = TAN, font_color = INK})
  end
end

function buttonPressPrivateIncome(obj, playerColor)
  if not requireGame(playerColor) then return end
  if draftRunning then
    warn('Finish the private draft first', playerColor)
    return
  end
  if gamePhase >= 3 then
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

  startAction()
  local lines, short = {}, {}
  local steamboatOwner = nil
  for _, item in ipairs(incomes) do
    transferFunds(item.total, item.holder, BANK, nil, true)
    table.insert(lines, incomeLine(item))
    table.insert(short, gameEntities[item.holder].name .. ' $' .. item.total)
    for _, name in ipairs(item.privates) do
      if name == 'Steamboat Company' and isSeat(item.holder) then steamboatOwner = item.holder end
    end
  end
  incomePaid = true
  finishAction('Private income', 'private income')
  insertToLog('Private income: ' .. table.concat(short, ', '))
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

LOG_LINES_PER_PAGE = 9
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
  editBankButton(labelName, {font_color = enabled and INK or {128/255, 128/255, 128/255}})
end

-- A longer line would spill off the Bank: entries wrap, continuation indented
LOG_LINE_WIDTH = 56
LOG_INDENT = '      '
NBSP = ' '   -- a space that counts for the width of a line
LOG_RULER = 106      -- NBSPs as wide as the panel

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
  -- Always a full page of lines, with an invisible widest line at the end:
  -- the label is centred on its text, and this keeps the text in place
  for i = 1, LOG_LINES_PER_PAGE do
    local line = pages[logPage][i] or ' '
    text = text .. line:gsub('^(%d+) %- ', '[' .. MUTED .. ']%1[-]  ') .. '\n'
  end
  text = text .. string.rep(NBSP, LOG_RULER)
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
local function forEachCardIn(zoneGuid, fn)
  local zone = getObjectFromGUID(zoneGuid or '')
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

local function forEachCardName(holder, fn)
  forEachCardIn(gameEntities[holder].zone, fn)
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
-- 9c. Presidents and launches (rules 5.24, 5.34, 5.35, 5.37)
--
-- When a corporation's President certificate first stays on a seat board,
-- the corporation is launched: Global.lua puts its home token on the map
-- (unless it is already there), and the Bank selects the corporation and
-- shows the launch prices until one is picked. The player pays twice the
-- price into its treasury (the bank adds a bonus for the IC), and a token
-- from the supply above the track goes on that price. A certificate back on
-- its charter makes the corporation available again. When a player holds more of a corporation
-- than its President, the Bank warns that the President certificate changes
-- hands. It never moves the certificates itself.
----------------------------------------------------------------------------

local presidentTracking = nil   -- {seen = {}, stable = {}, confirmed = {}} per company
launched = {}             -- launched[company] = true once its price is picked; saved
launchedUnknown = false   -- loaded a save from before launches: every President counts as launched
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

-- The seat that launches this corporation and has not picked its price, or nil
function launchingSeat(company)
  if not isCompany(company) or not gameStarted or draftRunning then return nil end
  if launched[company] or presidentTracking == nil then return nil end
  return presidentTracking.confirmed[company]
end

function launchedList()
  local list = {}
  for company = FIRST_COMPANY, LAST_COMPANY do
    if launched[company] then table.insert(list, company) end
  end
  return list
end

-- A price was clicked: pays for the selected corporation and places its token
function launchPressed(price, playerColor)
  local company, seat = selected, launchingSeat(selected)
  if seat == nil then return end
  local name = gameEntities[company].name
  startAction()
  if not transferFunds(2 * price, company, seat, playerColor, true) then
    cancelAction()
    return
  end
  undoAction.launch = company
  launched[company] = true
  local text = gameEntities[seat].name .. ' launched ' .. name .. ' at $' .. price .. ': $' .. 2 * price .. ' to its treasury'
  if name == 'IC' then
    transferFunds(price, company, BANK, nil, true)
    text = text .. ', and a $' .. price .. ' bonus from the bank'
  end
  insertToLog(text)
  broadcastToAll(text, {1, 1, 1})
  placePriceToken(company, price)
  finishAction(gameEntities[seat].name .. ' launched ' .. name .. ' at $' .. price, name .. ' launch at $' .. price)
  updatePayments()
end

function launchByHand(obj, playerColor)
  local seat = launchingSeat(selected)
  if seat == nil then return end
  launched[selected] = true
  local name = gameEntities[selected].name
  insertToLog(gameEntities[seat].name .. ' launched ' .. name .. ' by hand')
  broadcastToAll(name .. ' is launched by hand: pay twice its share price into its treasury' ..
    (name == 'IC' and ', plus the price from the bank' or '') .. ', and put its token on the track', {1, 1, 1})
  updatePayments()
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
      if launchedUnknown and president ~= nil then launched[company] = true end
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
          if launchingSeat(company) ~= nil then
            selected, pickingReceiver = company, false
            operationValueClear()
            broadcastToAll(gameEntities[president].name .. ' launches ' .. name .. ': choose its share price on the Bank', {1, 1, 1})
          end
        end
      end
      -- Back on its charter: available again
      local onCharter = zoneCardNames[company] ~= nil and zoneCardNames[company][name .. ' President Share']
      if launched[company] and onCharter and president == nil and t.confirmed[company] == nil then
        launched[company] = nil
        if not draftRunning then warn('The ' .. name .. ' President certificate is back on its charter. UNDO gives back the money of a launch') end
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
  if first then launchedUnknown = false end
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

-- False while the company's token is held, doubled or on its way to a column
function priceSettled(company)
  local t = priceTracking
  return t ~= nil and t.seen[company] == t.confirmed[company] and t.stable[company] >= OWNER_STABLE_TICKS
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
  if isLastRound() then
    if roundConfirming then return {label = 'CLICK AGAIN TO CONFIRM', tooltip = 'Counts the final scores', confirm = true} end
    return {label = 'END THE GAME', tooltip = 'After the last payout of ' .. roundName() .. ': shows the final scores (10.3)'}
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
    local text = 'Click again to end ' .. (isLastRound() and 'the game and count the scores' or roundName())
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
  if isLastRound() then
    pushRoundButton()
    endGame(playerColor)
    return
  end
  advanceRound()
end

function advanceRound()
  startAction()
  undoAction.round = {current = currentRound, set = roundSet, operated = operated, issues = issues}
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
  tradeReturns, issues = {}, {}
  insertToLog(ended .. ' ends. ' .. roundName() .. ' begins')
  local line = roundName() .. ' begins'
  if currentRound > 1 then
    incomePaid = false
    if roundSet == 1 and currentRound == 2 then
      line = line .. '. The first OR of the game runs in reverse price order'
    end
    if gamePhase < 3 then line = line .. '. Pay the private income first (PRIVATE INCOME on the Bank)' end
  end
  if isLastRound() then
    line = line .. '. This is the last round of the game'
  elseif endSet ~= nil and roundSet >= endSet then
    line = line .. '. The game ends after ' .. roundName(3, endSet)
  end
  broadcastToAll(line, {1, 1, 1})
  Global.call('moveRoundMarker', {currentRound})
  pushRoundButton()
  operated = {}
  orderAnnounceTicks = currentRound > 1 and ORDER_ANNOUNCE_TICKS or nil
  pushOperatingOrder()
  finishAction('End of ' .. ended, 'end of ' .. ended)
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

TOKEN_SUPPLY_Z = 23.56   -- the stacks of price tokens above the track (layout.py)

function onTokenSupply(position)
  return math.abs(position.z - TOKEN_SUPPLY_Z) < 1 and position.x > TRACK_X0 and position.x < TRACK_X0 + TRACK_PITCH * #PRICE_TRACK
end

-- Puts the token of a launched corporation on its price, below the tokens
-- there (4.33): the one already on the track, or one from the supply
function placePriceToken(company, price)
  local name = gameEntities[company].name
  local to, mine, others = nil, {}, {}
  for column, value in ipairs(PRICE_TRACK) do if value == price then to = column end end
  for _, token in ipairs((readPriceTokens())) do
    if token.company == company then
      table.insert(mine, token)
    elseif token.column == to then
      table.insert(others, token)
    end
  end
  local spot = entrySpot(to, others)
  if #mine == 1 then
    if mine[1].column == to then return end
    recordPrice(company, mine[1], to)
    mine[1].object.setPositionSmooth({spot.x, spot.y, spot.z}, false, false)
    return
  end
  local supply = nil
  for _, object in ipairs(getAllObjects()) do
    if object.getName() == name .. ' Token' and object.held_by_color == nil and onTokenSupply(object.getPosition()) then supply = object end
  end
  if #mine > 1 or supply == nil then
    warn('Put one ' .. name .. ' token on $' .. price .. ' by hand')
    return
  end
  if supply.getQuantity() > 1 then
    supply.takeObject({position = {spot.x, spot.y, spot.z}, rotation = {0, 180, 0}, smooth = true})
  else
    supply.setPositionSmooth({spot.x, spot.y, spot.z}, false, false)
  end
  table.insert(undoAction.prices, {company = company, placed = true, to = to})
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
        recordPrice(company, token, to)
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
-- 9g. Share trades (rules 5.21 to 5.23, 5.32, 5.33, 6.88)
--
-- The money of a trade follows the cards:
--   seat -> Stock Market      the bank pays the seller, in any round (in an OR
--                             a President sells for a forced train, 6.88)
--   Stock Market -> seat      the buyer pays the bank, in a Stock Round
--   charter -> seat           the buyer pays the corporation, in a Stock Round
--   charter <-> Stock Market  issued or redeemed, in an OR (section 9i)
-- Between seats (a Presidency swap) and back to a charter no money moves, and
-- the two shares of a launched President certificate are paid by the launch.
-- When the President sells, the price then moves one column left, once per
-- sale. A sale lasts the seller's turn: more shares of that corporation are
-- the same sale, at the same price, until another seat's shares change, the
-- seller buys, the round ends, or SALE_TIMEOUT_TICKS pass with nothing new.
-- The Bank compares each settled state with the last one where all ten shares
-- were on the table (none in a hand), so a share carried slowly still counts.
-- After an UNDO, or a purchase nobody could pay, the shares are on the wrong
-- board: tradeReturns holds the way back, which then moves no money.
----------------------------------------------------------------------------

SALE_TIMEOUT_TICKS = 120   -- 60 seconds

saleTracking = nil   -- {seen, stable, baseline, sales} per company
tradeReturns = {}    -- {{company, from, to, count}, ...}: moves to ignore; saved

local function holdings(company)
  local state = {count = {}, total = 0, president = presidentSeat(company)}
  for _, holder in ipairs(shareHolders()) do
    local n = shareCounts[holder] and shareCounts[holder][company] or 0
    state.total = state.total + n
    state.count[holder] = n
  end
  local certificate = gameEntities[company].name .. ' President Share'
  state.certificateHome = zoneCardNames[company] ~= nil and zoneCardNames[company][certificate] == true
  local key = {tostring(state.president)}
  for _, holder in ipairs(shareHolders()) do table.insert(key, state.count[holder]) end
  state.key = table.concat(key, ',')
  return state
end

-- The trades between two settled states: {{from, to, count}, ...}. Returns
-- nil when several seats traded at once and it is not clear who did what.
local function tradesBetween(company, before, now)
  local change = {}
  for _, holder in ipairs(shareHolders()) do change[holder] = now.count[holder] - before.count[holder] end
  if before.certificateHome and before.president == nil and now.president ~= nil then
    change[now.president], change[company] = change[now.president] - 2, change[company] + 2
  end
  for i = #tradeReturns, 1, -1 do
    local back = tradeReturns[i]
    if back.company == company then
      local n = math.max(0, math.min(back.count, -change[back.from], change[back.to]))
      change[back.from], change[back.to] = change[back.from] + n, change[back.to] - n
      back.count = back.count - n
      if n > 0 then
        printToAll(sharesText(n, gameEntities[company].name) .. ' back from ' .. holderName(back.from) .. ' to ' .. holderName(back.to) .. ': no money moves', {1, 1, 1})
      end
      if back.count == 0 then table.remove(tradeReturns, i) end
    end
  end
  local trades, sellers, buyers, sold, bought = {}, {}, {}, 0, 0
  for seat = FIRST_SEAT, LAST_SEAT do
    if change[seat] < 0 then
      table.insert(sellers, seat)
      sold = sold - change[seat]
    elseif change[seat] > 0 then
      table.insert(buyers, seat)
      bought = bought + change[seat]
    end
  end
  local toMarket, fromMarket, fromCharter = change[STOCK_MARKET], -change[STOCK_MARKET], -change[company]
  if toMarket > 0 and #sellers > 0 then
    if #sellers > 1 and sold ~= toMarket then return nil end
    for _, seat in ipairs(sellers) do
      table.insert(trades, {from = seat, to = STOCK_MARKET, count = math.min(-change[seat], toMarket)})
    end
  end
  local offered = math.max(0, fromMarket) + math.max(0, fromCharter)
  if offered > 0 and #buyers > 0 then
    if #buyers > 1 and (bought ~= offered or (fromMarket > 0 and fromCharter > 0)) then return nil end
    for _, seat in ipairs(buyers) do
      local left = change[seat]
      for _, source in ipairs({STOCK_MARKET, company}) do
        local n = math.min(left, math.max(0, -change[source]))
        if n > 0 then table.insert(trades, {from = source, to = seat, count = n}) end
        left = left - n
      end
    end
  end
  -- What is left goes between the charter and the Stock Market
  for _, trade in ipairs(trades) do
    change[trade.from], change[trade.to] = change[trade.from] + trade.count, change[trade.to] - trade.count
  end
  for _, way in ipairs({{company, STOCK_MARKET}, {STOCK_MARKET, company}}) do
    local n = math.min(-change[way[1]], change[way[2]])
    if n > 0 then table.insert(trades, {from = way[1], to = way[2], count = n}) end
  end
  return trades
end

local function sellShares(company, trade, before)
  local t, name, seller = saleTracking, gameEntities[company].name, gameEntities[trade.from].name
  local byPresident = trade.from == before.president
  local open = t.sales[company]
  if open ~= nil and open.seller ~= trade.from then open = nil end
  local price = open and open.price or sharePrice(company)
  local shares = sharesText(trade.count, name)
  local text = seller .. (byPresident and ' (President)' or '') .. ' sold ' .. shares
  startAction()
  undoAction.trade = {company = company, from = trade.from, to = trade.to, count = trade.count}
  if price == nil then
    text = text .. ', not paid: ' .. name .. ' has no share price'
  else
    transferFunds(trade.count * price, trade.from, BANK, nil, true)
    text = text .. ' for ' .. money(trade.count * price)
  end
  if open ~= nil then text = text .. ', in the same sale' end
  insertToLog(text)
  broadcastToAll(text, price ~= nil and {1, 1, 1} or {1, 0.4, 0.4})
  if byPresident then
    if open == nil then
      undoAction.sale = company
      t.sales[company] = {seller = trade.from, price = price, ticks = SALE_TIMEOUT_TICKS}
      shiftPrices({{company = company, steps = -1, reason = seller .. ', the President, sold shares: one column left (5.22)'}})
    else
      open.ticks = SALE_TIMEOUT_TICKS
      broadcastToAll(name .. ': the price moves only once in a sale (5.22)', {1, 1, 1})
    end
  end
  finishAction(text, seller .. ' sold ' .. trade.count .. ' ' .. name)
end

local function buyShares(company, trade)
  local name, buyer = gameEntities[company].name, gameEntities[trade.to].name
  local price, shares = sharePrice(company), sharesText(trade.count, name)
  local receiver = trade.from == STOCK_MARKET and BANK or company
  if price == nil or price == 0 then
    warn(buyer .. ' took ' .. shares .. ', but ' .. name .. ' has no share price: pay by hand')
    return
  end
  local cost = trade.count * price
  if gameEntities[trade.to].treasury < cost then
    table.insert(tradeReturns, {company = company, from = trade.to, to = trade.from, count = trade.count})
    local text = buyer .. ' cannot pay ' .. money(cost) .. ' for ' .. shares .. ' (it has ' .. money(gameEntities[trade.to].treasury) .. ')'
    insertToLog(text)
    warn(text .. '. Put the shares back')
    return
  end
  startAction()
  undoAction.trade = {company = company, from = trade.from, to = trade.to, count = trade.count}
  transferFunds(cost, receiver, trade.to, nil, true)
  local text = buyer .. ' bought ' .. shares .. ' for ' .. money(cost) ..
    (receiver == BANK and ' from the Stock Market' or ', paid to ' .. name)
  insertToLog(text)
  broadcastToAll(text, {1, 1, 1})
  finishAction(text, buyer .. ' bought ' .. trade.count .. ' ' .. name)
end

-- Another seat's shares changed, or a seller bought: those sales are over
local function endSales(before, now)
  for seat = FIRST_SEAT, LAST_SEAT do
    local n, had = now.count[seat], before.count[seat]
    if n ~= had then
      for company, open in pairs(saleTracking.sales) do
        if seat ~= open.seller or n > had then saleTracking.sales[company] = nil end
      end
    end
  end
end

-- The last settled shares of a company, or nil
function saleState(company)
  return saleTracking ~= nil and saleTracking.baseline[company] or nil
end

function checkShareTrades()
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
      if now.key == t.seen[company] then
        t.stable[company] = t.stable[company] + 1
      else
        t.seen[company], t.stable[company] = now.key, 1
      end
      local before = t.baseline[company]
      local settled = t.stable[company] >= OWNER_STABLE_TICKS and now.total == 10
      if settled and before == nil then
        t.baseline[company] = now
      elseif settled and now.key ~= before.key and priceSettled(company) then
        t.baseline[company] = now
        endSales(before, now)
        local trades = {}
        if not draftRunning then trades = tradesBetween(company, before, now) end
        if trades == nil then
          warn('Several players moved ' .. gameEntities[company].name .. ' shares at once: pay those trades by hand')
        end
        for _, trade in ipairs(trades or {}) do
          if not isSeat(trade.from) and not isSeat(trade.to) then
            if currentRound > 1 then tradeOwnShares(company, trade, before) end
          elseif trade.to == STOCK_MARKET then
            sellShares(company, trade, before)
          elseif currentRound == 1 then
            buyShares(company, trade)
          end
        end
      end
    end
  end
end

----------------------------------------------------------------------------
-- 9i. Issue and redeem shares (rules 6.31, 6.32, 6.86)
--
-- In an OR a corporation issues shares (charter to Stock Market) at the price
-- one column left of its own, or redeems them (back to the charter) at the
-- price one column right. It may hold as many in the market as players hold.
-- Its price does not move.
-- After it paid out it only issues for a forced train: the price first moves
-- one column left for each share, and every share issued gets the price one
-- column below the last (6.86). Shares issued one by one are paid as if they
-- were issued together: the next one brings the difference.
-- The buttons move a card; a card dragged by hand is the same. The money
-- follows the card (section 9g).
----------------------------------------------------------------------------

-- What each corporation did in this OR: {{company, kind, start, count, paid}}.
-- start, count, paid: the forced issue so far. Saved.
issues = {}
shareMoving = false    -- a button just moved a card that has not landed yet
SHARE_MOVE_SECONDS = 2

local function issueOf(company)
  for _, item in ipairs(issues) do
    if item.company == company then return item end
  end
  return nil
end

-- Replaces what a corporation did (nil: nothing)
function setIssue(company, item)
  for i = #issues, 1, -1 do
    if issues[i].company == company then table.remove(issues, i) end
  end
  if item ~= nil then table.insert(issues, item) end
end

local function hasOperated(company)
  for _, other in ipairs(operated) do
    if other == company then return true end
  end
  return false
end

-- What count shares bring or cost: {amount, price, limit, forced, steps,
-- item, problem, tooltip}. state: the settled shares before the move.
function shareTerms(kind, company, count, state)
  local terms = {limit = 0, tooltip = ''}
  local place, done, treasury = sharePrices[company], issueOf(company), gameEntities[company].treasury
  if place == nil then terms.problem = 'no share price' return terms end
  if state == nil then terms.problem = 'shares are moving' return terms end
  local inMarket, byPlayers = state.count[STOCK_MARKET], 0
  for seat = FIRST_SEAT, LAST_SEAT do byPlayers = byPlayers + state.count[seat] end
  if kind == 'redeem' then
    terms.limit = inMarket
    terms.price = PRICE_TRACK[math.min(#PRICE_TRACK, place.column + 1)]
    terms.amount = count * terms.price
    terms.item = {company = company, kind = 'redeem'}
    terms.tooltip = 'Buys a share back from the Stock Market at one price higher (6.32)'
    if done ~= nil and done.kind == 'issue' then
      terms.problem = 'it issued in this OR'
    elseif hasOperated(company) then
      terms.problem = 'only before it runs'
    elseif inMarket < count then
      terms.problem = inMarket == 0 and 'none in the market' or 'only ' .. inMarket .. ' in the market'
    elseif treasury < terms.amount then
      terms.problem = 'costs ' .. money(terms.amount)
    end
    return terms
  end
  terms.limit = math.max(0, math.min(state.count[company], byPlayers - inMarket))
  terms.forced = hasOperated(company)
  if terms.forced then
    local start, before, paid = place.column, 0, 0
    if done ~= nil and done.start ~= nil then start, before, paid = done.start, done.count, done.paid end
    local total = before + count
    terms.price = PRICE_TRACK[math.max(1, start - total - 1)]
    terms.amount = total * terms.price - paid
    terms.item = {company = company, kind = 'issue', start = start, count = total, paid = total * terms.price}
    terms.tooltip = 'For a forced train purchase (6.86): the share price falls one column for each share, and all of them get the price below that'
  else
    terms.price = PRICE_TRACK[math.max(1, place.column - 1)]
    terms.amount = count * terms.price
    terms.item = {company = company, kind = 'issue'}
    terms.tooltip = 'Sells a share of the charter to the Stock Market at one price lower (6.31)'
  end
  if done ~= nil and done.kind == 'redeem' and not terms.forced then
    terms.problem = 'it redeemed in this OR'
  elseif state.count[company] < count then
    terms.problem = state.count[company] == 0 and 'no shares left' or 'only ' .. state.count[company] .. ' left'
  elseif terms.limit < count then
    terms.problem = terms.limit == 0 and 'the market is full' or 'only ' .. terms.limit .. ' more'
    terms.tooltip = 'The Stock Market may not hold more of its shares than the players do (6.31)'
  elseif terms.amount <= 0 then
    terms.problem = 'brings no money'
  end
  return terms
end

-- Cards went between the charter and the Stock Market: pays for them
function tradeOwnShares(company, trade, before)
  shareMoving = false
  local kind = trade.to == STOCK_MARKET and 'issue' or 'redeem'
  local name, shares = gameEntities[company].name, trade.count == 1 and '1 share' or trade.count .. ' shares'
  local terms = shareTerms(kind, company, trade.count, before)
  if terms.problem ~= nil then
    table.insert(tradeReturns, {company = company, from = trade.to, to = trade.from, count = trade.count})
    warn(name .. ' cannot ' .. kind .. ' ' .. shares .. ': ' .. terms.problem .. '. Put the shares back on ' .. holderName(trade.from))
    return
  end
  startAction()
  undoAction.trade = {company = company, from = trade.from, to = trade.to, count = trade.count}
  undoAction.issue = {company = company, before = issueOf(company)}
  setIssue(company, terms.item)
  local text
  if kind == 'issue' then
    transferFunds(terms.amount, company, BANK, nil, true)
    text = name .. ' issued ' .. shares .. ' for ' .. money(terms.amount)
    if terms.forced then text = text .. ', for a forced train' end
  else
    transferFunds(terms.amount, BANK, company, nil, true)
    text = name .. ' redeemed ' .. shares .. ' for ' .. money(terms.amount)
  end
  insertToLog(text)
  broadcastToAll(text, {1, 1, 1})
  if terms.forced and kind == 'issue' then
    shiftPrices({{company = company, steps = -trade.count, reason = 'one column left for each share issued (6.86)'}})
  end
  finishAction(text, name .. (kind == 'issue' and ' issued ' or ' redeemed ') .. trade.count)
end

function issuePressed(obj, playerColor) sharePressed('issue', playerColor) end
function redeemPressed(obj, playerColor) sharePressed('redeem', playerColor) end

function sharePressed(kind, playerColor)
  local company = selected
  if not requireGame(playerColor) or not isCompany(company) or currentRound == 1 then return end
  if shareMoving or not priceSettled(company) then
    warn('Wait for the last share and the price token to settle', playerColor)
    return
  end
  local terms = shareTerms(kind, company, 1, saleState(company))
  if terms.problem ~= nil then
    warn(gameEntities[company].name .. ' cannot ' .. kind .. ' a share: ' .. terms.problem, playerColor)
    return
  end
  shareMoving = true
  Wait.time(function() shareMoving = false end, SHARE_MOVE_SECONDS)
  if kind == 'issue' then moveShares(company, company, STOCK_MARKET, 1) else moveShares(company, STOCK_MARKET, company, 1) end
end

-- Spots for a company's shares on the Stock Market, from its centre
MARKET_SPOTS = {{-1.8, 3.5}, {-1.8, 0.9}, {-1.8, -1.7}, {-1.8, -4.3}, {1.8, 3.5}, {1.8, 0.9}, {1.8, -1.7}}

-- A card or deck of a holder with plain shares of the company, and how many
local function sharePile(company, holder)
  local cardName = gameEntities[company].name .. ' Share'
  local zone = getObjectFromGUID(gameEntities[holder].zone)
  if zone == nil then return nil end
  for _, object in ipairs(zone.getObjects()) do
    if object.held_by_color == nil then
      if object.type == 'Card' and object.getName() == cardName then return object, nil end
      if object.type == 'Deck' then
        for _, card in ipairs(object.getObjects()) do
          if card.name == cardName then return object, card.guid end
        end
      end
    end
  end
  return nil
end

-- Where the next share goes: on the company's pile, or on a free spot
local function shareSpot(company, holder)
  local pile = sharePile(company, holder)
  if pile ~= nil then
    local p = pile.getPosition()
    return {p.x, p.y + 1, p.z}
  end
  local board = getObjectFromGUID(gameEntities[holder].board).getPosition()
  if holder ~= STOCK_MARKET then return {board.x + CHARTER_SHARES[1], board.y + 1, board.z + CHARTER_SHARES[2]} end
  local objects = getObjectFromGUID(gameEntities[holder].zone).getObjects()
  for _, spot in ipairs(MARKET_SPOTS) do
    local x, z, free = board.x + spot[1], board.z + spot[2], true
    for _, object in ipairs(objects) do
      if object.type == 'Card' or object.type == 'Deck' then
        local p = object.getPosition()
        if math.abs(p.x - x) < 2 and math.abs(p.z - z) < 1.5 then free = false end
      end
    end
    if free then return {x, board.y + 1, z} end
  end
  return {board.x, board.y + 2, board.z}
end

CHARTER_SHARES = {2.3, -0.05}   -- the share deck on a charter, from its centre (layout.py)

-- Moves shares between the charter and the Stock Market, one after the other
function moveShares(company, from, to, count)
  local pile, guid = sharePile(company, from)
  if pile == nil then
    warn('Move ' .. sharesText(count, gameEntities[company].name) .. ' from ' .. holderName(from) .. ' to ' .. holderName(to) .. ' by hand')
    return
  end
  local spot = shareSpot(company, to)
  if pile.type == 'Deck' then
    pile.takeObject({guid = guid, position = spot, rotation = pile.getRotation(), smooth = true})
  else
    pile.setPositionSmooth(spot, false, false)
  end
  if count > 1 then Wait.time(function() moveShares(company, from, to, count - 1) end, 1) end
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
  if undoAction ~= nil then undoAction.marked = company end
  pushOperatingOrder()
  local waiting = waitingToOperate()
  local name = gameEntities[company].name
  remindPhasedOut(company)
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
-- 9j. Phases and trains (rules 6.82, 6.83, 9)
--
-- The first train of the next phase on a charter starts that phase, once the
-- trains of the phase before are sold out (6.81): with some left in their box
-- the Bank only warns. Global.lua moves the pieces (changePhase): the phase
-- marker, the privates (III), their markers (IV) and the phased out trains.
-- The Bank warns about the train limit, it never blocks.
----------------------------------------------------------------------------

PHASE_NAMES = {'I', 'II', 'III', 'IV'}
PHASE_TRAINS = {'2 Train', '3/5 or 4 Train', '4/6 or 5 Train', '6 or 7/8 Train'}   -- card names
PHASE_BOXES = {'193002', 'dad55e', '0fe74f', '78823b'}                              -- zones of the boxes on the map
TRAIN_LIMITS = {4, 4, 3, 2}
PHASE_EFFECTS = {
  [2] = 'Green tiles. Train limit 4',
  [3] = 'Brown tiles and the higher off-board values. Train limit 3. The private companies close. The 2 trains are phased out (turned sideways): they run once more',
  [4] = 'Gray tiles, and no more reserved token spots. Train limit 2. The private company markers and the 2 trains are removed. The 3/5 and 4 trains are phased out (turned sideways): they run once more',
}
-- The phase each train card belongs to. The independents' trains are 2 trains.
TRAIN_PHASES = {['Big 4 2-train'] = 1, ['Michigan Southern 2-train'] = 1}
for phase, name in ipairs(PHASE_TRAINS) do TRAIN_PHASES[name] = phase end

gamePhase = gamePhase or 1        -- saved
-- What the charters showed: trains[company] = {count per phase}
trainTracking = {trains = {}, seen = {}, stable = {}, over = {}}
soldOutWarned = false

function resetPhase()
  gamePhase = 1
  trainTracking = {trains = {}, seen = {}, stable = {}, over = {}}
  soldOutWarned = false
end

-- Trains that count for the limit, and the phased out ones
local function trainsOf(company)
  local trains = trainTracking.trains[company] or {0, 0, 0, 0}
  local running, phasedOut = 0, 0
  for phase, count in ipairs(trains) do
    if phase <= gamePhase - 2 then phasedOut = phasedOut + count else running = running + count end
  end
  return running, phasedOut
end

local function trainsInBox(phase)
  local count = 0
  forEachCardIn(PHASE_BOXES[phase], function(cardName)
    if TRAIN_PHASES[cardName] == phase then count = count + 1 end
  end)
  return count
end

-- Every refresh: did a train of a later phase stay on a charter?
function checkPhase()
  local t = trainTracking
  local latest, buyer = 0, nil
  for company = FIRST_COMPANY, LAST_COMPANY do
    local trains = {0, 0, 0, 0}
    forEachCardName(company, function(cardName)
      local phase = TRAIN_PHASES[cardName]
      if phase ~= nil then trains[phase] = trains[phase] + 1 end
    end)
    local key = table.concat(trains, ' ')
    t.stable[company] = key == t.seen[company] and t.stable[company] + 1 or 1
    t.seen[company] = key
    if t.stable[company] >= OWNER_STABLE_TICKS then t.trains[company] = trains end
    for phase, count in ipairs(t.trains[company] or {}) do
      if count > 0 and phase > latest then latest, buyer = phase, company end
    end
  end
  if latest <= gamePhase then soldOutWarned = false end
  while latest > gamePhase do
    local left = trainsInBox(gamePhase)
    if left > 0 then
      if not soldOutWarned then
        soldOutWarned = true
        warn(gameEntities[buyer].name .. ' has a phase ' .. PHASE_NAMES[latest] .. ' train, but ' .. left .. ' of phase ' ..
          PHASE_NAMES[gamePhase] .. ' must be sold first (6.81). The phase does not change')
      end
      break
    end
    startPhase(gamePhase + 1, buyer)
  end
  checkTrainLimits()
  checkLastTrain()
end

function startPhase(phase, buyer)
  gamePhase = phase
  insertToLog('Phase ' .. PHASE_NAMES[phase] .. ' begins: ' .. gameEntities[buyer].name .. ' has the first train')
  broadcastToAll('Phase ' .. PHASE_NAMES[phase] .. ' begins. ' .. PHASE_EFFECTS[phase], GOLD)
  local change = {phase = phase, closed = {}, keepMail = false}
  if phase == 3 then
    clearUndo()
    for company = FIRST_COMPANY, LAST_COMPANY do
      if zoneCardNames[company] ~= nil and zoneCardNames[company]['Mail Contract'] then
        change.keepMail = true
        broadcastToAll('The Mail Contract stays with ' .. gameEntities[company].name, {1, 1, 1})
      end
    end
    change.closed = closeIndependents()
  end
  Global.call('changePhase', change)
end

-- Says once when a corporation goes over the train limit (6.83)
function checkTrainLimits()
  for company = FIRST_COMPANY, LAST_COMPANY do
    local running = trainsOf(company)
    local over = running - TRAIN_LIMITS[gamePhase]
    if over > 0 and trainTracking.over[company] ~= over then
      warn(gameEntities[company].name .. ' has ' .. running .. ' trains, and the limit is ' .. TRAIN_LIMITS[gamePhase] ..
        ': it turns in ' .. over .. ' for no money (6.83)')
    end
    trainTracking.over[company] = over > 0 and over or nil
  end
end

-- Rule 6.69: after it ran, a corporation loses its phased out trains
function remindPhasedOut(company)
  if not isCompany(company) then return end
  local _, phasedOut = trainsOf(company)
  if phasedOut == 0 then return end
  broadcastToAll(gameEntities[company].name .. ' ran: remove its ' .. (phasedOut == 1 and 'phased out train' or phasedOut .. ' phased out trains') .. ' (6.69)', {1, 1, 1})
end

----------------------------------------------------------------------------
-- 9k. Game end (rules 10.1, 10.3, 10.4; 2 player variant)
--
-- When the bank runs out, the $500s set aside at setup go in, and the game
-- ends after the last OR of this set of rounds. With 2 players the last phase
-- IV train also ends it, one set later. The round button then says END THE
-- GAME: it only counts the scores, so it can be pressed again after a late
-- correction. A game that ends by bankruptcy (10.2) is not noticed.
----------------------------------------------------------------------------

ALL_MONEY = 12000          -- in the box; what is not in the bank is set aside (2.2)
LAST_TRAINS_2_PLAYERS = 4  -- phase IV trains in the 2 player variant
bankBroken = false         -- saved
endSet = nil               -- the game ends after OR <endSet>.2; saved

-- List prices, without the debt of the independents (6.91). They only count
-- when the game ends before phase III. A test checks them against Global.lua.
PRIVATE_PRICES = {
  ['Little Miami'] = 40, ['Boomtown'] = 40, ['Lake Shore Line'] = 40, ['Michigan Central'] = 40, ['Ohio & Indiana'] = 40,
  ['Steamboat Company'] = 40, ['Meat Packing Company'] = 60, ['Tunnel Blasting Company'] = 60,
  ['Chicago and Western Indiana'] = 60, ['Mail Contract'] = 80, ['Big 4'] = 40, ['Michigan Southern'] = 60,
}

function isLastRound()
  return gameStarted and endSet ~= nil and currentRound == 3 and roundSet >= endSet
end

-- The end can only come sooner
local function setGameEnd(set)
  if endSet == nil or set < endSet then endSet = set end
  pushRoundButton()
end

function breakBank()
  local added = ALL_MONEY - (startingTreasuries.bank[currentPlayerCount()] or ALL_MONEY)
  if undoAction ~= nil then undoAction.broke = {added = added, endSet = endSet} end
  bankBroken = true
  gameEntities[BANK].treasury = gameEntities[BANK].treasury + added
  setGameEnd(roundSet)
  updateTreasuryLabels()
  local text = 'The bank ran out of money'
  insertToLog(text .. ': $' .. added .. ' set aside goes in. The game ends after ' .. roundName(3, endSet))
  broadcastToAll(text .. '! The $' .. added .. ' set aside at setup goes in. The game ends after ' .. roundName(3, endSet) .. ' (10.1)', {1, 0.2, 0.2})
end

-- 2 player variant: the last phase IV train was bought
function checkLastTrain()
  if gamePlayers ~= 2 or endSet ~= nil then return end
  local count = 0
  for company = FIRST_COMPANY, LAST_COMPANY do
    count = count + (trainTracking.trains[company] or {0, 0, 0, 0})[4]
  end
  if count < LAST_TRAINS_2_PLAYERS then return end
  setGameEnd(roundSet + 1)
  local text = 'The last phase IV train is bought: the game ends after ' .. roundName(3, endSet)
  insertToLog(text)
  broadcastToAll(text .. ', or sooner if the bank runs out (2 player variant)', {1, 0.2, 0.2})
end

-- Rule 10.3, best first: {{seat, name, cash, shares, privates, total, winner}, ...}
function finalScores()
  local scores = {}
  for seat = FIRST_SEAT, currentPlayerCount() do
    local counts, names = scanZone(seat)
    local score = {seat = seat, name = gameEntities[seat].name, cash = gameEntities[seat].treasury, shares = 0, privates = 0}
    for company = FIRST_COMPANY, LAST_COMPANY do
      score.shares = score.shares + counts[company] * (sharePrice(company) or 0)
    end
    if gamePhase < 3 then
      for name, price in pairs(PRIVATE_PRICES) do
        if names[name] then score.privates = score.privates + price end
      end
    end
    score.total = score.cash + score.shares + score.privates
    table.insert(scores, score)
  end
  table.sort(scores, function(a, b)
    if a.total ~= b.total then return a.total > b.total end
    return a.seat < b.seat
  end)
  for _, score in ipairs(scores) do score.winner = score.total == scores[1].total end
  return scores
end

function endGame(playerColor)
  for company = FIRST_COMPANY, LAST_COMPANY do   -- a token in a hand has no price for now
    if not priceSettled(company) then
      warn('Wait for the price tokens to settle', playerColor)
      return
    end
  end
  local scores = finalScores()
  local winners = {}
  for _, score in ipairs(scores) do
    if score.winner then table.insert(winners, score.name) end
  end
  for i = #scores, 1, -1 do   -- the log shows the newest line first
    local score = scores[i]
    insertToLog(i .. '. ' .. score.name .. ' ' .. money(score.total) .. ': cash ' .. money(score.cash) .. ', shares ' .. money(score.shares) ..
      (score.privates > 0 and ', privates ' .. money(score.privates) or ''))
  end
  local text = table.concat(winners, ' and ') .. (#winners > 1 and ' win' or ' wins') .. ' with ' .. money(scores[1].total)
  insertToLog('End of the game. ' .. text)
  broadcastToAll('End of the game. ' .. text .. '!', GOLD)
  Global.call('showScores', {scores = scores})
end

----------------------------------------------------------------------------
-- 10. New game
----------------------------------------------------------------------------

pendingPlayerCount = nil   -- waiting for YES or NO on a new game
choosingPlayers = false    -- NEW GAME was clicked: waiting for the number of players

-- NEW GAME: shows the numbers of players. A second button cancels.
function buttonPressNewGame()
  if not gameStarted then return end
  choosingPlayers = true
  showNewGameArea()
end

-- Asks for confirmation before resetting the game
function askNewGame(playerCount)
  if not gameStarted then
    -- Nothing to lose yet: set up the game right away
    newGame(playerCount)
    return
  end
  pendingPlayerCount = playerCount
  showNewGameArea()
end

function confirmNewGame()
  local playerCount = pendingPlayerCount
  if playerCount ~= nil then newGame(playerCount) end
end

-- NO, and CANCEL while choosing the number of players
function cancelNewGame()
  pendingPlayerCount, choosingPlayers = nil, false
  showNewGameArea()
end

-- Draws the bottom of the board:
--   before a game: the number of players and the automatic setup switches
--   during a game: PRIVATE INCOME, UNDO and NEW GAME
--   after NEW GAME: the number of players, then YES / NO
function showNewGameArea()
  local asking = pendingPlayerCount ~= nil
  local choosing = not asking and (choosingPlayers or not gameStarted)
  local function show(name, visible, label, changes)
    changes = changes or {}
    changes.label = visible and label or ''
    changes.width = visible and (changes.width or 1000) or 0
    changes.height = visible and (changes.height or 400) or 0
    editBankButton(name, changes)
  end
  local playing = gameStarted and not asking and not choosing
  incomeConfirming = false
  show('privateIncomeButton', playing, 'PRIVATE INCOME', {width = 1700, height = 430, color = TAN, font_color = INK})
  show('newGameButton', playing, 'NEW GAME', {width = 1224, height = 430})
  undoConfirming = nil
  showUndoButton()

  for playerCount = 2, 5 do
    local i = playerCount - 2
    show('buttonPressNewGame' .. playerCount, choosing, playerCount .. ' Players', gameStarted
      and {width = 895, position = {-1.13 + 0.565 * i, 0.1, FOOTER_LOW_Z}} or {width = 1135, position = {-1.06 + 0.7067 * i, 0.1, FOOTER_LOW_Z}})
  end
  show('confirmNewGameYes', asking, 'YES', {width = 2240})
  if asking then
    show('confirmNewGameNo', true, 'NO', {width = 2240, position = {0.7, 0.1, FOOTER_LOW_Z}})
  else
    show('confirmNewGameNo', choosing and gameStarted, 'CANCEL', {width = 895, position = {1.13, 0.1, FOOTER_LOW_Z}})
  end

  -- The automatic setup switches are only there before the game starts.
  -- Without the automatic setup there is no draft deck to draft from.
  local setup = not gameStarted
  show('autoSetupButton', setup, 'Auto setup: ' .. (autoSetup and 'ON' or 'OFF'), {width = 1135, height = 260})
  show('autoDraftButton', setup and autoSetup, 'Auto draft: ' .. (autoDraft and 'ON' or 'OFF'), {width = 1135, height = 260})

  local text, x = '', 0
  if asking then
    text = 'New ' .. pendingPlayerCount .. ' player game? Money and log reset, the table stays'
  elseif gameStarted then
    if choosing then text = 'New game: how many players?' end
  elseif autoSetup then
    text, x = 'Number of players', -0.85
  else
    text, x = 'Select the number of players', -0.5
  end
  editBankButton('newGameLabel', {label = text, position = {x, 0.1, FOOTER_TOP_Z}})
end

function toggleAutoDraft()
  if gameStarted or not autoSetup then return end
  autoDraft = not autoDraft
  showNewGameArea()
  broadcastToAll(autoDraft and 'Automatic draft ON: the private draft runs by itself after the setup'
    or 'Automatic draft OFF: draft the privates by hand', {1, 1, 1})
end

function toggleAutoSetup()
  if gameStarted then return end
  autoSetup = not autoSetup
  showNewGameArea()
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
      editBankButton('entityButton' .. entity, {label = gameEntities[entity].name})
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
  pendingPlayerCount, choosingPlayers = nil, false
  showNewGameArea()
  gameLog = {}
  insertToLog('Starting new ' .. playerCount .. ' players game')
  for entity = FIRST_SEAT, BANK do
    gameEntities[entity].treasury = 0
  end
  bankBroken, endSet = false, nil
  gameEntities[BANK].treasury = startingTreasuries.bank[playerCount]
  insertToLog('Bank size set to $' .. startingTreasuries.bank[playerCount])
  for seat = FIRST_SEAT, playerCount do
    transferFunds(startingTreasuries.players[playerCount], seat, BANK)
  end
  resetIndependents()
  resetPhase()
  pushIndependentStatus()
  incomePaid = false
  currentRound, roundSet = 1, 1
  roundConfirming = false
  operated = {}
  orderAnnounceTicks = nil
  saleTracking = nil
  -- Certificates still on the seats from the game before: not a launch
  launched, launchedUnknown = {}, false
  tradeReturns, issues = {}, {}
  for company = FIRST_COMPANY, LAST_COMPANY do
    if presidentSeat(company) ~= nil then launched[company] = true end
  end
  clearUndo()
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
