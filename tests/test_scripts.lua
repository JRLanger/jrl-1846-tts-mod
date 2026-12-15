-- Tests the mod scripts outside Tabletop Simulator, with a small fake of the TTS API.
-- Run from the Mod folder:  lua tests/test_scripts.lua

local SCRIPTS = 'scripts/'
local failures, passed = 0, 0

local function check(condition, message)
  if condition then
    passed = passed + 1
  else
    failures = failures + 1
    print('FAIL: ' .. message)
  end
end

----------------------------------------------------------------------------
-- Fake TTS objects
----------------------------------------------------------------------------

local function vec(x, y, z) return {x = x, y = y, z = z} end

-- An object with buttons; editButton finds the button by its index, like TTS
local function newScriptObject()
  local obj = {buttons = {}, inputs = {}, calls = {}}
  function obj.createButton(p)
    local copy = {}
    for k, v in pairs(p) do copy[k] = v end
    copy.createdAs = #obj.buttons
    table.insert(obj.buttons, copy)
  end
  function obj.editButton(p)
    local button = obj.buttons[p.index + 1]
    assert(button ~= nil, 'editButton with unknown index ' .. tostring(p.index))
    for k, v in pairs(p) do button[k] = v end
  end
  function obj.createInput(p) table.insert(obj.inputs, p) end
  function obj.removeInput(i) table.remove(obj.inputs, i + 1) end
  return obj
end

-- Loads a script in its own environment, like one TTS object
local function loadScript(file, replacements, world)
  local f = assert(io.open(SCRIPTS .. file))
  local text = f:read('a')
  f:close()
  for k, v in pairs(replacements or {}) do text = text:gsub(k, v) end
  local obj = newScriptObject()
  local env = setmetatable({self = obj}, {__index = world})
  env._G = env -- each TTS object script has its own globals
  obj.env = env
  function obj.call(name, parameters)
    table.insert(obj.calls, name)
    return env[name](parameters)
  end
  assert(load(text, file, 't', env))()
  return obj, env
end

local function newWorld()
  local world = setmetatable({}, {__index = _G})
  world.objects = {}
  world.messages = {}
  world.timers = {}
  world.getObjectFromGUID = function(guid) return world.objects[guid] end
  world.allObjects = {}
  world.getAllObjects = function() return world.allObjects end
  world.print = function(m) table.insert(world.messages, m) end
  world.printToAll = function(m) table.insert(world.messages, m) end
  world.broadcastToAll = function(m) table.insert(world.messages, m) end
  world.broadcastToColor = function(m, color) table.insert(world.messages, color .. ': ' .. m) end
  world.JSON = {encode = function(t) return t end, decode = function(t) return t end}
  -- Global.lua, as the Bank sees it: records the setup calls
  world.setupCalls = {}
  world.Global = {call = function(name, parameters)
    table.insert(world.setupCalls, {name = name, playerCount = parameters[1], autoDraft = parameters[2]})
    return nil
  end}
  world.Wait = {
    frames = function(fn) fn() end,
    time = function(fn, seconds, repetitions) table.insert(world.timers, fn) end,
  }
  return world
end

local function newZone(world, guid)
  local zone = {cards = {}, position = vec(0, 0, 0), rotation = vec(0, 0, 0), moves = 0}
  function zone.getObjects() return zone.cards end
  function zone.getPosition() return zone.position end
  function zone.getRotation() return zone.rotation end
  function zone.setPosition(p) zone.position = p; zone.moves = zone.moves + 1 end
  function zone.setRotation(r) zone.rotation = r end
  world.objects[guid] = zone
  return zone
end

local function card(name)
  return {type = 'Card', getName = function() return name end}
end

local function deck(names)
  local contents = {}
  for _, n in ipairs(names) do table.insert(contents, {name = n}) end
  return {type = 'Deck', getObjects = function() return contents end}
end

-- Builds the table: bank, 5 seats, 7 companies, 2 privates, stock market, zones
local function setupTable(playerCount)
  local world = newWorld()
  local seatGuids = {'dbf0d5', '1bcbb3', '78805b', '3f5103', '28fb48'}
  local seatZones = {'1bcaf0', '90cb08', '91956e', 'fd9fc1', 'f282f1'}
  local companyGuids = {'69f0bf', '5c9deb', '755642', 'e229e0', '12f343', 'ae2232', '8da37d'}
  local companyZones = {'ac5e99', '15e5d5', '3168d5', 'b1cba2', 'a0f3db', '2216e5', '80566d'}
  local t = {world = world, seats = {}, companies = {}, zones = {}, privates = {}}

  local function place(obj, guid, x)
    obj.position = vec(x, 1, 0)
    obj.getPosition = function() return obj.position end
    obj.getRotation = function() return vec(0, 180, 0) end
    world.objects[guid] = obj
  end

  for i, guid in ipairs(seatGuids) do
    local seat = loadScript('Seat.lua', {['{{N}}'] = tostring(i)}, world)
    seat.env.onLoad('')
    place(seat, guid, i)
    t.seats[i] = seat
    t.zones[i] = newZone(world, seatZones[i])
  end
  for i, guid in ipairs(companyGuids) do
    local company = loadScript('Company.lua', nil, world)
    company.env.onLoad()
    place(company, guid, 10 + i)
    t.companies[5 + i] = company
    t.zones[5 + i] = newZone(world, companyZones[i])
  end
  for entity, info in pairs({[13] = {'231f80', 'Big 4'}, [14] = {'36b3f7', 'Michigan Southern'}}) do
    local private = loadScript('Private.lua', {['{{NAME}}'] = info[2]}, world)
    private.env.onLoad()
    place(private, info[1], 30)
    t.privates[entity] = private
  end
  t.market = loadScript('StockMarket.lua', nil, world)
  t.market.env.onLoad()
  place(t.market, '98515e', 40)
  t.zones[16] = newZone(world, 'dd4497')

  t.map = loadScript('Map.lua', nil, world)
  t.map.getScale = function() return vec(16.518, 1, 16.518) end
  t.map.env.onLoad()
  world.objects['054fbf'] = t.map

  t.bank, t.env = loadScript('Bank.lua', nil, world)
  world.objects['b539bd'] = t.bank
  t.env.onLoad('')
  -- A new table is not set up; most tests use a 2 player game.
  if playerCount ~= 0 then t.env.newGame(playerCount or 2) end
  return t
end

local function treasury(t, entity) return t.env.gameEntities[entity].treasury end
local function label(obj, name) return obj.buttons[obj.env.buttonParameters[name].index + 1].label end
local function type(t, digits) for d in digits:gmatch('%d') do t.env['keypadButtonPress' .. d]() end end
local function button(obj, name) return obj.buttons[obj.env.buttonParameters[name].index + 1] end
-- A label as read, without the bold codes
local function plain(obj, name) return (label(obj, name):gsub('%[/?b%]', '')) end
-- The log page as read: no color codes, no padding line
local function logText(t)
  return (label(t.bank, 'gameLogLabel'):gsub('%[[%x-]+%]', ''):gsub(t.env.NBSP, ''))
end
local function lastMessage(t) return t.world.messages[#t.world.messages] end

local function transfer(t, from, to, digits)
  t.env.resetOperations()
  type(t, digits)
  if from == 15 then
    t.env['entityButtonPress' .. to](); t.env.getsFromBank(nil, 'Red')
  elseif to == 15 then
    t.env['entityButtonPress' .. from](); t.env.paysBank(nil, 'Red')
  else
    t.env['entityButtonPress' .. from](); t.env.paysAnother(nil, 'Red')
    t.env['entityButtonPress' .. to](nil, 'Red')
  end
end
local function pays(t, entity, digits, kind)
  t.env.resetOperations()
  t.env['entityButtonPress' .. entity]()
  type(t, digits)
  t.env[kind](nil, 'Red')
end

local function contains_(list, item)
  for _, v in ipairs(list) do if v == item then return true end end
  return false
end
local TRAIN_CARDS = {'2 Train', '3/5 or 4 Train', '4/6 or 5 Train', '6 or 7/8 Train'}
-- PR buys the first train of the phase (the boxes before it are empty)
local function toPhase(t, phase)
  table.insert(t.zones[12].cards, card(TRAIN_CARDS[phase]))
  for _ = 1, 3 do t.env.refresh() end
end

----------------------------------------------------------------------------
-- Tests
----------------------------------------------------------------------------

do -- buttons are created in index order, so editButton hits the right button
  local t = setupTable()
  for i, button in ipairs(t.bank.buttons) do
    check(button.index == button.createdAs, 'bank button ' .. tostring(button.label) .. ' created at ' .. button.createdAs .. ' but index ' .. button.index)
  end
  check(#t.bank.buttons == 73, 'bank has 73 buttons, got ' .. #t.bank.buttons)
end

do -- a new table (no saved Bank state) waits for the number of players
  local t = setupTable(0)
  check(t.env.gameStarted == false, 'game not started')
  for entity = 1, 15 do
    check(treasury(t, entity) == 0, 'entity ' .. entity .. ' has $0 before setup, got ' .. treasury(t, entity))
  end
  check(#t.env.gameLog == 0, 'log is empty before setup')
  check(lastMessage(t):find('Select the number of players') ~= nil, 'asks for the number of players, got ' .. tostring(lastMessage(t)))
  check(label(t.bank, 'newGameLabel'):find('Number of players') ~= nil, 'bank label asks for the number of players')
  for _, name in ipairs({'entityButton6', 'paysBankButton', 'b5', 'bclear', 'payFullButton', 'privateIncomeButton', 'operationValueLabel'}) do
    check(button(t.bank, name).width == 0 and button(t.bank, name).height == 0, name .. ' has no size before setup')
    check(button(t.bank, name).font_color[1] == t.env.DISABLED_GREY[1], name .. ' has grey text before setup')
  end
  check(button(t.bank, 'entityButton6').label == 'B&O', 'disabled buttons keep their text')
  check(button(t.bank, 'buttonPressNewGame5').width == 1135, 'player count buttons work before setup')
  check(t.env.buttonParameters.paysBankButton.width == 1030, 'the real button size is kept')
  transfer(t, 15, 1, '100')
  check(treasury(t, 1) == 0, 'no transfer before setup')
  check(lastMessage(t):find('Select the number of players') ~= nil, 'transfer before setup warns')
  t.zones[12].cards = {card('4/6 or 5 Train')}
  for _ = 1, 3 do t.env.refresh() end
  check(t.env.gamePhase == 1, 'no phase change before setup')
  t.zones[12].cards = {}
  local saved = t.env.onSave()
  check(saved.gameStarted == false, 'save keeps the not started state')

  -- picking 5 players sets up the game at once, with no YES/NO step
  t.env.buttonPressNewGame5()
  check(t.env.gameStarted == true, 'game started')
  for seat = 1, 5 do
    check(treasury(t, seat) == 400, 'seat ' .. seat .. ' starts with $400, got ' .. treasury(t, seat))
  end
  check(treasury(t, 15) == 7000, 'bank has $9000 - 5 x $400 = $7000, got ' .. treasury(t, 15))
  check(t.env.gameLog[#t.env.gameLog]:find('Starting new 5 players game') ~= nil, 'log starts with the 5 player game')
  check(#t.env.gameLog == 7, 'log has 7 lines, got ' .. #t.env.gameLog)
  check(plain(t.seats[5], 'moneyLabel') == '$400', 'seat 5 board shows $400')
  check(label(t.bank, 'newGameLabel') == '' and label(t.bank, 'newGameButton') == 'NEW GAME', 'only a NEW GAME button during a game')
  check(button(t.bank, 'entityButton6').width == 640 and button(t.bank, 'paysBankButton').width == 1030, 'buttons back to their size')
  check(button(t.bank, 'entityButton6').font_color == t.env.WHITE, 'B&O button text back to white')
  check(button(t.bank, 'b5').font_color == t.env.INK, 'keypad text back to black')
  for _, private in pairs(t.privates) do check(#private.buttons == 4, 'no PHASE III button on the independents') end

  -- once started, a new game asks YES/NO again
  t.env.buttonPressNewGame3()
  check(t.env.pendingPlayerCount == 3 and treasury(t, 15) == 7000, 'started game asks before resetting')
  t.env.cancelNewGame()
end

do -- a save from before v0.21 (no gameStarted field) has a game going
  local t = setupTable()
  local saved = t.env.onSave()
  saved.gameStarted = nil
  t.env.gameStarted = false
  t.env.onLoad(saved)
  check(t.env.gameStarted == true, 'old save loads as started')
end

do -- B&O and C&O: shares counted by the new names; an old save with BO/CO keeps its money
  local t = setupTable()
  table.insert(t.zones[1].cards, card('B&O President Share'))
  table.insert(t.zones[1].cards, deck({'B&O Share', 'C&O Share'}))
  check(t.env.countSharesNow(1, 6) == 3, 'seat 1 has 3 B&O shares, got ' .. t.env.countSharesNow(1, 6))
  check(t.env.countSharesNow(1, 7) == 1, 'seat 1 has 1 C&O share, got ' .. t.env.countSharesNow(1, 7))

  local legacy = {gameStarted = true, gameLog = {}, gameEntities = {}}
  for entity = 1, 16 do
    legacy.gameEntities[entity] = {name = t.env.gameEntities[entity].name, treasury = entity * 10}
  end
  legacy.gameEntities[6].name, legacy.gameEntities[7].name = 'BO', 'CO'
  t.env.onLoad(legacy)
  check(t.env.gameEntities[6].name == 'B&O' and t.env.gameEntities[7].name == 'C&O', 'old save gets the new names')
  check(t.env.gameEntities[6].treasury == 60 and t.env.gameEntities[15].treasury == 150, 'old save keeps its money')
  check(t.env.gameEntities[6].zone == 'ac5e99', 'zones come from the script')
end

do -- a 2 player game
  local t = setupTable()
  check(treasury(t, 1) == 600 and treasury(t, 2) == 600, 'seats 1 and 2 start with $600')
  check(treasury(t, 15) == 5800, 'bank has $5800 after paying players, got ' .. treasury(t, 15))
  check(#t.env.gameLog == 4, 'log has 4 lines')
  check(plain(t.seats[1], 'moneyLabel') == '$600', 'seat 1 board shows $600')
  check(plain(t.seats[3], 'seatLabel') == 'Seat 3', 'seat 3 without saved data is named Seat 3')
end

do -- seat board title: the seated player's name, set by Global.lua; no typing
  local t = setupTable()
  local seat = t.seats[3]
  check(#seat.buttons == 4, 'seat board has a header and 3 labels (no name button), got ' .. #seat.buttons)
  check(seat.env.changeName == nil and seat.env.input_func == nil, 'no click-to-type name')
  seat.env.setPlayerName({'Ana'})
  check(plain(seat, 'seatLabel') == 'Seat 3  Ana', 'title shows the player, got ' .. plain(seat, 'seatLabel'))
  seat.env.setPlayerName({'A very long Steam nickname'})
  local long = plain(seat, 'seatLabel')
  check(long == 'Seat 3  A very long…', 'long names are cut to 13 characters, got ' .. long)
  seat.env.setPlayerName({})
  check(plain(seat, 'seatLabel') == 'Seat 3', 'empty seat shows only Seat 3')
  check(seat.env.onSave == nil, 'nothing saved: the name comes back from the seated players')
  -- The title starts at the header's left edge, whatever its length
  for _, name in ipairs({'', 'Ana', 'A very long Steam nickname'}) do
    seat.env.setPlayerName({name})
    local characters = #plain(seat, 'seatLabel')
    local left = button(seat, 'seatLabel').position[1] - characters * seat.env.TITLE_CHAR_WIDTH / 2
    check(math.abs(left - seat.env.TITLE_LEFT) < 1e-9, 'the title starts at the left edge with the name "' .. name .. '"')
  end
end

do -- a company board shows its treasury
  local t = setupTable()
  t.companies[12].env.updateTreasury({290})
  check(plain(t.companies[12], 'treasuryLabel'):find('$290', 1, true) == 1, 'PR board shows $290, got ' .. plain(t.companies[12], 'treasuryLabel'))
end

do -- the boards' labels sit at their index, above their header band
  local t = setupTable()
  for _, board in ipairs({t.seats[1], t.privates[13], t.companies[12], t.market}) do
    for i, b in ipairs(board.buttons) do check(b.index == b.createdAs, 'board button ' .. i .. ' at its index') end
  end
  for _, board in ipairs({t.seats[1], t.privates[13]}) do
    local header = button(board, 'header')
    check(header.color == board.env.INK and header.hover_color == header.color and header.press_color == header.color, 'the header band looks flat')
    for _, name in ipairs({board == t.seats[1] and 'seatLabel' or 'nameLabel', 'moneyLabel'}) do
      local b = button(board, name)
      check(b.position[2] > header.position[2] and b.font_color == board.env.WHITE, name .. ' is white, above the band')
    end
  end
end

do -- $0 and leading zeros
  local t = setupTable()
  local logSize = #t.env.gameLog
  transfer(t, 1, 2, '0')
  check(#t.env.gameLog == logSize, '$0 is not transferred')
  check(lastMessage(t):find('greater than') ~= nil, '$0 shows a warning')
  t.env.resetOperations()
  type(t, '0050')
  check(label(t.bank, 'operationValueLabel') == '$50', 'leading zeros are ignored, got ' .. label(t.bank, 'operationValueLabel'))
  type(t, '12345')
  check(label(t.bank, 'operationValueLabel') == '$50123', 'value is capped at 5 digits')
end

do -- delete key
  local t = setupTable()
  type(t, '123')
  t.env.keypadBackspace()
  check(label(t.bank, 'operationValueLabel') == '$12', 'DEL removes the last digit')
  t.env.keypadBackspace(); t.env.keypadBackspace(); t.env.keypadBackspace()
  check(label(t.bank, 'operationValueLabel') == '$', 'DEL stops at $')
end

do -- normal transfer, and no negative treasury for players
  local t = setupTable()
  transfer(t, 1, 2, '100')
  check(treasury(t, 1) == 500 and treasury(t, 2) == 700, 'seat 1 pays seat 2 $100')
  check(t.env.gameLog[1]:find('Transferred %$100 from Seat 1 to Seat 2') ~= nil, 'log line: ' .. t.env.gameLog[1])
  transfer(t, 1, 2, '501')
  check(treasury(t, 1) == 500, 'seat 1 cannot pay more than it has')
  check(lastMessage(t):find('^Red: Seat 1 only has %$500') ~= nil, 'warning goes to the player: ' .. lastMessage(t))
end

do -- the bank can break
  local t = setupTable()
  transfer(t, 15, 3, '6000')
  check(treasury(t, 15) == 4800, 'the $5000 set aside (2 players) goes in, got ' .. treasury(t, 15))
  check(t.env.gameLog[1] == '6 - The bank ran out of money: $5000 set aside goes in. The game ends after OR 1.2', 'bank broken is logged: ' .. t.env.gameLog[1])
  check(t.env.gameLog[2]:find('Transferred', 1, true) ~= nil, 'after the payment')
end

do -- share counting, labels pushed only on change, zones follow boards
  local t = setupTable()
  table.insert(t.zones[1].cards, card('PR President Share'))
  table.insert(t.zones[1].cards, deck({'PR Share', 'PR Share', 'NY Share'}))
  table.insert(t.zones[12].cards, card('PR Share'))
  table.insert(t.zones[16].cards, card('ER Share'))
  t.world.timers[1]()
  check(t.env.countShares({1, 12}) == 4, 'seat 1 has 4 PR shares')
  check(label(t.seats[1], 'sharesLabel') == 'Certificates 4/19\n1 NY share\n4 PR shares\n', 'seat label: ' .. label(t.seats[1], 'sharesLabel'))
  check(plain(t.companies[12], 'treasuryLabel'):find('^%$%d+   1 share$') ~= nil, 'PR board shows its own share, singular')
  check(label(t.market, 'sharesLabel') == '1 ER share\n', 'market label, singular')
  local calls = #t.seats[1].calls
  local moves = t.zones[1].moves
  t.world.timers[1]()
  check(#t.seats[1].calls == calls, 'no new label push when nothing changed')
  check(t.zones[1].moves == moves, 'zone is not moved when the board did not move')
  t.seats[1].position = vec(5, 1, 5)
  t.world.timers[1]()
  check(t.zones[1].moves == moves + 1, 'zone follows a moved board')
  table.insert(t.zones[12].cards, card('PR Share'))
  t.world.timers[1]()
  check(plain(t.companies[12], 'treasuryLabel'):find('^%$%d+   2 shares$') ~= nil, 'PR board plural')
end

do -- payouts: select, type, pay; the buttons show the result
  local t = setupTable()
  table.insert(t.zones[1].cards, card('NY President Share'))      -- seat 1: 2 NY
  t.env.launched[11] = true
  table.insert(t.zones[2].cards, card('NY Share'))                -- seat 2: 1 NY
  table.insert(t.zones[11].cards, deck({'NY Share', 'NY Share'})) -- NY owns 2
  t.world.timers[1]()
  local full, half, hold = button(t.bank, 'payFullButton'), button(t.bank, 'payHalfButton'), button(t.bank, 'WithholdButton')
  local frame = button(t.bank, 'selectionFrame')
  check(label(t.bank, 'selectedLabel') == 'Click a seat or a company' and frame.width == 0, 'nothing selected, no frame')
  check(full.label == '[b]PAY FULL[/b]\nSelect a company first' and full.color == t.env.PALE, 'pale and says why: ' .. full.label)
  t.env.entityButtonPress11()
  local ny = button(t.bank, 'entityButton11')
  check(t.env.selected == 11 and label(t.bank, 'selectedLabel') == '[b]NY[/b]   $0', 'one click selects NY, got ' .. label(t.bank, 'selectedLabel'))
  check(frame.width > ny.width and frame.height > ny.height and frame.color == t.env.GOLD, 'a gold frame, larger than the button')
  check(frame.position[1] == ny.position[1] and frame.position[3] == ny.position[3] and frame.position[2] < ny.position[2], 'right under NY')
  check(full.label == '[b]PAY FULL[/b]\nType the run value first', 'then asks for the run: ' .. full.label)
  check(hold.label:find('0 when it ran nothing', 1, true) ~= nil, 'WITHHOLD takes a 0: ' .. hold.label)
  type(t, '150')
  check(full.label == '[b]PAY FULL[/b]\n$15 a share' and full.color == t.env.TAN, 'full result: ' .. full.label)
  check(half.label == '[b]PAY HALF[/b]\n$8 a share, keeps $70', 'half result: ' .. half.label)
  check(hold.label == '[b]WITHHOLD[/b]\nkeeps $150', 'withhold result: ' .. hold.label)
  check(full.tooltip == 'Seat 1 $30\nSeat 2 $15\nNY $30', 'full tooltip says who gets what: ' .. full.tooltip)
  check(half.tooltip == 'Seat 1 $16\nSeat 2 $8\nNY $86', 'half tooltip: ' .. half.tooltip)

  local bank, logSize = treasury(t, 15), #t.env.gameLog
  t.env.payHalfDividends(nil, 'Red')
  -- run 150, half: $8 per share, $70 retained
  check(treasury(t, 1) == 616 and treasury(t, 2) == 608, 'half payout to seats')
  check(treasury(t, 11) == 86, 'NY gets $16 for its shares + $70 retained, got ' .. treasury(t, 11))
  check(treasury(t, 15) == bank - 110, 'bank pays $110')
  check(#t.env.gameLog == logSize + 1 and t.env.gameLog[1]:find('NY ran $150 and paid half: $8 a share, kept $70', 1, true) ~= nil, 'one log line: ' .. t.env.gameLog[1])
  local chat = 0
  for _, m in ipairs(t.world.messages) do if m:find('kept $70 (Seat 1 $16, Seat 2 $8, NY $86)', 1, true) then chat = chat + 1 end end
  check(chat == 1, 'the chat says who got what')
  check(t.env.selected == 11 and label(t.bank, 'operationValueLabel') == '$', 'NY stays selected, the amount clears')
  check(ny.label == '[b]NY[/b]\n$86' and label(t.bank, 'selectedLabel') == '[b]NY[/b]   $86', 'treasuries on the buttons: ' .. ny.label)

  type(t, '100')
  t.env.withholdDividends(nil, 'Red')
  check(treasury(t, 11) == 186, 'withhold gives the whole run to NY')
  check(t.env.NBSP == '\194\160' and label(t.bank, 'gameLogLabel'):find(t.env.NBSP:rep(100), 1, true) ~= nil, 'an invisible wide line keeps the log in place')
  check(t.env.gameLog[1]:find('NY ran $100 and withheld it', 1, true) ~= nil, 'withhold log: ' .. t.env.gameLog[1])

  -- Runs are multiples of $10
  type(t, '135')
  check(full.label:find('multiple of $10', 1, true) ~= nil and full.color == t.env.PALE, 'a $135 run is refused: ' .. full.label)
  logSize = #t.env.gameLog
  t.env.payFullDividends(nil, 'Red'); t.env.withholdDividends(nil, 'Red')
  check(#t.env.gameLog == logSize and lastMessage(t):find('Red: A run is always a multiple of $10', 1, true) ~= nil, 'a click says why')

  -- CLR: the amount, then the selection
  t.env.clearPressed()
  check(t.env.selected == 11 and label(t.bank, 'operationValueLabel') == '$', 'CLR clears the amount first')
  t.env.clearPressed()
  check(t.env.selected == nil and frame.width == 0, 'then the selection')
  t.env.payFullDividends(nil, 'Red')
  check(lastMessage(t):find('Select a company first') ~= nil, 'payout without company warns')
  -- A seat has no dividends
  t.env.entityButtonPress1()
  check(full.width == 0 and half.width == 0 and hold.width == 0 and full.label == '', 'no dividend buttons for a seat')
  t.env.payFullDividends(nil, 'Red')
  check(#t.env.gameLog == logSize, 'and no payout')
  t.env.entityButtonPress11()
  check(full.width > 0 and half.width > 0 and hold.width > 0, 'back for a company')
end

do -- the Bank's layout: nothing to click overlaps or hangs off the board, in any state
  local t = setupTable(0)
  local UNDER = {veil = true, header = true, selectionFrame = true, gameLogLabel = true}
  local function layout(state)
    local shown = {}
    for name, b in pairs(t.env.buttonParameters) do
      local drawn = button(t.bank, name)
      if drawn.width > 0 and not UNDER[name] then
        -- TTS draws a button 0.00029 from its centre to its edge per unit of size
        table.insert(shown, {name = name, x = drawn.position[1], z = drawn.position[3], w = drawn.width * 0.00029, h = drawn.height * 0.00029})
      end
    end
    for i, a in ipairs(shown) do
      check(math.abs(a.x) + a.w < 1.45 and math.abs(a.z) + a.h < 2.28, state .. ': ' .. a.name .. ' is on the board')
      for j = i + 1, #shown do
        local b = shown[j]
        check(math.abs(a.x - b.x) >= a.w + b.w or math.abs(a.z - b.z) >= a.h + b.h, state .. ': ' .. a.name .. ' and ' .. b.name .. ' overlap')
      end
    end
  end
  layout('before a game')
  t.env.toggleAutoSetup(); layout('no automatic setup')
  t.env.newGame(5); layout('nothing selected')
  t.env.entityButtonPress1(); layout('a seat')
  t.env.entityButtonPress13(); layout('an independent')
  t.env.entityButtonPress12(); layout('a corporation')
  check(button(t.bank, 'selectedLabel').color == t.env.gameEntities[12].color, 'the band takes the company colors')
  t.zones[2].cards = {card('PR President Share')}
  t.world.timers[1](); t.world.timers[1](); t.world.timers[1]()
  check(t.env.launchingSeat(12) == 2, 'PR waits for its price')
  layout('launching')
  t.env.launched[12] = true; t.env.currentRound = 2; t.env.entityButtonPress12(); layout('a corporation in an OR')
  check(button(t.bank, 'issueButton').width > 0, 'with ISSUE and REDEEM')
  t.env.entityButtonPress1(); layout('a seat in an OR')
  t.env.buttonPressNewGame(); layout('choosing players')
  t.env.buttonPressNewGame3(); layout('confirming')
end

do -- payments of the selected seat or company
  local t = setupTable()
  local pay, get, other = button(t.bank, 'paysBankButton'), button(t.bank, 'getsButton'), button(t.bank, 'paysAnotherButton')
  t.env.paysBank(nil, 'Red')
  check(lastMessage(t) == 'Red: Select a seat or a company first', 'needs a selection: ' .. lastMessage(t))
  t.env.entityButtonPress1()
  t.env.paysAnother(nil, 'Red')
  check(lastMessage(t):find('Type a value') ~= nil and not t.env.pickingReceiver, 'needs an amount')
  check(pay.color == t.env.PALE and get.color == t.env.PALE, 'pale without an amount')
  type(t, '700')
  check(pay.color == t.env.PALE and other.color == t.env.PALE and get.color == t.env.TAN, '$700 with $600: only GETS is possible')
  t.env.paysAnother(nil, 'Red')
  check(lastMessage(t):find('Seat 1 only has $600', 1, true) ~= nil and not t.env.pickingReceiver, 'says why')
  t.env.getsFromBank(nil, 'Red')
  check(treasury(t, 1) == 1300 and treasury(t, 15) == 5100 and t.env.selected == 1, 'gets $700 from the bank')
  type(t, '80'); t.env.paysBank(nil, 'Red')
  check(treasury(t, 1) == 1220 and treasury(t, 15) == 5180, 'pays the bank $80')
  -- PAYS ANOTHER waits for the receiver
  type(t, '20'); t.env.paysAnother(nil, 'Red')
  check(other.label == '[b]CANCEL[/b]' and label(t.bank, 'selectedLabel') == '[b]Seat 1[/b] pays $20 to: click who receives', 'asks who: ' .. label(t.bank, 'selectedLabel'))
  t.env.paysAnother(nil, 'Red')
  check(other.label == '[b]PAYS[/b]\nANOTHER' and not t.env.pickingReceiver, 'CANCEL stops')
  t.env.paysAnother(nil, 'Red'); t.env.entityButtonPress1(nil, 'Red')
  check(not t.env.pickingReceiver and treasury(t, 1) == 1220, 'a click on the payer cancels too')
  t.env.paysAnother(nil, 'Red'); t.env.entityButtonPress12(nil, 'Red')
  check(treasury(t, 1) == 1200 and treasury(t, 12) == 20, 'the next click receives')
  check(t.env.selected == 1 and not t.env.pickingReceiver, 'the payer stays selected')
  t.env.entityButtonPress2()
  check(t.env.selected == 2 and treasury(t, 2) == 600, 'a later click only selects')
  type(t, '5'); t.env.paysAnother(nil, 'Red'); t.env.clearPressed()
  check(not t.env.pickingReceiver and t.env.selected == 2, 'CLR cancels it')
  type(t, '5'); t.env.paysAnother(nil, 'Red'); t.env.newGame(2)
  check(t.env.selected == nil and not t.env.pickingReceiver, 'a new game clears the selection')
end

local function tick(t, times) for _ = 1, times or 1 do t.world.timers[1]() end end
local function removeCard(zone, name)
  for i, c in ipairs(zone.cards) do
    if c.getName and c.getName() == name then table.remove(zone.cards, i) return end
  end
end

-- Puts every corporation's 10 shares on its charter, like a new game
local function sharesOnCharters(t)
  for company = 6, 12 do
    local name = t.env.gameEntities[company].name
    local names = {name .. ' President Share'}
    for _ = 1, 8 do table.insert(names, name .. ' Share') end
    t.zones[company].cards = {deck(names)}
  end
end
-- Moves n cards named cardName from one zone's deck or loose cards to another zone
local function moveShares(t, from, to, cardName, n)
  for _ = 1, n do
    local moved = false
    for _, object in ipairs(t.zones[from].cards) do
      if object.type == 'Deck' and not moved then
        local contents = object.getObjects()
        for i, c in ipairs(contents) do
          if c.name == cardName and not moved then table.remove(contents, i); moved = true end
        end
      end
    end
    if not moved then removeCard(t.zones[from], cardName) end
    table.insert(t.zones[to].cards, card(cardName))
  end
end
local function warnings(t, text)
  local n = 0
  for _, m in ipairs(t.world.messages) do if m:find(text, 1, true) then n = n + 1 end end
  return n
end

do -- certificate limit chart (5.4) and the 2 player variant
  local t = setupTable(4)
  local env = t.env
  check(env.certificateLimit() == 12, '4 players, 6 corporations (one removed later): before removals 7 -> top row 12')
  env.setupRemoved({'GT'})
  check(env.certificateLimit() == 12, '4 players, 6 corporations: 12')
  env.setupRemoved({'ER'})
  check(env.certificateLimit() == 10, '4 players, 5 corporations: 10')
  env.setupRemoved({'NY'}); env.setupRemoved({'IC'})
  check(env.certificateLimit() == 8, '4 players, 4 or fewer: 8')
  local t3 = setupTable(3)
  t3.env.setupRemoved({'GT'}); t3.env.setupRemoved({'ER'})
  check(t3.env.certificateLimit() == 14 and t3.env.holdingLimit() == 6, '3 players, 5 corporations: 14 and 60%')
  local t5 = setupTable(5)
  check(t5.env.certificateLimit() == 11, '5 players, 7 corporations: 11')
  local t2 = setupTable(2)
  check(t2.env.certificateLimit() == 19 and t2.env.holdingLimit() == 7, '2 players: 19 certificates and 70%')
  sharesOnCharters(t2)
  for _, name in ipairs({'GT', 'ER', 'C&O'}) do t2.env.setupRemoved({name}) end
  t2.zones[7].cards, t2.zones[8].cards, t2.zones[9].cards = {}, {}, {}
  tick(t2, 10)
  check(t2.env.certificateLimit() == 19, '2 players: corporations removed at setup are not closed')
  t2.zones[12].cards = {}
  tick(t2, 10)
  check(t2.env.certificateLimit() == 16, '2 players: 16 once a corporation closes')
  -- Saves from before v0.26 have no player count: the seats left in play
  local saved = t3.env.onSave()
  saved.gamePlayers, saved.removedEntities = nil, {4, 5}
  local t4 = setupTable(0)
  t4.env.onLoad(saved)
  check(t4.env.currentPlayerCount() == 3, 'old save: player count from the seats in play')
  local t6 = setupTable(0)
  t6.env.onLoad(t5.env.onSave())
  check(t6.env.currentPlayerCount() == 5, 'player count is saved')
end

do -- holding and certificate limit warnings: shown on the seat board, never blocked
  local t = setupTable(4)
  sharesOnCharters(t)
  tick(t)
  check(label(t.seats[1], 'sharesLabel') == 'Certificates 0/12\n', '4 players with 7 corporations uses the top row: ' .. label(t.seats[1], 'sharesLabel'))
  t.env.setupRemoved({'GT'})
  t.zones[9].cards = {}
  tick(t)
  check(label(t.seats[1], 'sharesLabel') == 'Certificates 0/12\n', 'empty seat shows its certificate line: ' .. label(t.seats[1], 'sharesLabel'))

  -- President certificate counts one; a private counts one; shares in a deck count each
  moveShares(t, 12, 1, 'PR President Share', 1)
  moveShares(t, 12, 1, 'PR Share', 3)
  table.insert(t.zones[1].cards, card('Mail Contract'))
  table.insert(t.zones[1].cards, card('Player Card 1'))   -- not a certificate
  tick(t)
  check(t.env.certificateCounts[1] == 5, 'President + 3 shares + 1 private = 5 certificates, got ' .. t.env.certificateCounts[1])
  check(label(t.seats[1], 'sharesLabel') == 'Certificates 5/12\n5 PR shares\n', 'seat label: ' .. label(t.seats[1], 'sharesLabel'))
  check(button(t.seats[1], 'sharesLabel').font_color == t.seats[1].env.INK, 'ink while within the limits')
  local position = button(t.seats[1], 'sharesLabel').position
  check(button(t.seats[1], 'sharesLabel').alignment == 4, 'lines right-aligned')
  check(math.abs(position[1] + #'Certificates 5/12' * t.seats[1].env.CHAR_WIDTH / 2 - t.seats[1].env.RIGHT_EDGE) < 1e-9, 'the longest line ends at the right edge')

  -- 60%: warn once, mark the line, the label turns red
  moveShares(t, 12, 1, 'PR Share', 1)
  tick(t)
  check(warnings(t, 'holds') == 0, '60% is allowed')
  moveShares(t, 12, 1, 'PR Share', 1)
  tick(t)
  check(warnings(t, 'Seat 1 holds 70% of PR; the limit is 60% (rule 5.36)') == 1, 'warns at 70%')
  check(label(t.seats[1], 'sharesLabel'):find('7 PR shares >60%', 1, true) ~= nil, 'the share line says over 60%')
  check(button(t.seats[1], 'sharesLabel').font_color[1] == 170/255, 'label red when over a limit')
  tick(t, 3)
  check(warnings(t, 'holds 70% of PR') == 1, 'warns only once')
  check(t.env.shareCounts[1][12] == 7, 'nothing is blocked: the shares stay')
  moveShares(t, 1, 16, 'PR Share', 1)
  tick(t)
  check(button(t.seats[1], 'sharesLabel').font_color == t.seats[1].env.INK, 'back to ink under the limit')
  moveShares(t, 16, 1, 'PR Share', 1)
  tick(t)
  check(warnings(t, 'holds 70% of PR') == 2, 'warns again after going back under and over')
  moveShares(t, 1, 12, 'PR Share', 2)

  -- Certificates over the limit
  for _, name in ipairs({'B&O', 'C&O', 'ER', 'IC', 'NY'}) do moveShares(t, ({['B&O'] = 6, ['C&O'] = 7, ER = 8, IC = 10, NY = 11})[name], 1, name .. ' Share', 1) end
  tick(t)
  check(t.env.certificateCounts[1] == 10 and warnings(t, 'certificates') == 0, '10 of 12: no warning')
  moveShares(t, 6, 1, 'B&O Share', 3)
  tick(t)
  check(warnings(t, 'Seat 1 holds 13 certificates; the limit is 12 (rule 5.4)') == 1, 'warns over the certificate limit')
  check(label(t.seats[1], 'sharesLabel'):find('Certificates 13/12', 1, true) == 1, 'the board shows 13/12')
  tick(t, 3)
  check(warnings(t, 'certificates; the limit') == 1, 'the certificate warning comes once')

  -- Privates held by a corporation do not count for its president (5.42)
  table.insert(t.zones[12].cards, card('Boomtown'))
  tick(t)
  check(t.env.certificateCounts[1] == 13, 'a private on a charter is not a player certificate')

  -- A corporation closes: its shares leave the table and the limit drops (8.2)
  t.zones[8].cards = {}
  removeCard(t.zones[1], 'ER Share')
  tick(t, t.env.CLOSED_STABLE_TICKS - 1)
  check(label(t.seats[1], 'sharesLabel'):find('/12', 1, true) ~= nil, 'a corporation with no shares for a moment is not closed yet')
  tick(t)
  check(label(t.seats[1], 'sharesLabel'):find('/10', 1, true) ~= nil, 'after a while it counts as closed: 4 players, 5 corporations = 10')
end

do -- launch: the President certificate on a seat puts the home token on the map (5.34)
  local function homeCalls(t)
    local list = {}
    for _, c in ipairs(t.world.setupCalls) do if c.name == 'placeHomeToken' then table.insert(list, c.playerCount) end end
    return list
  end
  local t = setupTable(4)
  sharesOnCharters(t)
  tick(t)   -- first refresh only records
  moveShares(t, 12, 1, 'PR President Share', 1)
  tick(t)
  check(#homeCalls(t) == 0, 'the token waits until the certificate stays on the board')
  tick(t)
  check(#homeCalls(t) == 1 and homeCalls(t)[1] == 'PR', 'PR launched: home token placed')
  tick(t, 3)
  check(#homeCalls(t) == 1, 'placed once')
  -- A President change moves the certificate between seats: no new token
  moveShares(t, 1, 2, 'PR President Share', 1)
  tick(t, 3)
  check(#homeCalls(t) == 1, 'a President change places no token')
  -- A held certificate, or one already on a seat at load, places nothing
  local held = card('NY President Share'); held.held_by_color = 'Red'
  table.insert(t.zones[3].cards, held)
  tick(t, 3)
  check(#homeCalls(t) == 1, 'a certificate held over a board places nothing')
  local t2 = setupTable(0)
  t2.zones[1].cards = {card('ER President Share')}
  t2.env.onLoad(t.env.onSave()); tick(t2, 3)
  check(#homeCalls(t2) == 0, 'a corporation launched before the load places nothing')
  -- Not during the draft
  local t3 = setupTable(4)
  sharesOnCharters(t3); tick(t3)
  t3.env.setDraftRunning({true})
  moveShares(t3, 9, 1, 'GT President Share', 1); tick(t3, 3)
  check(#homeCalls(t3) == 0, 'no launch during the draft')
end

do -- President change warning (5.24, 5.37)
  local t = setupTable(4)
  sharesOnCharters(t)
  tick(t)
  moveShares(t, 12, 1, 'PR President Share', 1)    -- Seat 1: 20%
  moveShares(t, 12, 2, 'PR Share', 2)              -- Seat 2: 20%
  tick(t)
  check(warnings(t, 'more than the President') == 0, 'a tie keeps the President')
  moveShares(t, 12, 2, 'PR Share', 1)              -- Seat 2: 30%
  tick(t)
  check(warnings(t, 'PR: Seat 2 holds 30%, more than the President, Seat 1 (20%). Swap the PR President certificate') == 1, 'warns who should be President')
  check(t.env.gameLog[1]:find('PR: Seat 2 holds more than the President', 1, true) ~= nil, 'logged: ' .. t.env.gameLog[1])
  tick(t, 3)
  check(warnings(t, 'more than the President') == 1, 'warns once')
  moveShares(t, 12, 3, 'PR Share', 4)              -- Seat 3: 40%
  tick(t)
  check(warnings(t, 'PR: Seat 3 holds 40%') == 1, 'warns again when another player holds the most')
  -- The swap: certificate to Seat 3, two shares back to Seat 1
  moveShares(t, 1, 3, 'PR President Share', 1)
  moveShares(t, 3, 1, 'PR Share', 2)
  tick(t, 3)
  check(warnings(t, 'more than the President') == 2, 'no warning after the swap')
  check(t.env.presidentSeat(12) == 3, 'Seat 3 is President')
  -- Ties go clockwise from the President: Seat 1 and Seat 2 both pass Seat 3
  local t2 = setupTable(4)
  sharesOnCharters(t2); tick(t2)
  moveShares(t2, 11, 3, 'NY President Share', 1)
  moveShares(t2, 11, 1, 'NY Share', 3)
  moveShares(t2, 11, 4, 'NY Share', 3)
  tick(t2)
  check(warnings(t2, 'NY: Seat 4 holds 30%') == 1, 'tie: the first seat clockwise from the President (Seat 4 before Seat 1)')
end

-- A corporation token on the share price track, at a price's column
local function priceToken(t, name, price, dz, dy)
  local column
  for i, p in ipairs(t.env.PRICE_TRACK) do if p == price then column = i end end
  assert(column, 'no column for $' .. price)
  local token = {position = vec(t.env.TRACK_X0 + (column - 0.5) * t.env.TRACK_PITCH, 1 + (dy or 0),
    (t.env.TRACK_Z_TOP + t.env.TRACK_Z_BOTTOM) / 2 + (dz or 0))}
  token.getName = function() return name .. ' Token' end
  token.getPosition = function() return token.position end
  token.isSmoothMoving = function() return token.moving == true end
  token.setPositionSmooth = function(p) token.position = vec(p[1], p[2], p[3]); token.moves = (token.moves or 0) + 1 end
  table.insert(t.world.allObjects, token)
  return token
end
local function moveToPrice(t, token, price)
  for i, p in ipairs(t.env.PRICE_TRACK) do
    if p == price then token.position.x = t.env.TRACK_X0 + (i - 0.5) * t.env.TRACK_PITCH end
  end
end
local function logHas(t, text)
  for _, line in ipairs(t.env.gameLog) do if line:find(text, 1, true) then return true end end
  return false
end

do -- the share price track: 31 columns from $0 to $550, measured on the map
  local env = setupTable(4).env
  check(#env.PRICE_TRACK == 31 and env.PRICE_TRACK[1] == 0 and env.PRICE_TRACK[31] == 550, 'track runs $0 to $550 in 31 columns')
  for i = 2, #env.PRICE_TRACK do
    check(env.PRICE_TRACK[i] > env.PRICE_TRACK[i - 1], 'prices rise left to right at column ' .. i)
  end
  local z = (env.TRACK_Z_TOP + env.TRACK_Z_BOTTOM) / 2
  for i = 1, #env.PRICE_TRACK do
    local x = env.TRACK_X0 + (i - 0.5) * env.TRACK_PITCH
    check(env.priceColumn(vec(x, 1, z)) == i, 'column ' .. i .. ' centre reads column ' .. i)
    check(env.priceColumn(vec(x - env.TRACK_PITCH * 0.45, 1, env.TRACK_Z_TOP - 0.1)) == i, 'column ' .. i .. ' left top corner')
  end
  -- The right edge of the track sits at the map's right side (x 16.82)
  local right = env.TRACK_X0 + 31 * env.TRACK_PITCH
  check(right > 16 and right < 16.82, 'track ends inside the map, at ' .. right)
  check(env.priceColumn(vec(env.TRACK_X0 - 0.2, 1, z)) == 1, 'a token hanging over the left edge reads $0')
  check(env.priceColumn(vec(right + 0.2, 1, z)) == 31, 'a token hanging over the right edge reads $550')
  check(env.priceColumn(vec(-2.33, 1, 23.56)) == nil, 'the token supply above the map is off the track')
  check(env.priceColumn(vec(0, 1, 10)) == nil, 'the map hexes are off the track')
  check(env.priceColumn(vec(-35, 1, 17)) == nil, 'the charters are off the track')
end

do -- reading the track: prices, rows in a column, and the order by price
  local t = setupTable(4)
  local env = t.env
  priceToken(t, 'NY', 100)
  priceToken(t, 'PR', 100, -1)             -- under NY: came later
  priceToken(t, 'B&O', 137)
  priceToken(t, 'GT', 70)
  priceToken(t, 'C&O', 70, 0, 0.2)        -- on top of GT: came later
  priceToken(t, 'Big 4', 100)              -- independents have no price
  local onMap = priceToken(t, 'IC', 100); onMap.position.z = 5   -- a station on the map
  local held = priceToken(t, 'ER', 150); held.held_by_color = 'Red'
  tick(t)
  check(env.sharePrice(11) == 100 and env.sharePrice(12) == 100, 'NY and PR at $100')
  check(env.sharePrices[11].row == 1 and env.sharePrices[12].row == 2, 'NY above PR in the column')
  check(env.sharePrice(6) == 137, 'B&O at $137')
  check(env.sharePrices[9].row == 1 and env.sharePrices[7].row == 2, 'GT under C&O on the pile came first')
  check(env.sharePrice(10) == nil, 'a token on the map is no price')
  check(env.sharePrice(8) == nil, 'a token in a hand is no price')
  local order = env.priceOrder()
  local names = {}
  for _, company in ipairs(order) do table.insert(names, env.gameEntities[company].name) end
  check(table.concat(names, ' ') == 'B&O NY PR GT C&O', 'order by price, top first: ' .. table.concat(names, ' '))
end

do -- price changes go to the log, once the token stays
  local t = setupTable(4)
  local ny = priceToken(t, 'NY', 80)
  tick(t)
  check(not logHas(t, 'share price'), 'the first refresh only records the prices')
  moveToPrice(t, ny, 90)
  tick(t)
  check(not logHas(t, 'share price'), 'a token that just moved is not read yet')
  tick(t)
  check(logHas(t, 'NY share price $90 (was $80)'), 'logs the new price: ' .. tostring(t.env.gameLog[1]))
  check(warnings(t, 'NY share price $90 (was $80)') == 1, 'says the new price in the chat')
  tick(t, 3)
  local times = 0
  for _, line in ipairs(t.env.gameLog) do if line:find('share price', 1, true) then times = times + 1 end end
  check(times == 1, 'logs once, got ' .. times)
  -- Picked up and held for a while before it is dropped: the old price is kept
  ny.held_by_color = 'Red'
  tick(t, 4)
  moveToPrice(t, ny, 100)
  ny.held_by_color = nil
  tick(t, 2)
  check(logHas(t, 'NY share price $100 (was $90)'), 'a token held a while still logs the old price: ' .. tostring(t.env.gameLog[1]))
  check(warnings(t, 'NY share price $100 (was $90)') == 1, 'and says it in the chat')
  moveToPrice(t, ny, 90); tick(t, 2)
  -- Dragged across the track: only where it stops counts
  moveToPrice(t, ny, 112); tick(t)
  moveToPrice(t, ny, 124); tick(t)
  moveToPrice(t, ny, 137); tick(t, 2)
  check(not logHas(t, '$112') and not logHas(t, '$124'), 'columns passed over are not logged')
  check(logHas(t, 'NY share price $137 (was $90)'), 'the column where it stops is logged')
  -- A new token: a launch
  priceToken(t, 'PR', 70)
  tick(t, 2)
  check(logHas(t, 'PR share price $70') and not logHas(t, 'PR share price $70 (was'), 'a first price has no old one')
  -- Two tokens of one company: warn once, keep the price quiet
  local extra = priceToken(t, 'PR', 100)
  tick(t, 4)
  check(warnings(t, 'Two PR tokens on the share price track') == 1, 'two tokens of one company warn once')
  check(t.env.sharePrice(12) == nil, 'no price with two tokens')
  check(not logHas(t, 'PR share price $100'), 'two tokens log nothing')
  extra.position.z = 5      -- the extra token goes on the map
  tick(t, 3)
  check(t.env.sharePrice(12) == 70, 'one token again: $70')
  local prLines = 0
  for _, line in ipairs(t.env.gameLog) do if line:find('PR share price', 1, true) then prLines = prLines + 1 end end
  check(prLines == 1, 'the price did not change, nothing more logged, got ' .. prLines .. ' PR lines')
end

do -- prices: nothing logged before the game or during the draft
  local t = setupTable(0)
  local ny = priceToken(t, 'NY', 80)
  tick(t); moveToPrice(t, ny, 90); tick(t, 3)
  check(t.env.sharePrice(11) == 90, 'the track is read before the game too')
  check(not logHas(t, 'share price'), 'nothing logged before the game')
  local t2 = setupTable(4)
  local pr = priceToken(t2, 'PR', 80)
  tick(t2)
  t2.env.setDraftRunning({true})
  moveToPrice(t2, pr, 90); tick(t2, 3)
  check(not logHas(t2, 'share price'), 'nothing logged during the draft')
  check(warnings(t2, 'share price') == 0 and warnings(t, 'share price') == 0, 'nothing in the chat either')
end

-- The share price under a token, from its x
local function priceAt(t, token)
  return t.env.PRICE_TRACK[t.env.priceColumn(token.position)]
end
local function roundCalls(t)
  local list = {}
  for _, call in ipairs(t.world.setupCalls) do
    if call.name == 'moveRoundMarker' then table.insert(list, call.playerCount) end
  end
  return list
end
local function endRound(t) t.env.nextRoundPressed({'Red'}); t.env.nextRoundPressed({'Red'}) end

do -- the NEXT ROUND button on the map
  local t = setupTable(0)
  local b = button(t.map, 'roundButton')
  check(b.position[1] == -0.1373 and b.position[3] == 0.934, 'button under the round circles')
  check(math.abs(b.scale[1] - 1 / 16.518) < 1e-9, 'button scaled down with the map')
  check(b.label == '[b]NEXT ROUND[/b]', 'before a game: NEXT ROUND, got ' .. b.label)
  t.env.nextRoundPressed({'Red'})
  check(lastMessage(t):find('Select the number of players') ~= nil, 'needs a game first')
  t.env.newGame(4)
  check(b.label == '[b]END STOCK ROUND 1[/b]', 'a new game starts in Stock Round 1, got ' .. b.label)
  t.map.env.roundButtonClick(nil, 'Blue')
  check(b.label == '[b]CLICK AGAIN TO CONFIRM[/b]' and b.color[1] > 0.6 and b.color[2] == 0, 'the first click asks to confirm in red')
  check(lastMessage(t):find('Click again to end Stock Round 1', 1, true) ~= nil, 'and says so to the player')
  t.world.timers[#t.world.timers]()   -- the confirm time runs out
  check(b.label == '[b]END STOCK ROUND 1[/b]', 'no second click: nothing changes')
  check(t.env.currentRound == 1, 'still the Stock Round')
  t.map.env.roundButtonClick(nil, 'Blue'); t.map.env.roundButtonClick(nil, 'Blue')
  check(b.label == '[b]END OR 1.1[/b]', 'second click: OR 1.1, got ' .. b.label)
  check(b.tooltip:find('starts OR 1.2', 1, true) ~= nil, 'tooltip says what comes next: ' .. b.tooltip)
end

do -- rounds: Stock Round, OR 1, OR 2, then the next set
  local t = setupTable(4)
  t.env.incomePaid = true
  endRound(t)
  check(t.env.currentRound == 2 and t.env.roundSet == 1, 'OR 1.1 after Stock Round 1')
  check(t.env.gameLog[1]:find('Stock Round 1 ends. OR 1.1 begins', 1, true) ~= nil, 'logged: ' .. t.env.gameLog[1])
  check(warnings(t, 'OR 1.1 begins. The first OR of the game runs in reverse price order. Pay the private income first') == 1, 'first OR: reverse order and income reminder')
  check(t.env.incomePaid == false, 'a new OR may pay private income again')
  endRound(t)
  check(t.env.currentRound == 3 and warnings(t, 'OR 1.2 begins. Pay the private income first') == 1, 'OR 1.2: no reverse order')
  endRound(t)
  check(t.env.currentRound == 1 and t.env.roundSet == 2, 'Stock Round 2 after OR 1.2')
  check(warnings(t, 'Stock Round 2 begins') == 1, 'announced')
  endRound(t)
  check(warnings(t, 'OR 2.1 begins. Pay') == 1 and warnings(t, 'OR 2.1 begins. The first OR') == 0, 'only the first OR of the game is reversed')
  local marker = roundCalls(t)
  check(table.concat(marker, ',') == '2,3,1,2', 'the Round marker follows: ' .. table.concat(marker, ','))
  -- Saved and loaded
  local saved = t.env.onSave()
  local t2 = setupTable(0)
  t2.env.onLoad(saved)
  check(t2.env.currentRound == 2 and t2.env.roundSet == 2, 'the round survives a load')
  check(plain(t2.map, 'roundButton') == 'END OR 2.1', 'and the button shows it')
  -- Phase III: no private income reminder
  t2.env.gamePhase = 3
  endRound(t2)
  check(warnings(t2, 'OR 2.2 begins') == 1 and warnings(t2, 'OR 2.2 begins. Pay') == 0, 'no income reminder after phase III')
  -- Not during the draft
  local t3 = setupTable(4)
  t3.env.setDraftRunning({true})
  endRound(t3)
  check(t3.env.currentRound == 1 and warnings(t3, 'Finish the private draft first') == 2, 'no round change during the draft')
end

do -- payout price moves (6.75)
  local steps = setupTable(4).env.priceStepsForPayout
  local cases = {{0, 100, -1}, {40, 100, -1}, {50, 100, 0}, {99, 100, 0}, {100, 100, 1}, {199, 100, 1},
    {200, 100, 2}, {1000, 100, 2}, {330, 165, 2}, {494, 165, 2}, {495, 165, 3}, {1100, 550, 2}, {1650, 550, 3}}
  for _, c in ipairs(cases) do
    check(steps(c[1], c[2]) == c[3], 'payout $' .. c[1] .. ' at $' .. c[2] .. ' moves ' .. c[3] .. ', got ' .. steps(c[1], c[2]))
  end

  local t = setupTable(4)
  sharesOnCharters(t)
  local ny = priceToken(t, 'NY', 100)
  tick(t)
  local function pay(kind, digits)
    t.env.resetOperations()
    t.env.entityButtonPress11()
    type(t, digits)
    t.env[kind](nil, 'Red')
    tick(t, 2)
  end
  t.env.entityButtonPress11(); type(t, '150')
  check(label(t.bank, 'payFullButton') == '[b]PAY FULL[/b]\n$15 a share, [1E6B2E]price up to $112[-]', 'full preview: ' .. label(t.bank, 'payFullButton'))
  check(label(t.bank, 'payHalfButton') == '[b]PAY HALF[/b]\n$8 a share, keeps $70, price stays $100', 'half preview: ' .. label(t.bank, 'payHalfButton'))
  check(label(t.bank, 'WithholdButton') == '[b]WITHHOLD[/b]\nkeeps $150, [A01818]price down to $90[-]', 'withhold preview: ' .. label(t.bank, 'WithholdButton'))
  check(label(t.bank, 'selectedLabel') == '[b]NY[/b]   $0   share price $100', 'share price shown: ' .. label(t.bank, 'selectedLabel'))
  moveToPrice(t, ny, 200 - 88); tick(t, 1)
  check(label(t.bank, 'payFullButton'):find('price up to $124', 1, true) ~= nil, 'the preview follows the token')
  moveToPrice(t, ny, 100); tick(t, 2)
  pay('payFullDividends', '150')
  check(priceAt(t, ny) == 112, 'full $150 at $100: one right, to $112, got ' .. tostring(priceAt(t, ny)))
  check(warnings(t, 'NY: paid $150, at least its $100 price: one column right (6.75)') == 1, 'says why')
  check(logHas(t, 'NY share price $112 (was $100)'), 'the reader logs the new price')
  pay('payHalfDividends', '150')     -- $8 a share: $80, at least half of $112
  check(priceAt(t, ny) == 112 and warnings(t, 'NY: paid $80, at least half its $112 price: price stays') == 1, 'half $150: stays')
  pay('withholdDividends', '150')
  check(priceAt(t, ny) == 100 and warnings(t, 'NY: no payout: one column left (6.75)') == 1, 'withhold: one left')
  pay('payFullDividends', '300')
  check(priceAt(t, ny) == 124, 'twice the price: two right, got ' .. tostring(priceAt(t, ny)))
  -- No token on the track: a warning
  pay('payFullDividends', '100')
  ny.position.z = 5; tick(t, 2)
  pay('payFullDividends', '100')
  check(warnings(t, 'NY has no token on the share price track: move its price by hand (6.75)') == 1, 'no token: move by hand')
  -- At $550 the price stops
  local t2 = setupTable(4)
  sharesOnCharters(t2)
  local pr = priceToken(t2, 'PR', 510)
  tick(t2)
  t2.env.resetOperations(); t2.env.entityButtonPress12()
  type(t2, '2000'); t2.env.payFullDividends(nil, 'Red'); tick(t2, 2)
  check(priceAt(t2, pr) == 550, 'three right from $510 stops at $550, got ' .. tostring(priceAt(t2, pr)))
  t2.env.resetOperations(); t2.env.entityButtonPress12()
  type(t2, '2000'); t2.env.payFullDividends(nil, 'Red'); tick(t2, 2)
  check(priceAt(t2, pr) == 550 and warnings(t2, 'but it is already at $550') == 1, 'at $550 it stays')
  -- Down to $0: the corporation closes
  local gt = priceToken(t2, 'GT', 10)
  tick(t2)
  t2.env.resetOperations(); t2.env.entityButtonPress9()
  type(t2, '0'); t2.env.withholdDividends(nil, 'Red'); tick(t2, 2)
  check(priceAt(t2, gt) == 0 and warnings(t2, 'GT share price falls to $0: it closes') == 1, 'at $0 it closes')
  check(warnings(t2, 'GT: no payout: one column left (6.75)') == 1, 'a $0 run withheld: no payout')
  t2.env.resetOperations(); t2.env.entityButtonPress12()
  type(t2, '0'); t2.env.payFullDividends(nil, 'Red')
  check(lastMessage(t2):find('A run of $0 can only be withheld', 1, true) ~= nil, 'PAY FULL needs a run value')
  t2.env.resetOperations(); type(t2, '05')
  check(t2.env.getOperationValue() == 5, 'a 0 typed first is replaced by the next digit')
end

do -- a token entering a column goes below the tokens there (4.33), and piles up when full
  local t = setupTable(4)
  local env = t.env
  local pr = priceToken(t, 'PR', 112)
  pr.position.z = env.ROW_TOP_Z
  local ny = priceToken(t, 'NY', 100)
  tick(t)
  env.shiftPrices({{company = 11, steps = 1, reason = 'test'}})
  check(priceAt(t, ny) == 112, 'NY moves to $112')
  check(math.abs(ny.position.z - (pr.position.z - env.ROW_PITCH)) < 1e-9, 'below PR')
  tick(t, 2)
  check(env.sharePrices[12].row == 1 and env.sharePrices[11].row == 2, 'PR still goes first')
  -- Five rows fit; the sixth piles on the lowest
  local names = {'B&O', 'C&O', 'ER', 'GT'}
  local tokens = {}
  for i, name in ipairs(names) do tokens[i] = priceToken(t, name, 30) end
  for i = 1, 4 do tokens[i].position.x = -100 end   -- off the track for now
  tick(t, 2)
  for i, name in ipairs(names) do
    tokens[i].position = vec(env.TRACK_X0 + 3.5 * env.TRACK_PITCH, 1, 10)   -- off the track, in column $30
    tokens[i].position.z = env.TRACK_Z_BOTTOM + 0.1 + 0 * i
  end
  -- Simpler: place them in the $112 column one by one through shiftPrices
  for i, name in ipairs(names) do
    tokens[i].position = vec(env.TRACK_X0 + 9.5 * env.TRACK_PITCH, 1, env.ROW_TOP_Z)   -- $90 column
    tokens[i].position.z = env.ROW_TOP_Z - (i - 1) * env.ROW_PITCH
  end
  tick(t, 2)
  for i = 1, 4 do env.shiftPrices({{company = 5 + i, steps = 2, reason = 'test'}}); tick(t, 2) end
  local zs = {}
  for i = 1, 4 do zs[i] = tokens[i].position.z end
  check(math.abs(zs[1] - (ny.position.z - env.ROW_PITCH)) < 1e-9 and math.abs(zs[2] - (zs[1] - env.ROW_PITCH)) < 1e-9
    and math.abs(zs[3] - (zs[2] - env.ROW_PITCH)) < 1e-9, 'rows 3 to 5 one under the other')
  check(math.abs(zs[4] - zs[3]) < 1e-9 and tokens[4].position.y > tokens[3].position.y, 'the sixth piles on the fifth')
  tick(t, 2)
  local order = {}
  for _, company in ipairs(env.priceOrder()) do table.insert(order, env.gameEntities[company].name) end
  check(table.concat(order, ' ') == 'PR NY B&O C&O ER GT', 'order in the column follows arrival: ' .. table.concat(order, ' '))
end

do -- end of a Stock Round (5.52), in stock price order
  local t = setupTable(4)
  sharesOnCharters(t)
  local ny = priceToken(t, 'NY', 100)
  local pr = priceToken(t, 'PR', 80)
  local gt = priceToken(t, 'GT', 70)
  local er = priceToken(t, 'ER', 550)
  moveShares(t, 11, 1, 'NY President Share', 1)
  moveShares(t, 11, 16, 'NY Share', 1)                  -- NY: a share in the Stock Market
  moveShares(t, 12, 1, 'PR President Share', 1)
  moveShares(t, 12, 2, 'PR Share', 8)                   -- PR: 100% held by players
  moveShares(t, 9, 1, 'GT President Share', 1)          -- GT: shares in its treasury
  moveShares(t, 8, 1, 'ER President Share', 1)
  moveShares(t, 8, 2, 'ER Share', 8)                    -- ER: 100% but at $550
  local co = priceToken(t, 'C&O', 60)
  moveShares(t, 7, 1, 'C&O President Share', 1)
  moveShares(t, 7, 3, 'C&O Share', 7)                   -- C&O: 90% held by players, 10% in its treasury
  tick(t, 3)
  endRound(t)
  tick(t, 2)
  check(priceAt(t, ny) == 90 and priceAt(t, pr) == 90, 'NY left to $90, PR right to $90')
  check(pr.position.z < ny.position.z, 'NY went first (higher price), so PR enters below it')
  check(priceAt(t, gt) == 70, 'GT stays')
  check(priceAt(t, co) == 60, 'C&O with 90% held by players stays')
  check(priceAt(t, er) == 550 and warnings(t, 'ER:') == 0, 'ER stays at $550 without a message')
  check(warnings(t, 'NY: shares in the Stock Market: one column left (5.52)') == 1, 'says why NY moved')
  check(warnings(t, 'PR: 100% held by players: one column right (5.52)') == 1, 'says why PR moved')
  -- Ending an OR moves no price
  local before = ny.moves
  endRound(t); tick(t, 2)
  check(ny.moves == before, 'ending an OR moves no price')
end

do -- President sales (5.22)
  local t = setupTable(4)
  sharesOnCharters(t)
  local pr = priceToken(t, 'PR', 100)
  moveShares(t, 12, 1, 'PR President Share', 1)
  moveShares(t, 12, 1, 'PR Share', 4)        -- Seat 1: President, 60%
  moveShares(t, 12, 2, 'PR Share', 2)        -- Seat 2: 20%; 2 shares left in the treasury
  moveShares(t, 11, 3, 'NY Share', 1)        -- Seat 3 has a NY share
  tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 1)        -- the President sells one
  tick(t, 3)
  check(priceAt(t, pr) == 90, 'a President sale: one left, got ' .. tostring(priceAt(t, pr)))
  check(warnings(t, 'PR: Seat 1, the President, sold shares: one column left (5.22)') == 1, 'says who sold how many and why')
  check(logHas(t, 'Seat 1 (President) sold 1 PR share for $100'), 'the sale is logged')
  tick(t, 40)                                -- 20 seconds to drag the next one
  moveShares(t, 1, 16, 'PR Share', 1)        -- a second share, dragged on its own
  tick(t, 3)
  check(priceAt(t, pr) == 90, 'a share dragged later in the same turn moves nothing more')
  check(warnings(t, 'PR: the price moves only once in a sale (5.22)') == 1, 'says the price moves once')
  check(logHas(t, 'Seat 1 (President) sold 1 PR share for $100, in the same sale'), 'and logs it')
  -- The next player acts (here Seat 3 sells NY): the sale is over
  moveShares(t, 3, 16, 'NY Share', 1)
  tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 1)        -- the President's next turn
  tick(t, 3)
  check(priceAt(t, pr) == 80, 'a sale after another player acted moves again, got ' .. tostring(priceAt(t, pr)))
  moveShares(t, 2, 16, 'PR Share', 1)        -- another player sells PR: no move, and it ends the sale
  tick(t, 3)
  check(priceAt(t, pr) == 80, 'a sale by another player moves nothing')
  -- Carried slowly: off the seat for a while, then into the Stock Market
  removeCard(t.zones[1], 'PR Share')
  tick(t, 4)
  table.insert(t.zones[16].cards, card('PR Share'))
  tick(t, 3)
  check(priceAt(t, pr) == 70, 'a share carried slowly still counts, got ' .. tostring(priceAt(t, pr)))
  -- The seller buys: the turn is over; then two shares at once: one move
  moveShares(t, 12, 1, 'PR Share', 2)
  tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 2)
  tick(t, 3)
  check(priceAt(t, pr) == 60 and logHas(t, 'Seat 1 (President) sold 2 PR shares for $140'), 'after buying, two shares at once: one column, got ' .. tostring(priceAt(t, pr)))
  moveShares(t, 16, 1, 'PR Share', 1)        -- buys one back from the Stock Market
  tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 1)
  tick(t, 3)
  check(priceAt(t, pr) == 50, 'a new sale moves again, got ' .. tostring(priceAt(t, pr)))
  check(warnings(t, 'the President, sold') == 5, 'five President sales')
  -- In an OR too: a President raises cash for a forced train (6.88)
  moveShares(t, 16, 1, 'PR Share', 1); tick(t, 3)   -- a share to sell
  endRound(t)
  tick(t, 3)
  local price, cash = priceAt(t, pr), treasury(t, 1)
  moveShares(t, 1, 16, 'PR Share', 1)
  tick(t, 3)
  check(priceAt(t, pr) < price and treasury(t, 1) == cash + price, 'a President sale in an OR pays and moves the price')
end

do -- a President sale ends after SALE_TIMEOUT_TICKS with nothing new
  local t = setupTable(4)
  sharesOnCharters(t)
  local pr = priceToken(t, 'PR', 100)
  moveShares(t, 12, 1, 'PR President Share', 1)
  moveShares(t, 12, 1, 'PR Share', 4)
  tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  tick(t, t.env.SALE_TIMEOUT_TICKS - 10)
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  check(priceAt(t, pr) == 90, 'within the timeout: the same sale')
  tick(t, 20)                                 -- past the timeout from the first share, not the second
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  check(priceAt(t, pr) == 90, 'each share restarts the timeout')
  tick(t, t.env.SALE_TIMEOUT_TICKS)
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  check(priceAt(t, pr) == 80, 'after the timeout: a new sale, got ' .. tostring(priceAt(t, pr)))
  -- A new Stock Round: a new sale, even right away
  moveShares(t, 16, 1, 'PR Share', 1); tick(t, 3)   -- (buys one back to have one to sell)
  t.env.saleTracking.sales[12] = {seller = 1, ticks = t.env.SALE_TIMEOUT_TICKS}
  endRound(t); endRound(t); endRound(t)
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  -- $80, one left at the end of Stock Round 1 (shares in the market), one left for the sale
  check(priceAt(t, pr) == 60, 'the first sale of a new Stock Round moves, got ' .. tostring(priceAt(t, pr)))
end

do -- limits: no warning after a load, during the draft, or before the game
  local t = setupTable(4)
  sharesOnCharters(t)
  moveShares(t, 12, 1, 'PR President Share', 1)
  moveShares(t, 12, 1, 'PR Share', 6)
  local t2 = setupTable(0)
  for company = 6, 12 do t2.zones[company].cards = t.zones[company].cards end
  t2.zones[1].cards = t.zones[1].cards
  t2.env.onLoad(t.env.onSave())
  tick(t2)
  check(warnings(t2, 'holds') == 0, 'a loaded game over a limit shows it but does not warn')
  check(button(t2.seats[1], 'sharesLabel').font_color[1] == 170/255, 'the loaded seat is red')

  local t3 = setupTable(4)
  sharesOnCharters(t3)
  tick(t3)
  t3.env.setDraftRunning({true})
  moveShares(t3, 12, 1, 'PR President Share', 1)
  moveShares(t3, 12, 1, 'PR Share', 6)
  tick(t3)
  check(warnings(t3, 'holds') == 0, 'no warning during the draft')

  local t4 = setupTable(0)
  table.insert(t4.zones[1].cards, card('PR Share'))
  tick(t4)
  check(label(t4.seats[1], 'sharesLabel') == '1 PR share\n', 'before the game: no certificate line')
end

do -- independent railroads split 50/50 with their owner
  local t = setupTable()
  table.insert(t.zones[3].cards, deck({'Steamboat Company', 'Big 4'})) -- seat 3 owns Big 4
  table.insert(t.zones[12].cards, card('Michigan Southern'))           -- PR bought Michigan Southern
  t.world.timers[1]()
  check(t.env.privateOwners[13] == 3 and t.env.privateOwners[14] == 12, 'owners found from the private cards')

  t.env.entityButtonPress13()
  type(t, '50')
  local split = button(t.bank, 'payFullButton')
  check(split.label == '[b]SPLIT 50/50[/b]\nSeat 3 $25, B4 $25', 'one button with the result: ' .. split.label)
  check(button(t.bank, 'payHalfButton').width == 0 and button(t.bank, 'WithholdButton').width == 0, 'no other choice')

  local bank, logSize = treasury(t, 15), #t.env.gameLog
  t.env.payFullDividends(nil, 'Red')
  check(treasury(t, 3) == 25 and treasury(t, 13) == 25, 'splits $50 into $25 + $25')
  check(treasury(t, 15) == bank - 50, 'bank pays the whole run')
  check(#t.env.gameLog == logSize + 1 and t.env.gameLog[1]:find('B4 ran $50: $25 to Seat 3, $25 to B4', 1, true) ~= nil, 'one log line: ' .. t.env.gameLog[1])
  check(t.env.selected == 13, 'B4 stays selected')
  type(t, '0'); t.env.payFullDividends(nil, 'Red')
  check(treasury(t, 13) == 25, 'a $0 run splits nothing')

  t.env.resetOperations(); t.env.entityButtonPress14()
  type(t, '40')
  check(split.label == '[b]SPLIT 50/50[/b]\nMS belongs to PR', 'a short reason on the button: ' .. split.label)
  t.env.payFullDividends(nil, 'Red')
  check(treasury(t, 14) == 0, 'Michigan Southern owned by PR is not paid')
  check(lastMessage(t):find('MS belongs to PR: its train now runs', 1, true) ~= nil, 'warning names the corporation: ' .. lastMessage(t))

  t.zones[12].cards = {}
  t.world.timers[1]()
  t.env.payHalfDividends(nil, 'Red')
  check(lastMessage(t):find('Nobody owns MS') ~= nil, 'unowned independent warns: ' .. lastMessage(t))
end


do -- starting treasury, purchase by a corporation and phase III
  local t = setupTable()
  tick(t) -- first refresh only records where the cards are
  local bank = treasury(t, 15)

  table.insert(t.zones[3].cards, card('Big 4'))
  tick(t)
  check(treasury(t, 13) == 0, 'not funded before the card stays on the board')
  tick(t)
  check(treasury(t, 13) == 40 and treasury(t, 15) == bank - 40, 'Big 4 gets $40 from the bank when a player gets it')
  check(t.env.gameLog[1]:find('Transferred %$40 from BANK to B4') ~= nil, 'funding is logged: ' .. t.env.gameLog[1])
  local function tokenCalls()
    local names = {}
    for _, c in ipairs(t.world.setupCalls) do if c.name == 'placeIndependentToken' then table.insert(names, c.playerCount) end end
    return names
  end
  check(#tokenCalls() == 1 and tokenCalls()[1] == 'Big 4', 'the Big 4 token goes on the map when it is funded')
  removeCard(t.zones[3], 'Big 4'); tick(t, 2)
  table.insert(t.zones[2].cards, card('Big 4')); tick(t, 2)
  check(treasury(t, 13) == 40, 'Big 4 is funded only once, even if it changes hands')
  check(#tokenCalls() == 1, 'the token is placed only once')

  local held = card('Michigan Southern'); held.held_by_color = 'Red'
  table.insert(t.zones[12].cards, held); tick(t, 3)
  check(t.env.independents[14].status == 'open' and t.env.privateOwners[14] == nil, 'a card held over a board is ignored')
  t.zones[12].cards = {}

  table.insert(t.zones[1].cards, card('Michigan Southern')); tick(t, 2)
  check(treasury(t, 14) == 60, 'Michigan Southern gets $60')
  t.env.entityButtonPress14(); type(t, '40')
  t.env.payHalfDividends(nil, 'Red')
  check(treasury(t, 14) == 80, 'Michigan Southern keeps half of a $40 run')

  removeCard(t.zones[1], 'Michigan Southern')
  table.insert(t.zones[12].cards, card('Michigan Southern')); tick(t, 2)
  check(treasury(t, 14) == 0 and treasury(t, 12) == 80, 'PR gets the $80 treasury when it buys Michigan Southern')
  check(t.env.independents[14].status == 'bought' and t.env.independents[14].boughtBy == 12, 'Michigan Southern marked as bought by PR')
  check(plain(t.privates[14], 'statusLabel') == 'BOUGHT BY PR', 'MS board says BOUGHT BY PR')
  check(t.env.gameLog[1] == (#t.env.gameLog) .. ' - PR bought MS', 'purchase logged: ' .. t.env.gameLog[1])
  t.env.entityButtonPress14(); type(t, '40')
  t.env.payHalfDividends(nil, 'Red')
  check(lastMessage(t):find('MS was bought by PR') ~= nil, 'a bought independent is not paid: ' .. lastMessage(t))
  t.env.resetOperations()

  bank = treasury(t, 15)
  toPhase(t, 3)
  check(t.env.independents[13].status == 'closed' and treasury(t, 13) == 0, 'Big 4 closes at phase III')
  check(treasury(t, 15) == bank + 40, 'its $40 goes back to the bank')
  check(t.env.independents[14].status == 'bought', 'bought Michigan Southern is not closed')
  check(plain(t.privates[13], 'statusLabel') == 'CLOSED', 'Big 4 board says CLOSED')
  t.env.entityButtonPress13(); type(t, '40')
  t.env.payHalfDividends(nil, 'Red')
  check(lastMessage(t):find('B4 is closed') ~= nil, 'a closed independent is not paid')

  local saved = t.env.onSave()
  local t2 = setupTable()
  t2.env.onLoad(saved); tick(t2)
  check(t2.env.independents[13].status == 'closed' and t2.env.independents[14].boughtBy == 12 and t2.env.gamePhase == 3, 'independent state survives save and load')

  t.env.confirmNewGame() -- nothing pending: no effect
  t.env.buttonPressNewGame4(); t.env.confirmNewGame()
  check(t.env.independents[13].status == 'open' and not t.env.independents[13].funded and t.env.gamePhase == 1, 'new game resets the independents')
  check(plain(t.privates[13], 'statusLabel') == '', 'new game clears the board status')
end

do -- the markers of Boomtown, Steamboat and Meat Packing follow their card (Global moves them)
  local function markerCalls(t)
    local list = {}
    for _, c in ipairs(t.world.setupCalls) do
      if c.name == 'movePrivateMarkers' then table.insert(list, c.playerCount .. '>' .. c.autoDraft) end
    end
    return list
  end
  local t = setupTable(3)
  table.insert(t.zones[2].cards, card('Steamboat Company'))
  tick(t) -- first refresh only records where the cards are
  tick(t, 3)
  check(#markerCalls(t) == 0, 'a card already on a board when the game loads does not move its markers')

  table.insert(t.zones[1].cards, card('Boomtown'))
  tick(t)
  check(#markerCalls(t) == 0, 'markers wait until the card stays on the board')
  tick(t)
  check(#markerCalls(t) == 1 and markerCalls(t)[1] == 'Boomtown>dbf0d5', 'Boomtown markers go to seat 1: ' .. table.concat(markerCalls(t), ' '))
  tick(t, 3)
  check(#markerCalls(t) == 1, 'markers move once per new owner')

  removeCard(t.zones[1], 'Boomtown'); tick(t)
  table.insert(t.zones[12].cards, card('Boomtown')); tick(t, 2)
  check(markerCalls(t)[2] == 'Boomtown>8da37d', 'markers follow a card sold to PR')

  local held = card('Meat Packing Company'); held.held_by_color = 'Red'
  table.insert(t.zones[3].cards, held)
  table.insert(t.zones[16].cards, card('Meat Packing Company'))
  tick(t, 3)
  check(#markerCalls(t) == 2, 'a card held over a board or on the stock market moves no markers')
  removeCard(t.zones[12], 'Boomtown'); tick(t, 3)
  check(#markerCalls(t) == 2, 'a card taken off a board moves no markers')

  t.env.setDraftRunning({true})
  table.insert(t.zones[3].cards, card('Tunnel Blasting Company'))
  t.zones[3].cards = {card('Meat Packing Company')}
  tick(t, 3)
  check(#markerCalls(t) == 2, 'no markers move during the draft')
  t.env.setDraftRunning({false})
  tick(t, 2)
  check(markerCalls(t)[3] == 'Meat Packing Company>78805b', 'after the draft reveal the markers go to the buyer')
end

do -- private income at the start of each operating round (rules 4.2A, 6.1A)
  local t = setupTable(3)
  tick(t)
  local bank = treasury(t, 15)
  t.env.buttonPressPrivateIncome(nil, 'Red')
  check(lastMessage(t):find('No private company with income') ~= nil, 'no privates on the boards: nothing to pay: ' .. lastMessage(t))

  table.insert(t.zones[1].cards, card('Lake Shore Line'))
  table.insert(t.zones[1].cards, deck({'Steamboat Company', 'PR Share'}))
  table.insert(t.zones[2].cards, card('Tunnel Blasting Company'))
  table.insert(t.zones[2].cards, card('Big 4'))           -- independent: no income
  table.insert(t.zones[2].cards, card('Mail Contract'))   -- $0 income
  table.insert(t.zones[12].cards, card('Boomtown'))       -- owned by PR
  table.insert(t.zones[16].cards, card('Ohio & Indiana')) -- on the stock market: nobody's
  local held = card('Michigan Central'); held.held_by_color = 'Red'
  table.insert(t.zones[3].cards, held)                    -- held over a board: ignored
  tick(t)
  local tooltip = button(t.bank, 'privateIncomeButton').tooltip
  check(tooltip:find('Seat 1 $25 (Lake Shore Line $15, Steamboat Company $10)', 1, true) ~= nil, 'tooltip shows Seat 1 income: ' .. tooltip)
  check(tooltip:find('Seat 2 $20 (Tunnel Blasting Company $20)', 1, true) ~= nil, 'tooltip shows Seat 2 income')
  check(tooltip:find('PR $10 (Boomtown $10)', 1, true) ~= nil, 'tooltip shows PR income')

  local before = {treasury(t, 1), treasury(t, 2), treasury(t, 3), treasury(t, 12), treasury(t, 13)}
  t.env.buttonPressPrivateIncome(nil, 'Red')
  check(treasury(t, 1) == before[1] + 25, 'Seat 1 gets $15 + $10, also from a card in a deck')
  check(treasury(t, 2) == before[2] + 20, 'Seat 2 gets $20; Big 4 and Mail Contract pay nothing')
  check(treasury(t, 3) == before[3], 'a card held over a board pays nothing')
  check(treasury(t, 12) == before[4] + 10, 'a private owned by a corporation pays the corporation')
  check(treasury(t, 13) == before[5], 'the independent itself is not paid')
  check(treasury(t, 15) == bank - 55, 'the bank pays $55 in all')
  check(t.env.gameLog[1]:find('Private income: Seat 1 $25, Seat 2 $20, PR $10', 1, true) ~= nil, 'income is logged: ' .. t.env.gameLog[1])
  local told = false
  for _, m in ipairs(t.world.messages) do if m:find('Seat 1: you may assign the Steamboat port marker', 1, true) then told = true end end
  check(told, 'the Steamboat owner is reminded to assign the port marker')

  -- A second click before any railroad pays out asks for confirmation
  t.env.buttonPressPrivateIncome(nil, 'Red')
  check(treasury(t, 15) == bank - 55, 'second click does not pay yet')
  check(label(t.bank, 'privateIncomeButton') == 'PAY INCOME AGAIN?', 'button asks to confirm')
  check(lastMessage(t):find('already paid', 1, true) ~= nil, 'warns that income was already paid')
  t.world.timers[#t.world.timers]()
  check(label(t.bank, 'privateIncomeButton') == 'PRIVATE INCOME', 'confirmation times out')
  t.env.buttonPressPrivateIncome(nil, 'Red')
  t.env.buttonPressPrivateIncome(nil, 'Red')
  check(treasury(t, 15) == bank - 110, 'confirming pays again')
  check(label(t.bank, 'privateIncomeButton') == 'PRIVATE INCOME', 'button back after confirming')

  -- NEW GAME while it asks: the confirmation is dropped
  t.env.buttonPressPrivateIncome(nil, 'Red')
  t.env.buttonPressNewGame(); t.env.cancelNewGame()
  t.env.buttonPressPrivateIncome(nil, 'Red')
  check(treasury(t, 15) == bank - 110 and label(t.bank, 'privateIncomeButton') == 'PAY INCOME AGAIN?', 'NEW GAME and back asks again')
  t.env.buttonPressNewGame(); t.env.cancelNewGame()

  -- After a railroad pays out, the next income needs only one click
  t.env.entityButtonPress12(); type(t, '50')
  t.env.withholdDividends(nil, 'Red')
  bank = treasury(t, 15)
  t.env.buttonPressPrivateIncome(nil, 'Red')
  check(treasury(t, 15) == bank - 55, 'one click pays after a railroad operated')

  local saved = t.env.onSave()
  check(saved.incomePaid == true, 'income state is saved')
  local t2 = setupTable(0)
  t2.env.onLoad(saved)
  check(t2.env.incomePaid == true, 'income state is loaded')

  -- Phase III: the privates are gone
  toPhase(t, 3)
  bank = treasury(t, 15)
  t.env.buttonPressPrivateIncome(nil, 'Red')
  check(treasury(t, 15) == bank and lastMessage(t):find('Phase III', 1, true) ~= nil, 'no income after phase III')

  -- Not before the game, nor during the draft
  local t3 = setupTable(0)
  t3.env.buttonPressPrivateIncome(nil, 'Red')
  check(lastMessage(t3):find('Select the number of players', 1, true) ~= nil, 'no income before the game is set up')
  local t4 = setupTable(3)
  table.insert(t4.zones[1].cards, card('Lake Shore Line'))
  t4.env.setDraftRunning({true})
  local seat1 = treasury(t4, 1)
  t4.env.buttonPressPrivateIncome(nil, 'Red')
  check(treasury(t4, 1) == seat1 and lastMessage(t4):find('draft', 1, true) ~= nil, 'no income during the draft')
  t4.env.buttonPressPrivateIncome(nil, 'Red')
  t4.env.setDraftRunning({false})
  t4.env.buttonPressPrivateIncome(nil, 'Red')
  check(treasury(t4, 1) == seat1 + 15, 'income paid after the draft')
  t4.env.buttonPressNewGame3(); t4.env.confirmNewGame()
  check(t4.env.incomePaid == false, 'a new game resets the income state')
end

do -- saves from before v0.17: state guessed from the table, no money moved
  local t = setupTable()
  local saved = t.env.onSave()
  saved.independents, saved.gamePhase = nil, nil
  local t2 = setupTable()
  table.insert(t2.zones[2].cards, card('Big 4'))
  table.insert(t2.zones[11].cards, card('Michigan Southern'))
  t2.env.onLoad(saved); tick(t2, 3)
  check(t2.env.independents[13].funded and treasury(t2, 13) == 0, 'old save: Big 4 on a player board counts as funded, no money given')
  check(t2.env.independents[14].status == 'bought' and t2.env.independents[14].boughtBy == 11, 'old save: Michigan Southern on NY counts as bought')
end

do -- new game needs confirmation
  local t = setupTable()
  transfer(t, 1, 2, '100')
  check(label(t.bank, 'buttonPressNewGame3') == '' and button(t.bank, 'buttonPressNewGame3').width == 0, 'no player buttons during a game')
  t.env.buttonPressNewGame()
  check(label(t.bank, 'buttonPressNewGame3') == '3 Players' and label(t.bank, 'confirmNewGameNo') == 'CANCEL', 'NEW GAME shows the numbers of players')
  check(button(t.bank, 'privateIncomeButton').width == 0 and label(t.bank, 'newGameButton') == '', 'in place of PRIVATE INCOME and NEW GAME')
  t.env.cancelNewGame()
  check(button(t.bank, 'privateIncomeButton').width > 0 and label(t.bank, 'buttonPressNewGame3') == '', 'CANCEL goes back')
  t.env.buttonPressNewGame()
  t.env.buttonPressNewGame3()
  check(treasury(t, 1) == 500, 'clicking 3 Players does not reset yet')
  check(label(t.bank, 'confirmNewGameYes') == 'YES' and label(t.bank, 'confirmNewGameNo') == 'NO' and label(t.bank, 'buttonPressNewGame3') == '', 'YES/NO replace the player buttons')
  t.env.cancelNewGame()
  check(treasury(t, 1) == 500 and label(t.bank, 'newGameButton') == 'NEW GAME', 'NO keeps the game')
  t.env.buttonPressNewGame(); t.env.buttonPressNewGame3()
  t.env.confirmNewGame()
  check(treasury(t, 3) == 400 and treasury(t, 15) == 5300, '3 player game after YES')
  check(label(t.bank, 'confirmNewGameYes') == '' and label(t.bank, 'newGameButton') == 'NEW GAME', 'YES button hidden again')
end

do -- long log lines wrap to fit the Bank, and pages count display lines
  local t = setupTable()
  t.env.gameLog = {}
  t.env.insertToLog('No seating draw: 1 player seated for a 3 player game; play order is the seat order, Priority Deal to a random seat')
  local text = logText(t)
  local count = 0
  for line in text:gmatch('[^\n]*%S[^\n]*') do   -- without the padding
    count = count + 1
    check(#line <= t.env.LOG_LINE_WIDTH, 'log line fits: ' .. line)
    if count > 1 then check(line:sub(1, 6) == t.env.LOG_INDENT, 'continuation is indented: ' .. line) end
  end
  check(count == 3, 'long entry takes 3 lines, got ' .. count)
  check(text:find('random seat', 1, true) ~= nil, 'no words lost')
  for i = 1, 10 do t.env.insertToLog('Removed Tunnel Blasting Company (blue square group) number ' .. i) end
  for page = 1, 6 do
    t.env.updateLog(page)
    local lines = 0
    for _ in logText(t):gmatch('[^\n]*%S[^\n]*') do lines = lines + 1 end
    check(lines <= t.env.LOG_LINES_PER_PAGE, 'page ' .. page .. ' has at most 9 lines, got ' .. lines)
  end
end

do -- log pages
  local t = setupTable()
  t.env.gameLog = {}
  t.env.updateLog()
  check(label(t.bank, 'logPageLabel') == '1 / 1', 'empty log shows page 1 / 1')
  check(logText(t):find('%S') == nil, 'empty log text')
  for i = 1, 30 do t.env.insertToLog('line ' .. i) end
  check(label(t.bank, 'logPageLabel') == '1 / 4', '30 lines make 4 pages')
  for _ = 1, 5 do t.env.nextLogPage() end
  check(label(t.bank, 'logPageLabel') == '4 / 4', 'next stops at the last page')
  check(select(2, label(t.bank, 'gameLogLabel'):gsub('line', '')) == 3, 'last page has 3 lines')
  check(select(2, label(t.bank, 'gameLogLabel'):gsub('\n', '')) == 9, 'padded to 9 lines and the ruler, so the text stays in place')
  for _ = 1, 5 do t.env.prevLogPage() end
  check(label(t.bank, 'logPageLabel') == '1 / 4', 'prev stops at page 1')
end

do -- loading a save keeps money and log
  local t = setupTable()
  transfer(t, 1, 2, '100')
  local saved = t.env.onSave()
  local t2 = setupTable()
  t2.env.onLoad(saved)
  check(treasury(t2, 1) == 500 and #t2.env.gameLog == 5, 'state survives save and load')
end

do -- the first new game sets up the table through Global; later ones do not
  local t = setupTable(0)
  t.env.newGame(3)
  check(#t.world.setupCalls == 1 and t.world.setupCalls[1].name == 'setupTable' and t.world.setupCalls[1].playerCount == 3, 'setup called once with 3 players')
  check(treasury(t, 1) == 400 and treasury(t, 15) == 6500 - 1200, 'money set before the setup runs')
  -- Global reports its steps as they happen
  t.env.setupLog({'Removed C&O: grey token on its home, Huntington'})
  t.env.setupRemoved({'C&O'})
  t.env.setupRemoved({'Seat 4'})
  t.env.setupRemoved({'Seat 5'})
  check(t.env.gameLog[1]:find('Removed C&O', 1, true) ~= nil, 'setup line is the newest log line, got ' .. tostring(t.env.gameLog[1]))
  check(button(t.bank, 'entityButton7').width == 0, 'C&O button disabled after removal')
  check(button(t.bank, 'entityButton4').width == 0 and button(t.bank, 'entityButton5').width == 0, 'unused seat buttons disabled')
  check(button(t.bank, 'entityButton6').width == 640, 'B&O button works')
  check(button(t.bank, 'entityButton3').width == 640, 'seat 3 button works')
  local saved = t.env.onSave()
  local t2 = setupTable(0)
  t2.env.onLoad(saved)
  check(button(t2.bank, 'entityButton7').width == 0 and button(t2.bank, 'entityButton5').width == 0, 'removed seat and corporation stay disabled after load')
  check(button(t2.bank, 'entityButton8').width == 640, 'other corporations enabled after load')
  t.env.askNewGame(4); t.env.confirmNewGame()
  local setups = 0
  for _, call in ipairs(t.world.setupCalls) do if call.name == 'setupTable' then setups = setups + 1 end end
  check(setups == 1, 'a later new game does not set up the table again')
  check(t.world.setupCalls[#t.world.setupCalls].name == 'moveRoundMarker' and t.world.setupCalls[#t.world.setupCalls].playerCount == 1,
    'a later new game puts the Round marker back on the Stock Round')
  check(button(t.bank, 'entityButton7').width == 0, 'removed corporation stays disabled after a later new game')
  check(treasury(t, 15) == 7500 - 1600, 'later new game still resets the money')
end

do -- the automatic draft can be switched off before the game starts
  local t = setupTable(0)
  check(button(t.bank, 'autoDraftButton').label == 'Auto draft: ON' and button(t.bank, 'autoDraftButton').width > 0, 'auto draft switch shown, ON')
  t.env.toggleAutoDraft()
  check(button(t.bank, 'autoDraftButton').label == 'Auto draft: OFF', 'draft switch shows OFF')
  check(lastMessage(t):find('Automatic draft OFF', 1, true) ~= nil, 'draft switch is announced')
  local saved = t.env.onSave()
  local t2 = setupTable(0)
  t2.env.onLoad(saved)
  check(button(t2.bank, 'autoDraftButton').label == 'Auto draft: OFF', 'draft switch survives save and load')
  t.env.toggleAutoSetup()
  check(button(t.bank, 'autoDraftButton').width == 0, 'no draft switch without the automatic setup')
  t.env.toggleAutoDraft()
  check(t.env.autoDraft == false, 'draft switch does nothing without the automatic setup')
  t.env.toggleAutoSetup()
  check(button(t.bank, 'autoDraftButton').width > 0, 'draft switch back with the automatic setup')
  t.env.askNewGame(3); t.env.confirmNewGame()
  local call = t.world.setupCalls[#t.world.setupCalls]
  check(call ~= nil and call.autoDraft == false, 'the Bank tells the setup the draft is off')
  check(button(t.bank, 'autoDraftButton').width == 0, 'draft switch hidden once the game starts')
  t.env.toggleAutoDraft()
  check(t.env.autoDraft == false, 'draft switch does nothing once the game started')
end

do -- automatic setup can be switched off: then only the money is set up
  local t = setupTable(0)
  check(button(t.bank, 'autoSetupButton').label == 'Auto setup: ON' and button(t.bank, 'autoSetupButton').width > 0, 'auto setup switch shown, ON')
  t.env.toggleAutoSetup()
  check(button(t.bank, 'autoSetupButton').label == 'Auto setup: OFF', 'switch shows OFF')
  check(lastMessage(t):find('Automatic setup OFF', 1, true) ~= nil, 'switching is announced')
  local saved = t.env.onSave()
  local t2 = setupTable(0)
  t2.env.onLoad(saved)
  check(button(t2.bank, 'autoSetupButton').label == 'Auto setup: OFF', 'switch survives save and load')
  t.env.askNewGame(3)
  check(#t.world.setupCalls == 0, 'no table setup when switched off')
  check(treasury(t, 1) == 400 and treasury(t, 15) == 6500 - 1200, 'money still set up')
  check(t.env.gameLog[1]:find('Automatic setup off', 1, true) ~= nil, 'log says the table is left to the players')
  check(button(t.bank, 'autoSetupButton').width == 0, 'switch hidden once the game starts')
  check(label(t.bank, 'newGameLabel') == '', 'label gone once the game starts')
  t.env.toggleAutoSetup()
  check(t.env.autoSetup == false, 'switch does nothing once the game started')
  check(button(t.bank, 'autoDraftButton').width == 0, 'draft switch hidden once the game starts')
  t.env.askNewGame(4)
  check(button(t.bank, 'autoSetupButton').width == 0, 'switch stays hidden while confirming a new game')
  t.env.cancelNewGame()
  check(button(t.bank, 'autoSetupButton').width == 0, 'switch stays hidden after cancelling')
end

----------------------------------------------------------------------------
-- Global.lua: table setup
----------------------------------------------------------------------------

local function addPiece(world, guid, x, z)
  local p = {guid = guid, position = vec(x or 0, 1, z or 0), rotation = vec(0, 180, 0), destroyed = false}
  function p.getPosition() return p.position end
  function p.setPosition(v) p.position = vec(v[1], v[2], v[3]) end
  function p.setRotation(v) p.rotation = vec(v[1], v[2], v[3]) end
  function p.setColorTint(c) p.tint = c end
  function p.setPositionSmooth(v)
    p.position = vec(v[1], v[2], v[3])
    world.moveTick = (world.moveTick or 0) + 1
    p.movedAt = world.moveTick
    p.maxY = math.max(p.maxY or 0, v[2])
    if not p.locked then p.movedUnlocked = true end
  end
  function p.setLock(v) p.locked = v end
  function p.getLock() return p.locked == true end
  function p.call(name, parameters) if name == 'setPlayerName' then p.playerName = parameters[1] or false end end
  function p.setRotationSmooth(v) p.rotation = vec(v[1], v[2], v[3]) end
  function p.destruct() p.destroyed = true; world.objects[guid] = nil end
  function p.setName(n) p.name = n end
  world.objects[guid] = p
  return p
end

-- A world with every piece Global.lua names, as simple fake objects
local function setupWorld()
  local world = newWorld()
  world.groups = {}
  local function piece(guid, x, z) return addPiece(world, guid, x, z) end
  local g = loadScript('Global.lua', nil, world)
  local env = g.env
  -- The draft has its own tests: here only record that it starts
  env.startDraft = function(playerCount) world.draftStarted = playerCount end
  local bag = piece(env.REMOVED_BAG, -34.75, -16.5)
  bag.contents = {}
  local bank = piece(env.BANK)
  bank.lines, bank.removed = {}, {}
  function bank.call(name, parameters)
    if name == 'setupLog' then table.insert(bank.lines, parameters[1]) end
    if name == 'setupRemoved' then table.insert(bank.removed, parameters[1]) end
  end
  world.bank = bank
  function bag.putObject(o)
    table.insert(bag.contents, o.guid)
    world.objects[o.guid] = nil
  end
  -- charters in the full grid, with their shares and tokens on them
  for slot, name in ipairs(env.CHARTER_ORDER) do
    local c = env.CORPORATIONS[name]
    local x, z = env.CHARTER_COLUMNS[(slot - 1) % 2 + 1], env.CHARTER_ROW0_Z - math.floor((slot - 1) / 2) * env.CHARTER_PITCH
    piece(c.charter, x, z)
    piece(c.shares, x + 2, z)
    for i, guid in ipairs(c.tokens) do piece(guid, x - 4 + i, z + 1.5) end
    for _, guid in ipairs({c.zone, c.supply}) do piece(guid) end
  end
  for column, independent in ipairs(env.INDEPENDENT_BOARDS) do
    local x, z = env.CHARTER_COLUMNS[column], env.CHARTER_ROW0_Z - 4 * env.CHARTER_PITCH
    piece(independent.board, x, z)
    piece(independent.train, x - 3, z - 1.5)
    piece(independent.token, x - 4, z + 1.5)
  end
  local x = 0
  for _, name in ipairs(env.GROUP_ROW) do
    x = x + 1
    local p = env.PRIVATES[name]
    piece(p.card, x * 10, -14.68)
    for _, guid in ipairs(p.tokens or {}) do piece(guid, x * 10, -16.4) end
  end
  for _, name in ipairs(env.ALWAYS_IN) do piece(env.PRIVATES[name].card, 0, -11.74) end
  for _, guid in ipairs(env.PLAYER_CARDS) do piece(guid) end
  piece(env.PRIORITY_DEAL)
  for i, guid in ipairs(env.SEAT_BOARDS) do piece(guid, (i - 3) * 21.3, -27.57) end
  for _, guid in ipairs(env.SEAT_ZONES) do piece(guid) end
  -- Players: hands of the seat colors, and who sits where (world.seated[color] = name).
  -- changeColor fails if the color is taken, like TTS. getHandTransform returns a copy.
  world.hands, world.seated = {}, {}
  for i, color in ipairs(env.SEAT_COLORS) do
    world.hands[color] = {position = vec((i - 3) * 21.3, 1, -27.57), rotation = vec(0, 0, 0), scale = vec(1, 1, 1)}
  end
  world.getSeatedPlayers = function()
    local list = {}
    for color in pairs(world.seated) do table.insert(list, color) end
    table.sort(list)
    return list
  end
  world.Player = setmetatable({}, {__index = function(_, color)
    return {
      color = color, steam_name = world.seated[color],
      getHandTransform = function()
        local h = world.hands[color]
        if h == nil then return nil end
        return {position = vec(h.position.x, h.position.y, h.position.z), rotation = h.rotation, scale = h.scale}
      end,
      setHandTransform = function(t) world.hands[color] = t end,
      changeColor = function(target)
        local name = world.seated[color]
        if name == nil or world.seated[target] ~= nil then return false end
        world.seated[target], world.seated[color] = name, nil
        return true
      end,
    }
  end})
  local counts = env.TRAIN_COUNTS[5]
  for phase, guid in ipairs(env.TRAIN_DECKS) do
    local d = piece(guid)
    d.quantity = counts[phase]
    function d.getQuantity() return d.quantity end
    function d.takeObject(p)
      d.quantity = d.quantity - 1
      local card = piece(guid .. '-' .. d.quantity)
      p.callback_function(card)
    end
  end
  world.Wait = {frames = function(fn) fn() end, time = function(fn) fn() end}
  world.ui = {}
  world.UI = {
    setAttribute = function(id, key, value) world.ui[id] = world.ui[id] or {}; world.ui[id][key] = value end,
    setValue = function(id, value) world.ui[id] = world.ui[id] or {}; world.ui[id].value = value end,
  }
  world.getAllObjects = function()
    local list = {}
    for _, d in ipairs(world.groups) do table.insert(list, d) end
    return list
  end
  world.group = function(objects)
    local deck = {cards = objects, shuffled = false, type = 'Deck'}
    function deck.getPosition() return objects[1].position end
    function deck.setName(n) deck.name = n end
    function deck.shuffle() deck.shuffled = true end
    table.insert(world.groups, deck)
    return {deck}
  end
  return world, env, bag
end

local function bagHas(bag, guid)
  for _, g in ipairs(bag.contents) do if g == guid then return true end end
  return false
end

local function countIn(bag, list)
  local n = 0
  for _, guid in ipairs(list) do if bagHas(bag, guid) then n = n + 1 end end
  return n
end

-- Big 4 and Michigan Southern tokens on their printed homes (rule 3.23)
local function independentTokensHome(world, env)
  for _, independent in ipairs(env.INDEPENDENT_BOARDS) do
    local token = world.objects[independent.token]
    if token == nil or math.abs(token.position.x - independent.home[1]) > 0.03
      or math.abs(token.position.z - independent.home[2]) > 0.03 or token.position.y ~= env.MAP_Y then
      return false
    end
  end
  return true
end

for _, playerCount in ipairs({2, 3, 4, 5}) do
  for seed = 1, 20 do
    math.randomseed(seed)
    local world, env, bag = setupWorld()
    env.os = {}  -- no os.time: keep the test seed
    local report = env.setupTable({playerCount})
    local what = playerCount .. ' players, seed ' .. seed .. ': '
    local lines = world.bank.lines
    local function logged(text)
      for _, line in ipairs(lines) do if line:find(text, 1, true) then return line end end
      return nil
    end
    check(logged('missing') == nil, what .. 'no missing pieces')
    check(lines[1] == 'Setting up the table for ' .. playerCount .. ' players', what .. 'first line announces the setup')
    check(lines[#lines]:find('Table ready', 1, true) ~= nil, what .. 'last line says the table is ready')
    check(#world.messages == #lines, what .. 'every log line is also shown on screen')
    -- the tokens wait on their boards until a player owns the independent
    check(not independentTokensHome(world, env), what .. 'independent tokens stay on their boards')

    -- unused seats
    for seat = 1, 5 do
      local unused = seat > playerCount
      check(bagHas(bag, env.SEAT_BOARDS[seat]) == unused, what .. 'seat ' .. seat .. (unused and ' put away' or ' stays'))
      check((world.objects[env.SEAT_ZONES[seat]] == nil) == unused, what .. 'seat ' .. seat .. ' zone')
    end
    -- seats in play spread evenly over the table length, hands with them
    local pitch = 106.5 / playerCount
    for seat = 1, playerCount do
      local board = world.objects[env.SEAT_BOARDS[seat]]
      local expected = (seat - (playerCount + 1) / 2) * pitch
      check(math.abs(board.position.x - expected) < 0.001, what .. 'seat ' .. seat .. ' at x ' .. expected .. ', got ' .. board.position.x)
      check(math.abs(world.hands[env.SEAT_COLORS[seat]].position.x - expected) < 0.001, what .. 'hand ' .. seat .. ' follows its seat')
      check(board.position.z == -27.57, what .. 'seat ' .. seat .. ' stays on the table edge')
    end
    check(#world.bank.removed == (5 - playerCount) + #report.removed, what .. 'bank told about every removed seat and corporation')
    check((logged('Seats not in use') ~= nil) == (playerCount < 5), what .. 'unused seats logged')
    for _, name in ipairs(report.removedPrivates) do
      check(logged('Removed ' .. name) ~= nil, what .. name .. ' logged')
    end
    for _, name in ipairs(report.removed) do
      check(logged('Removed ' .. name .. ':') ~= nil, what .. name .. ' logged')
    end

    -- Second edition: four privates in each group.
    local perGroup = ({[2] = 2, [3] = 3, [4] = 2, [5] = 1})[playerCount]
    local function cards(names)
      local list = {}
      for _, n in ipairs(names) do table.insert(list, env.PRIVATES[n].card) end
      return list
    end
    check(countIn(bag, cards(env.ORANGE)) == perGroup, what .. 'orange privates removed')
    check(countIn(bag, cards(env.BLUE)) == perGroup, what .. 'blue privates removed')
    check(countIn(bag, cards(env.ALWAYS_IN)) == 0, what .. 'always-in privates stay')
    for _, name in ipairs({'Boomtown', 'Steamboat Company', 'Meat Packing Company'}) do
      local p = env.PRIVATES[name]
      check(countIn(bag, p.tokens) == (bagHas(bag, p.card) and 2 or 0), what .. name .. ' tokens go with the card')
    end

    -- corporations
    local removed = {}
    for _, name in ipairs(report.removed) do removed[name] = true end
    local expected = ({[2] = 2, [3] = 2, [4] = 1, [5] = 0})[playerCount]
    check(#report.removed == expected, what .. expected .. ' corporations removed')
    for name, c in pairs(env.CORPORATIONS) do
      if removed[name] then
        if playerCount ~= 2 then
          check(name == 'C&O' or name == 'ER' or name == 'PR', what .. name .. ' is a green diamond corporation')
        end
        check(bagHas(bag, c.charter) and bagHas(bag, c.shares) and bagHas(bag, c.supply), what .. name .. ' charter, shares and supply in the bag')
        check(world.objects[c.zone] == nil, what .. name .. ' zone removed')
        local home = world.objects[c.tokens[1]]
        check(home ~= nil and home.position.x == c.home[1] and home.position.z == c.home[2] and home.tint ~= nil,
          what .. name .. ' grey token on its home city')
        check(home.maxY >= env.CRUISE_Y and not home.movedUnlocked and not home.locked, what .. name .. ' home token crosses above the table, locked')
        local placed = playerCount == 2 and 2 or 1
        if playerCount == 2 then
          local block = world.objects[c.tokens[2]]
          check(block ~= nil and block.position.x == c.blocking[1] and block.position.z == c.blocking[2], what .. name .. ' blocking token')
        end
        check(countIn(bag, c.tokens) == #c.tokens - placed, what .. name .. ' other tokens in the bag')
      else
        check(not bagHas(bag, c.charter) and world.objects[c.zone] ~= nil, what .. name .. ' stays')
      end
    end
    if playerCount == 2 then
      local a, b = 0, 0
      for _, n in ipairs(env.TWO_PLAYER_GROUP_A) do if removed[n] then a = a + 1 end end
      for _, n in ipairs(env.TWO_PLAYER_GROUP_B) do if removed[n] then b = b + 1 end end
      check(a == 1 and b == 1, what .. 'one corporation from each two player group')
    end

    -- charters left fill the grid in order, with their pieces; independents right under them
    local slot = 0
    for _, name in ipairs(env.CHARTER_ORDER) do
      if not removed[name] then
        local c = env.CORPORATIONS[name]
        local x = env.CHARTER_COLUMNS[slot % 2 + 1]
        local z = env.CHARTER_ROW0_Z - math.floor(slot / 2) * env.CHARTER_PITCH
        local charter = world.objects[c.charter]
        check(charter.position.x == x and math.abs(charter.position.z - z) < 0.001, what .. name .. ' charter in grid slot ' .. slot)
        check(math.abs(world.objects[c.shares].position.x - (x + 2)) < 0.001 and math.abs(world.objects[c.shares].position.z - z) < 0.001, what .. name .. ' shares moved with the charter')
        for i, guid in ipairs(c.tokens) do
          local token = world.objects[guid]
          check(math.abs(token.position.x - (x - 4 + i)) < 0.001 and math.abs(token.position.z - (z + 1.5)) < 0.001, what .. name .. ' token ' .. i .. ' moved with the charter')
        end
        if charter.movedAt ~= nil then
          check(charter.maxY >= env.CRUISE_Y and not charter.movedUnlocked and not charter.locked, what .. name .. ' charter crosses above the table, locked, and ends unlocked')
          for _, guid in ipairs({c.shares, c.tokens[1]}) do
            local piece = world.objects[guid]
            check(piece.movedAt > charter.movedAt and piece.position.y > charter.position.y, what .. name .. ' pieces land on the charter after it moves')
            check(piece.maxY >= env.HOVER_Y and not piece.movedUnlocked and not piece.locked, what .. name .. ' pieces wait above it, locked, and end unlocked')
          end
        end
        slot = slot + 1
      end
    end
    local independentZ = env.CHARTER_ROW0_Z - math.ceil(slot / 2) * env.CHARTER_PITCH
    for column, independent in ipairs(env.INDEPENDENT_BOARDS) do
      local board = world.objects[independent.board]
      local x = env.CHARTER_COLUMNS[column]
      check(board.position.x == x and math.abs(board.position.z - independentZ) < 0.001, what .. 'independent ' .. column .. ' under the charters')
      check(math.abs(world.objects[independent.train].position.z - (independentZ - 1.5)) < 0.001, what .. 'independent ' .. column .. ' 2-train moved with it')
      check(math.abs(world.objects[independent.token].position.x - (x - 4)) < 0.001, what .. 'independent ' .. column .. ' token moved with it')
      if board.movedAt ~= nil then
        check(board.maxY >= env.CRUISE_Y and not board.movedUnlocked and not board.locked, what .. 'independent ' .. column .. ' crosses above the table, locked')
        for _, guid in ipairs({independent.train, independent.token}) do
          local piece = world.objects[guid]
          check(piece.movedAt > board.movedAt and piece.position.y > board.position.y, what .. 'independent ' .. column .. ' pieces land on it after it moves')
        end
      end
    end
    check((logged('Charters closed up') ~= nil) == (#report.removed > 0), what .. 'charter grid step logged when needed')

    -- trains
    -- printed on the map (3-5 players) and in the two player variant
    local rule = ({[2] = {5, 5, 3, 4}, [3] = {5, 4, 3, 6}, [4] = {6, 5, 4, 6}, [5] = {7, 6, 5, 6}})[playerCount]
    for phase, guid in ipairs(env.TRAIN_DECKS) do
      local deckObject = world.objects[guid]
      check(deckObject.quantity == rule[phase], what .. 'phase ' .. phase .. ' trains: ' .. deckObject.quantity)
    end

    -- priority deal and player cards / draft deck
    local prioritySeat = tonumber((logged('gets the Priority Deal') or ''):match('Seat (%d)'))
    check(prioritySeat ~= nil and prioritySeat >= 1 and prioritySeat <= playerCount, what .. 'priority deal to a seat in play')
    local pd = world.objects[env.PRIORITY_DEAL]
    check(prioritySeat ~= nil and pd.position.x == world.objects[env.SEAT_BOARDS[prioritySeat]].position.x, what .. 'priority deal in front of that seat')
    if playerCount == 2 then
      check(countIn(bag, env.PLAYER_CARDS) == 5, what .. 'no player cards with 2 players')
      check(#world.groups == 0, what .. 'no draft deck with 2 players')
      local xs = {}
      for _, name in ipairs(env.GROUP_ROW) do
        local card = world.objects[env.PRIVATES[name].card]
        if card ~= nil then table.insert(xs, card.position.x) end
      end
      check(#xs == 4 and math.abs(xs[1] + xs[4] - 2 * env.DRAFT_SPOT[1]) < 0.001, what .. 'kept privates centred in their row')
    else
      check(countIn(bag, env.PLAYER_CARDS) == 5 - playerCount, what .. 'extra player cards removed')
      -- The draft waits: the privates lie face up, nobody has a deck yet
      check(#world.groups == 0 and world.draftStarted == nil, what .. 'the draft waits for Start draft')
      check(env.draft.waiting == true and env.draft.active == false, what .. 'draft state is waiting')
      check(world.ui.draftStatus.active == 'true' and world.ui.draftStart.active == 'true', what .. 'Start draft is shown')
      check(world.ui.draftStatus.width == env.DRAFT_WAIT_WIDTH, what .. 'the panel is wide enough for two buttons')
      local xs = {}
      for _, name in ipairs(env.GROUP_ROW) do
        local card = world.objects[env.PRIVATES[name].card]
        if card ~= nil then table.insert(xs, card.position.x) end
      end
      check(#xs == 2 * (4 - perGroup) and math.abs(xs[1] + xs[#xs] - 2 * env.DRAFT_SPOT[1]) < 0.001, what .. 'privates in play close ranks under the map')
      check(env.onSave() ~= '', what .. 'the wait is saved')
      env.beginDraft()
      check(world.ui.draftStart.active == 'false' and world.ui.draftStatus.width == env.DRAFT_RUN_WIDTH, what .. 'Start draft goes away')
      env.beginDraft()   -- a second click does nothing
      check(#world.groups == 1, what .. 'one draft deck')
      local deckMade = world.groups[1]
      check(#deckMade.cards == 4 + 2 * (4 - perGroup) + playerCount, what .. 'draft deck size ' .. #deckMade.cards)
      check(deckMade.shuffled and deckMade.name == 'Private Draft', what .. 'draft deck shuffled and named')
      check(world.draftStarted == playerCount, what .. 'the draft starts after the setup')
      for _, c in ipairs(deckMade.cards) do
        check(c.rotation.z == 180, what .. 'draft cards face down')
      end
    end
  end
end

-- Seating draw: the seated players end up in seats 1 to N, in random order
for _, case in ipairs({
  {count = 3, start = {White = 'Ana', Pink = 'Bruno', Red = 'Carla'}},
  {count = 2, start = {Red = 'Ana', White = 'Bruno'}},
  {count = 5, start = {White = 'A', Red = 'B', Green = 'C', Yellow = 'D', Blue = 'E'}},
  {count = 4, start = {Orange = 'A', Brown = 'B', Teal = 'C', Purple = 'D'}},
}) do
  local orders = {}
  for seed = 1, 30 do
    math.randomseed(seed)
    local world, env = setupWorld()
    env.os = {}
    for color, name in pairs(case.start) do world.seated[color] = name end
    env.setupTable({case.count})
    local what = case.count .. ' seated players, seed ' .. seed .. ': '
    local names, order = {}, ''
    for seat = 1, case.count do
      local name = world.seated[env.SEAT_COLORS[seat]]
      check(name ~= nil, what .. 'seat ' .. seat .. ' has a player')
      if name ~= nil then names[name] = true; order = order .. name .. ' ' end
    end
    local kept = 0
    for _, name in pairs(case.start) do if names[name] then kept = kept + 1 end end
    check(kept == case.count, what .. 'every player got a seat')
    orders[order] = true
    local line
    for _, l in ipairs(world.bank.lines) do if l:find('Seating draw', 1, true) then line = l end end
    check(line ~= nil and line:find('Seat 1 ' .. tostring(world.seated.White), 1, true) ~= nil, what .. 'draw logged with the order, got ' .. tostring(line))
    local pd = world.objects[env.PRIORITY_DEAL]
    check(pd.position.x == env.seatX(1, case.count), what .. 'Priority Deal to seat 1')
  end
  local different = 0
  for _ in pairs(orders) do different = different + 1 end
  check(different > 1, case.count .. ' seated players: the draw gives different orders')
end

do -- wrong number of seated players: no draw, players stay, random Priority Deal
  math.randomseed(7)
  local world, env = setupWorld()
  env.os = {}
  world.seated = {White = 'Ana', Red = 'Bruno'}
  env.setupTable({3})
  check(world.seated.White == 'Ana' and world.seated.Red == 'Bruno', 'players stay when the count does not match')
  local found = false
  for _, l in ipairs(world.bank.lines) do if l:find('No seating draw: 2 of 3 players seated', 1, true) then found = true end end
  check(found, 'log explains why there is no seating draw')
end

----------------------------------------------------------------------------
-- Global.lua: private draft
----------------------------------------------------------------------------

-- A table ready for the draft: a face-down deck of privates and player cards on
-- the draft spot, seats, hands, a fake UI and a Bank that records payments.
local function draftWorld(playerCount, privates, seatedColors)
  local world = newWorld()
  world.Wait = {frames = function(fn) fn() end, time = function(fn) fn() end}
  world.loose = {}
  local g = loadScript('Global.lua', nil, world)
  local env = g.env
  env.os = {}

  local nextGuid = 0
  local function newCard(name)
    nextGuid = nextGuid + 1
    local c = {type = 'Card', name = name, guid = 'c' .. nextGuid, position = vec(0, 1, 0), rotation = vec(0, 90, 180)}
    function c.getGUID() return c.guid end
    function c.getName() return c.name end
    function c.getPosition() return c.position end
    function c.setPosition(v) c.position = vec(v[1], v[2], v[3]) end
    function c.setPositionSmooth(v) c.position = vec(v[1], v[2], v[3]) end
    function c.setLock(v) c.locked = v end
    function c.getLock() return c.locked == true end
    function c.setRotation(v) c.rotation = vec(v[1], v[2], v[3]) end
    world.objects[c.guid] = c
    return c
  end

  -- The deck: cards[1] is the top, cards[#cards] the bottom
  local function newDeck(cards)
    local d = {type = 'Deck', guid = 'deck' .. #cards .. nextGuid, cards = cards, position = vec(env.DRAFT_SPOT[1], 1, env.DRAFT_SPOT[2])}
    function d.getGUID() return d.guid end
    function d.getPosition() return d.position end
    function d.getQuantity() return #d.cards end
    function d.setPositionSmooth(v) d.position = vec(v[1], v[2], v[3]) end
    function d.setLock(v) d.locked = v end
    function d.getLock() return d.locked == true end
    function d.getObjects()
      local list = {}
      for _, c in ipairs(d.cards) do table.insert(list, {name = c.name, guid = c.guid}) end
      return list
    end
    local function collapse()
      if #d.cards == 1 then
        local last = d.cards[1]
        d.cards, d.remainder = {}, last
        last.position = vec(env.DRAFT_SPOT[1], 1, env.DRAFT_SPOT[2])
        world.loose[d], world.loose[last] = nil, true
      end
    end
    function d.takeObject(p)
      local index = p.top == false and #d.cards or 1
      if p.guid ~= nil then
        for i, c in ipairs(d.cards) do if c.guid == p.guid then index = i end end
        world.rescued = (world.rescued or 0) + 1
      end
      local c = table.remove(d.cards, index)
      c.position = vec(p.position[1], p.position[2], p.position[3])
      if p.rotation then c.rotation = vec(p.rotation[1], p.rotation[2], p.rotation[3]) end
      world.loose[c] = true
      world.taken = (world.taken or 0) + 1
      collapse()
      return c
    end
    function d.putObject(c)
      table.insert(d.cards, 1, c)
      world.loose[c] = nil
      world.returnedFaceDown = (world.returnedFaceDown ~= false) and c.rotation.z == 180
    end
    world.loose[d] = true
    world.objects[d.guid] = d
    for _, c in ipairs(cards) do world.loose[c] = nil end
    return d
  end
  world.getAllObjects = function()
    local list = {}
    for o in pairs(world.loose) do table.insert(list, o) end
    return list
  end
  -- As in TTS: a card inside a deck has no object of its own
  local plainGet = world.getObjectFromGUID
  world.getObjectFromGUID = function(guid)
    for o in pairs(world.loose) do
      if o.type == 'Deck' then
        for _, c in ipairs(o.cards) do if c.guid == guid then return nil end end
      end
    end
    return plainGet(guid)
  end
  world.group = function(objects)
    local cards = {}
    for i = #objects, 1, -1 do table.insert(cards, objects[i]) end
    return {newDeck(cards)}
  end

  local cards = {}
  for _, name in ipairs(privates) do table.insert(cards, newCard(name)) end
  for i = 1, playerCount do table.insert(cards, newCard('Player Card ' .. i)) end
  world.deck = newDeck(env.shuffled(cards))

  addPiece(world, '92e068', -44, -7)
  addPiece(world, '45a20f', -34, -7)

  -- seats, bag, bank, players, UI
  for seat = 1, 5 do
    local b = {position = vec(env.seatX(seat, playerCount), 1.7, -27.57)}
    function b.getPosition() return b.position end
    function b.call(name, parameters) if name == 'setPlayerName' then b.playerName = parameters[1] or false end end
    world.objects[env.SEAT_BOARDS[seat]] = b
  end
  local bag = {contents = {}, position = vec(-34.75, 1, -16.5)}
  function bag.getPosition() return bag.position end
  function bag.putObject(o) table.insert(bag.contents, o); world.loose[o] = nil end
  world.objects[env.REMOVED_BAG] = bag
  world.bag = bag
  local bank = {paid = {}, running = {}, lines = {}}
  function bank.call(name, p)
    if name == 'draftPay' then table.insert(bank.paid, {seat = p[1], price = p[2], name = p[3]}); return true end
    if name == 'setDraftRunning' then table.insert(bank.running, p[1]) end
    if name == 'setupLog' then table.insert(bank.lines, p[1]) end
  end
  world.objects[env.BANK] = bank
  world.bank = bank
  world.seated = {}
  for _, color in ipairs(seatedColors) do world.seated[color] = color .. ' player' end
  world.getSeatedPlayers = function()
    local list = {}
    for color in pairs(world.seated) do table.insert(list, color) end
    table.sort(list)
    return list
  end
  world.Player = setmetatable({}, {__index = function(_, color)
    return {color = color, steam_name = world.seated[color],
      getHandTransform = function()
        local i = 0
        for k, c in ipairs(env.SEAT_COLORS) do if c == color then i = k end end
        return {position = vec(env.seatX(math.max(i, 1), playerCount), 1, -27.57), rotation = vec(0, 0, 0), scale = vec(1, 1, 1)}
      end}
  end})
  world.ui = {}
  world.UI = {
    setAttribute = function(id, key, value) world.ui[id] = world.ui[id] or {}; world.ui[id][key] = value end,
    setValue = function(id, value) world.ui[id] = world.ui[id] or {}; world.ui[id].value = value end,
  }
  return world, env
end

local function uiActive(world, id) return world.ui[id] ~= nil and world.ui[id].active == 'true' end

local IN_PLAY_3 = {'Big 4', 'Michigan Southern', 'Chicago and Western Indiana', 'Mail Contract', 'Meat Packing Company', 'Michigan Central'}

-- Plays a whole draft: choose(names, seat) returns the index of the card to keep;
-- auction(seat, price) returns true to buy. Returns the seats in turn order.
local function playDraft(world, env, choose, auction)
  local turns = {}
  for _ = 1, 200 do
    local d = env.draft
    if d == nil or not d.active then break end
    local seat = env.currentSeat()
    local color = env.colorForSeat(seat)
    if d.phase == 'pick' then
      check(uiActive(world, 'draftPanel') and world.ui.draftPanel.visibility == color, 'pick panel shown only to ' .. color)
      local names = {}
      for i, c in ipairs(d.dealt) do
        names[i] = c.name
        check(world.ui['draftPick' .. i].text:find(c.name, 1, true) == 1, 'button ' .. i .. ' names ' .. c.name)
        local info = world.ui['draftInfo' .. i]
        check(info ~= nil and info.active == 'true' and #info.value > 20, 'what ' .. c.name .. ' does is shown under it')
        if env.PRIVATE_INFO[c.name] then
          check(info.value == env.PRIVATE_INFO[c.name].text, c.name .. ' text as on the card')
          check(world.ui['draftPick' .. i].text:find('$' .. env.PRICES[c.name], 1, true) ~= nil, c.name .. ' button shows the price')
        end
      end
      table.insert(turns, {seat = seat, count = #d.dealt})
      for i, c in ipairs(d.dealt) do
        local card = world.objects[c.guid]
        for j = i + 1, #d.dealt do
          local other = world.objects[d.dealt[j].guid]
          check(math.abs(card.position.x - other.position.x) >= 3.1 or math.abs(card.position.z - other.position.z) >= 2.4, 'dealt cards lie apart')
        end
        check(card.rotation.z == 180, 'dealt cards face down')
        check(card.interactable == false and card.tooltip == false and card.hide_when_face_down == true, 'players cannot touch the dealt cards nor see their names')
        check(card.position.z < env.DRAFT_SPOT[2] - 2.2, 'dealt cards lie below the deck')
      end
      local sum = 0
      for _, c in ipairs(d.dealt) do sum = sum + world.objects[c.guid].position.x end
      check(math.abs(sum / #d.dealt - env.DRAFT_SPOT[1]) < 0.01, 'the row is centred on the deck')
      local pile = env.draftPile()
      check(pile == nil or pile.interactable == false, 'players cannot touch the draft deck')
      for _, picks in pairs(d.picks) do
        for _, pick in ipairs(picks) do check(world.objects[pick.guid].interactable == false and world.objects[pick.guid].tooltip == false, 'players cannot touch the picks nor see their names') end
      end
      env.draftPick(world.Player[color], nil, 'draftPick' .. choose(names, seat))
    elseif d.phase == 'auction' then
      check(uiActive(world, 'auctionPanel') and world.ui.auctionPanel.visibility == color, 'auction panel shown only to ' .. color)
      if auction(seat, d.auction.price) or d.auction.price == 0 then
        env.auctionBuy(world.Player[color])
      else
        env.auctionPass(world.Player[color])
      end
    else
      break
    end
  end
  return turns
end

local draftEndings = {auction = 0, blanks = 0}
for _, playerCount in ipairs({3, 4, 5}) do
  for seed = 1, 15 do
    math.randomseed(seed)
    local privates = ({[3] = IN_PLAY_3,
      [4] = {'Big 4', 'Michigan Southern', 'Chicago and Western Indiana', 'Mail Contract', 'Steamboat Company', 'Meat Packing Company', 'Lake Shore Line', 'Michigan Central'},
      [5] = {'Big 4', 'Michigan Southern', 'Chicago and Western Indiana', 'Mail Contract', 'Steamboat Company', 'Meat Packing Company', 'Tunnel Blasting Company', 'Lake Shore Line', 'Michigan Central', 'Ohio & Indiana'}})[playerCount]
    local seated = {}
    for i = 1, playerCount do seated[i] = ({'White', 'Red', 'Green', 'Yellow', 'Blue'})[i] end
    local world, env = draftWorld(playerCount, privates, seated)
    env.prioritySeat = seed % playerCount + 1
    local what = playerCount .. ' players, seed ' .. seed .. ': '
    env.startDraft(playerCount)
    check(world.bank.running[1] == true, what .. 'Bank told the draft runs')
    check(uiActive(world, 'draftStatus'), what .. 'status shown to everyone')

    -- even seeds: players keep a private when they can, a blank once they own 2;
    -- odd seeds: they take blanks first, so the last private goes to auction
    local owned = {}
    local turns = playDraft(world, env, function(names, seat)
      owned[seat] = owned[seat] or 0
      if seed % 2 == 1 then
        for i, n in ipairs(names) do if n:find('^Player Card') then return i end end
      end
      for i, n in ipairs(names) do
        if not n:find('^Player Card') and owned[seat] < 2 then owned[seat] = owned[seat] + 1; return i end
      end
      for i, n in ipairs(names) do if n:find('^Player Card') then return i end end
      owned[seat] = owned[seat] + 1
      return 1
    end, function(seat, price) return price <= 20 end)

    -- turn order: the seat before the Priority Deal, then reverse seat order
    local first = (env.prioritySeat - 2) % playerCount + 1
    check(turns[1].seat == first, what .. 'first turn is the seat before the Priority Deal, got ' .. turns[1].seat)
    for i = 2, #turns do
      check(turns[i].seat == (turns[i - 1].seat - 2) % playerCount + 1, what .. 'turns go in reverse seat order')
    end
    check(turns[1].count == playerCount + 2, what .. 'deals players + 2 cards')
    for _, t in ipairs(turns) do check(t.count <= playerCount + 2 and t.count >= 1, what .. 'deal size ' .. t.count) end

    -- every private ends with exactly one seat, paid once at its price
    check(env.draft.active == false and env.draft.phase == 'done', what .. 'draft finished')
    check(world.objects['92e068'].position.x == -44 and world.objects['45a20f'].position.x == -34,
      what .. 'the reveal leaves the tokens for the Bank to place')
    env.placeIndependentToken({'Big 4'})
    check(world.objects['45a20f'].position.x == -34, what .. 'only the named independent is placed')
    env.placeIndependentToken({'Michigan Southern'})
    for _, home in ipairs({
      {'92e068', -10.47, 1.42, 'Big 4 in Indianapolis'},
      {'45a20f', -3.02, 10.41, 'Michigan Southern in Detroit'},
    }) do
      local token = world.objects[home[1]]
      check(math.abs(token.position.x - home[2]) < 0.03 and math.abs(token.position.z - home[3]) < 0.03
        and token.position.y == env.MAP_Y, what .. home[4])
      check(token.tint == nil and not token.getLock(), what .. home[4] .. ' keeps its color and ends unlocked')
    end
    local paid = {}
    for _, p in ipairs(world.bank.paid) do
      check(paid[p.name] == nil, what .. p.name .. ' paid once')
      paid[p.name] = p
    end
    for _, name in ipairs(privates) do
      check(paid[name] ~= nil, what .. name .. ' bought')
      local auctioned = env.draft.auction ~= nil and env.draft.auction.name == name
      if paid[name] ~= nil and not auctioned then
        check(paid[name].price == env.PRICES[name], what .. name .. ' at its price')
      end
    end
    -- privates face up on their owner's seat board, player cards in the bag
    for seat = 1, playerCount do
      for _, pick in ipairs(env.draft.picks[seat]) do
        local c = world.objects[pick.guid]
        if pick.name:find('^Player Card') then
          local inBag = false
          for _, o in ipairs(world.bag.contents) do if o == c then inBag = true end end
          check(inBag, what .. pick.name .. ' to the bag')
        else
          check(c.rotation.z == 0 and math.abs(c.position.x - env.seatX(seat, playerCount)) < 4 and c.position.z < -25, what .. pick.name .. ' face up on seat ' .. seat)
          check(c.interactable == true and c.tooltip == true, what .. pick.name .. ' can be handled after the reveal')
        end
      end
    end
    check(world.bank.running[#world.bank.running] == false, what .. 'Bank resumes funding the independents')
    check(not uiActive(world, 'draftPanel') and not uiActive(world, 'auctionPanel') and not uiActive(world, 'draftStatus'), what .. 'panels closed')
    check(world.returnedFaceDown ~= false, what .. 'returned cards go back face down')
    if env.draft.auction ~= nil then draftEndings.auction = draftEndings.auction + 1 else draftEndings.blanks = draftEndings.blanks + 1 end
  end
end
check(draftEndings.auction > 0 and draftEndings.blanks > 0, 'simulated drafts end both ways: ' .. draftEndings.auction .. ' auctions, ' .. draftEndings.blanks .. ' without')

do -- dealt cards that TTS merged into a deck are still found
  math.randomseed(11)
  local world, env = draftWorld(3, IN_PLAY_3, {'White'})
  env.prioritySeat = 1
  env.startDraft(3)
  local first, second = world.objects[env.draft.dealt[1].guid], world.objects[env.draft.dealt[2].guid]
  local chosenName = env.draft.dealt[2].name
  local merged = world.group({first, second})[1]   -- the two cards stack into a deck where they lie
  merged.position = first.position
  check(env.getObjectFromGUID(second.guid) == nil, 'merged card has no object of its own')
  env.draftPick(world.Player['White'], nil, 'draftPick2')
  check(world.rescued ~= nil and world.rescued >= 1, 'the kept card is taken out of the deck it fell into')
  local pick = env.draft.picks[3][1]
  check(pick.name == chosenName and second.rotation.z == 180 and second.position.z < -18, 'the kept card goes face down to the pick spot')
end

do -- picks stay on the table, towards the middle
  for _, playerCount in ipairs({3, 4, 5}) do
    local world, env = draftWorld(playerCount, IN_PLAY_3, {'White'})
    env.draft = {playerCount = playerCount}
    for seat = 1, playerCount do
      for index = 1, 6 do
        local spot = env.pickSpotFor(seat, index)
        check(math.abs(spot[1]) < 52 and spot[3] < -19.2, playerCount .. ' players, seat ' .. seat .. ' pick ' .. index .. ' on the table, clear of the dealt row')
      end
    end
  end
end

do -- the seat boards show who sits in each colour, and follow colour changes
  local world, env = setupWorld()
  world.seated = {White = 'Ana', Green = 'Carla'}
  env.onLoad('')
  local function name(seat) return world.objects[env.SEAT_BOARDS[seat]].playerName end
  check(name(1) == 'Ana' and name(3) == 'Carla', 'seated players named on their boards')
  check(name(2) == false and name(4) == false, 'empty seats show no name')
  world.seated = {Red = 'Ana', Green = 'Carla'}
  env.onPlayerChangeColor('Red')
  check(name(1) == false and name(2) == 'Ana', 'the name follows a colour change')
  world.seated = {Green = 'Carla'}
  env.onPlayerDisconnect()
  check(name(2) == false, 'a player who leaves is taken off')
end

do -- a seat board put away is unlocked before it goes into the bag
  math.randomseed(4)
  local world, env, bag = setupWorld()
  env.os = {}
  for _, guid in ipairs(env.SEAT_BOARDS) do world.objects[guid].locked = true end
  local board5 = world.objects[env.SEAT_BOARDS[5]]
  env.setupTable({3})
  check(bagHas(bag, env.SEAT_BOARDS[5]) and board5.locked == false, 'seat 5 board in the bag, unlocked')
  check(world.objects[env.SEAT_BOARDS[1]].locked == true, 'boards in play stay locked')
end

do -- movePrivateMarkers: markers go onto their card, except markers on the map
  local world, env = setupWorld()
  local boomtown = env.PRIVATES['Boomtown']
  local cardPiece = world.objects[boomtown.card]
  cardPiece.position = vec(-12, 1.8, -27)   -- on seat 1's board
  local m1, m2 = world.objects[boomtown.tokens[1]], world.objects[boomtown.tokens[2]]
  m1.position = vec(5, 1, -16.4)            -- under the map, where the setup put it
  m2.position = vec(-5, 1.2, 10)            -- on the map: a player placed it
  env.movePrivateMarkers({'Boomtown', env.SEAT_BOARDS[1]})
  check(math.abs(m1.position.x - (-12 - 0.7)) < 0.01 and math.abs(m1.position.z - (-27 - 0.45)) < 0.01, 'marker goes onto its card')
  check(math.abs(m1.position.y - (1.8 + env.MARKER_LIFT)) < 0.01 and m1.locked ~= true, 'marker drops onto the card, unlocked')
  check(m1.maxY >= env.CRUISE_Y, 'marker crosses the table above everything')
  check(m2.position.x == -5 and m2.position.z == 10, 'a marker on the map stays there')

  -- The card inside a deck: the markers go to the board
  world.objects[boomtown.card] = nil
  m2.position = vec(30, 1, -16.4)
  local board = world.objects[env.SEAT_BOARDS[2]]
  board.position = vec(0, 1.7, -27.57)
  env.movePrivateMarkers({'Boomtown', env.SEAT_BOARDS[2]})
  check(math.abs(m2.position.x - 0.7) < 0.01 and math.abs(m2.position.z - (-27.57 - 0.45)) < 0.01, 'card in a deck: markers go to the board')

  env.movePrivateMarkers({'Tunnel Blasting Company', env.SEAT_BOARDS[1]})   -- no markers: nothing happens
  env.movePrivateMarkers({'Nothing', env.SEAT_BOARDS[1]})
  check(true, 'privates without markers are ignored')
end

do -- the draft waits after the setup: Draft by hand makes the deck; the wait survives a save
  math.randomseed(3)
  local world, env = setupWorld()
  env.os = {}
  env.setupTable({4})
  check(env.draft.waiting and #world.groups == 0, 'waiting for Start draft')
  local saved = env.onSave()
  env.stopDraft()
  check(#world.groups == 1 and world.groups[1].name == 'Private Draft', 'Draft by hand makes the deck')
  check(world.draftStarted == nil and env.draft == nil, 'Draft by hand starts no automatic draft')
  check(world.ui.draftStatus.active == 'false' and world.ui.draftStart.active == 'false', 'the panel closes')
  local told = false
  for _, line in ipairs(world.bank.lines) do if line:find('Draft by hand', 1, true) and line:find('past the table edge', 1, true) then told = true end end
  check(told, 'Draft by hand says where the hands are')
  env.beginDraft()
  check(world.draftStarted == nil and #world.groups == 1, 'Start draft does nothing after Draft by hand')

  local world2, env2 = setupWorld()
  env2.onLoad(saved)
  check(env2.draft.waiting and world2.ui.draftStart.active == 'true' and world2.ui.draftStatus.active == 'true', 'loading shows Start draft again')
  env2.beginDraft()
  check(world2.draftStarted == 4 and #world2.groups == 1, 'Start draft after loading starts the 4 player draft')
end

do -- placeHomeToken: the first token goes on the home city, once
  local world, env = setupWorld()
  local pr = env.CORPORATIONS.PR
  local token = world.objects[pr.tokens[1]]
  token.position = vec(-38, 1, 20)     -- on the charter
  env.placeHomeToken({'PR'})
  check(math.abs(token.position.x - pr.home[1]) < 0.01 and math.abs(token.position.z - pr.home[2]) < 0.01 and token.position.y == env.MAP_Y, 'PR token on Homewood')
  check(token.maxY >= env.CRUISE_Y, 'the token crosses above everything')
  local moved = token.movedAt
  env.placeHomeToken({'PR'})
  check(token.movedAt == moved, 'a token already on the map stays')
  env.placeHomeToken({'Nothing'})
  check(true, 'unknown corporation ignored')
end

do -- moveRoundMarker: the Round marker goes to the round's circle
  local world, env = setupWorld()
  local marker = addPiece(world, env.ROUND_MARKER, -5.62, -5.74)
  for round, spot in ipairs(env.ROUND_SPOTS) do
    env.moveRoundMarker({round})
    check(math.abs(marker.position.x - spot[1]) < 0.01 and math.abs(marker.position.z - spot[2]) < 0.01, 'marker on circle ' .. round)
  end
  -- The Stock Round spot is the one the layout uses
  check(math.abs(env.ROUND_SPOTS[1][1] - (-5.62)) < 0.1 and math.abs(env.ROUND_SPOTS[1][2] - (-5.74)) < 0.1, 'Stock Round circle matches layout.py')
  env.moveRoundMarker({9})
  check(true, 'an unknown round is ignored')
end

do -- setup with the automatic draft off: no draft, the log says how to draft by hand
  math.randomseed(2)
  local world, env = setupWorld()
  env.os = {}
  env.setupTable({4, false})
  check(world.draftStarted == nil, 'no automatic draft when it is off')
  local told = false
  for _, line in ipairs(world.bank.lines) do if line:find('draft the privates by hand', 1, true) and line:find('past the table edge', 1, true) then told = true end end
  check(told, 'the log says where the hands are')
  check(not independentTokensHome(world, env), 'draft by hand: independent tokens wait for an owner')
end

do -- every private has its card text, price and income
  local _, env = draftWorld(3, IN_PLAY_3, {'White'})
  local count = 0
  for name in pairs(env.PRICES) do
    count = count + 1
    local info = env.PRIVATE_INFO[name]
    check(info ~= nil and #info.text > 40 and (info.income ~= nil or info.price ~= nil), name .. ' has its card text and income')
    local label = env.cardInfo(name)
    check(label:find(name .. ': $' .. env.PRICES[name], 1, true) == 1, name .. ' label: ' .. label)
  end
  check(count == 12, 'twelve privates priced')
  check(env.cardInfo('Big 4') == 'Big 4: $100 ($40 + $60 debt)', 'Big 4 label: ' .. env.cardInfo('Big 4'))
  check(env.cardInfo('Mail Contract') == 'Mail Contract: $80, income $0', 'Mail Contract label')
  local _, blank = env.cardInfo('Player Card 2')
  check(blank:find('no private', 1, true) ~= nil, 'a player card says it buys nothing')
  -- The Bank pays the incomes from its own table: it must match the cards
  local t = setupTable(0)
  for name, info in pairs(env.PRIVATE_INFO) do
    local expected = (info.income or 0) > 0 and info.income or nil
    check(t.env.PRIVATE_INCOME[name] == expected, name .. ': the Bank pays the income on the card')
  end
  for name in pairs(t.env.PRIVATE_INCOME) do
    check(env.PRIVATE_INFO[name] ~= nil, name .. ': the Bank pays only real privates')
  end
end

do -- the Bank knows every private card (certificates) that Global.lua prices
  local _, genv = draftWorld(3, IN_PLAY_3, {'White'})
  local t = setupTable(0)
  local n = 0
  for name in pairs(genv.PRICES) do
    n = n + 1
    check(t.env.PRIVATE_CARDS[name] == true, name .. ' counts as a certificate')
  end
  for name in pairs(t.env.PRIVATE_CARDS) do check(genv.PRICES[name] ~= nil, name .. ' is a real private') end
end

do -- Draft by hand in the middle of a turn: the dealt cards go back on the deck
  math.randomseed(13)
  local world, env = draftWorld(3, IN_PLAY_3, {'White'})
  env.prioritySeat = 1
  env.startDraft(3)
  local before = world.deck.getQuantity()
  check(#env.draft.dealt == 5 and before == 4, 'five cards dealt')
  env.stopDraft(world.Player['White'])
  check(world.deck.getQuantity() == 9 and #env.draft.dealt == 0, 'stop puts the dealt cards back on the deck, got ' .. world.deck.getQuantity())
  check(world.deck.interactable == true, 'the deck is free to handle')
  check(not independentTokensHome(world, env), 'stopped draft: independent tokens wait for an owner')
end

do -- the last private: offered in turn, $10 less per pass, free at $0
  math.randomseed(3)
  local world, env = draftWorld(3, {'Mail Contract'}, {'White', 'Red', 'Green'})
  -- leave only the private: the 3 player cards are already kept
  local d = world.deck
  for i = #d.cards, 1, -1 do if d.cards[i].name:find('^Player Card') then table.remove(d.cards, i) end end
  d.cards[1].position = vec(env.DRAFT_SPOT[1], 1, env.DRAFT_SPOT[2])
  world.loose[d] = nil
  world.loose[d.cards[1]] = true
  env.prioritySeat = 1
  env.startDraft(3)
  check(env.draft.phase == 'auction' and env.draft.auction.price == 80, 'auction starts at the list price')
  check(world.ui.auctionInfo.value:find(env.PRIVATE_INFO['Mail Contract'].text, 1, true) ~= nil, 'the auction shows what the private does')
  check(env.currentSeat() == 3, 'offered first to the seat before the Priority Deal')
  local offered = {}
  for _ = 1, 8 do
    table.insert(offered, env.currentSeat() .. '@' .. env.draft.auction.price)
    env.auctionPass(world.Player[env.colorForSeat(env.currentSeat())])
  end
  check(env.draft.auction.price == 0, 'price falls to $0, got ' .. env.draft.auction.price)
  check(offered[2] == '2@70' and offered[3] == '1@60' and offered[4] == '3@50', 'next player, $10 less each pass: ' .. table.concat(offered, ' '))
  local seat = env.currentSeat()
  env.auctionPass(world.Player[env.colorForSeat(seat)])
  check(env.currentSeat() == seat and env.draft.phase == 'auction', 'cannot pass at $0')
  check(world.ui.auctionPass.active == 'false', 'no pass button at $0')
  env.auctionBuy(world.Player['Blue'])
  check(env.draft.phase == 'auction', 'someone else cannot buy')
  env.auctionBuy(world.Player[env.colorForSeat(seat)])
  check(#world.bank.paid == 0, 'free: nothing to pay')
  check(env.draft.phase == 'done', 'draft ends after the last private')
end

do -- seats nobody sits in are played by the host; only the current player can pick
  math.randomseed(5)
  local world, env = draftWorld(3, IN_PLAY_3, {'White'})
  env.prioritySeat = 1
  env.startDraft(3)
  check(env.currentSeat() == 3 and world.ui.draftPanel.visibility == 'White', 'empty seat 3 is played by the host (White)')
  check(world.ui.draftStatusText.value:find('played by White player', 1, true) ~= nil, 'status says who plays the seat')
  local world2, env2 = draftWorld(3, IN_PLAY_3, {'White', 'Red', 'Green'})
  env2.prioritySeat = 1
  env2.startDraft(3)
  local before = #env2.draft.dealt
  env2.draftPick(world2.Player['White'], nil, 'draftPick1')
  check(env2.currentSeat() == 3 and #env2.draft.dealt == before, 'a player whose turn it is not cannot pick')
end

do -- stopping the draft, and saving in the middle of one
  math.randomseed(9)
  local world, env = draftWorld(4, IN_PLAY_3, {'White', 'Red', 'Green', 'Yellow'})
  env.prioritySeat = 2
  env.startDraft(4)
  env.draftPick(world.Player[env.colorForSeat(env.currentSeat())], nil, 'draftPick2')
  local saved = env.onSave()
  check(saved ~= '' and saved.draft.active and saved.draft.turn == 2, 'a draft in progress is saved')
  world.ui = {}
  local g2 = loadScript('Global.lua', nil, world)
  g2.env.onLoad(saved)
  check(uiActive(world, 'draftPanel') and world.ui.draftPanel.visibility == g2.env.colorForSeat(g2.env.currentSeat()), 'loading resumes the turn')
  check(world.bank.running[#world.bank.running] == true, 'loading tells the Bank the draft runs')
  g2.env.stopDraft(world.Player['Red'])
  check(g2.env.draft.active == false and not uiActive(world, 'draftPanel') and not uiActive(world, 'draftStatus'), 'stop closes the draft')
  for _, picks in pairs(g2.env.draft.picks) do
    for _, pick in ipairs(picks) do check(world.objects[pick.guid].interactable == true, 'stop gives the picks back to the players') end
  end
  check(world.deck.interactable == true, 'stop gives the deck back to the players')
  check(world.bank.running[#world.bank.running] == false, 'stop lets the Bank fund the independents')
  check(g2.env.onSave() == '', 'nothing to save after stopping')
  local told = false
  for _, line in ipairs(world.bank.lines) do if line:find('past the table edge', 1, true) then told = true end end
  check(told, 'stop tells the players where their hands are')
end

-- The labels of the operating order panel, without the empty rows; the row
-- in the gold frame reads '> NY <'
local function orderPanel(t)
  local list, frame, framed = {}, button(t.map, 'orderFrame'), 0
  for i = 1, 9 do
    local b, text = button(t.map, 'orderRow' .. i), plain(t.map, 'orderRow' .. i)
    if frame.width > b.width and b.width > 0 and frame.position[3] == b.position[3] then
      text, framed = '> ' .. text .. ' <', framed + 1
      check(frame.height > b.height and frame.position[2] < b.position[2], 'the gold frame shows around the row, below it')
    end
    if text ~= '' then table.insert(list, text) end
  end
  check(frame.width == 0 or framed == 1, 'the gold frame is around one row or hidden')
  return table.concat(list, ',')
end
local function payZero(t, entity)
  t.env.resetOperations(); t.env['entityButtonPress' .. entity]()
  type(t, '0'); t.env.withholdDividends(nil, 'Red')
end

do -- operating order (4.2, 4.31, 4.32)
  local t = setupTable(4)
  for i, b in ipairs(t.map.buttons) do check(b.index == b.createdAs, 'map button ' .. i .. ' at its index') end
  local ny = priceToken(t, 'NY', 100)
  priceToken(t, 'PR', 112)
  priceToken(t, 'C&O', 70, 1); priceToken(t, 'GT', 70, -1)
  priceToken(t, 'ER', 0)                              -- closed
  tick(t)      -- the first refresh only records where the cards are
  table.insert(t.zones[1].cards, card('Michigan Southern'))
  table.insert(t.zones[3].cards, card('Big 4'))
  tick(t, 3)
  check(t.env.independents[13].funded and t.env.independents[14].funded, 'both independents run')
  check(orderPanel(t) == '' and button(t.map, 'orderTitle').label == '', 'no panel in a Stock Round, got ' .. orderPanel(t))
  payZero(t, 12); tick(t, 3)                          -- PR falls to $100, below NY
  check(#t.env.operated == 0, 'a payout in a Stock Round marks nothing')
  check(table.concat(t.env.waitingToOperate(), ',') == '', 'nobody operates in a Stock Round')

  -- OR 1.1: reverse price order, but ties still top to bottom
  endRound(t)
  check(orderPanel(t) == '> MS <,B4,C&O,GT,NY,PR', 'OR 1.1 in reverse order, got ' .. orderPanel(t))
  check(plain(t.map, 'orderTitle') == 'OPERATING ORDER', 'the panel has a title')
  check(button(t.map, 'orderRow1').width > 0 and button(t.map, 'orderRow7').width == 0, 'only used rows can be clicked')
  check(button(t.map, 'orderRow3').color == t.env.gameEntities[7].color, 'a row has the company color')
  check(warnings(t, 'OR 1.1 order:') == 0, 'not announced at once')
  tick(t, 3)
  check(warnings(t, 'OR 1.1 order:') == 0, 'not before the prices settle')
  tick(t, 1)
  check(warnings(t, 'OR 1.1 order: MS, B4, C&O, GT, NY, PR') == 1 and logHas(t, 'OR 1.1 order: MS, B4, C&O, GT, NY, PR'), 'then in the chat and the log')
  tick(t, 8)
  check(warnings(t, 'OR 1.1 order:') == 1, 'only once')

  -- An independent's payout marks it
  t.env.entityButtonPress14(); type(t, '40'); t.env.payHalfDividends(nil, 'Red')
  check(orderPanel(t) == 'MS done,> B4 <,C&O,GT,NY,PR', 'MS operated, got ' .. orderPanel(t))
  check(lastMessage(t) == 'Next to operate: B4', 'says who is next: ' .. lastMessage(t))
  -- A click marks and unmarks
  t.map.env.orderRow2Click()
  check(orderPanel(t) == 'MS done,B4 done,> C&O <,GT,NY,PR', 'a click marks B4, got ' .. orderPanel(t))
  t.map.env.orderRow1Click()
  check(orderPanel(t) == 'B4 done,> MS <,C&O,GT,NY,PR', 'a click takes the mark away, got ' .. orderPanel(t))
  t.map.env.orderRow2Click()
  t.map.env.orderRow9Click()
  check(#t.env.operated == 2, 'an empty row does nothing')

  -- A corporation that operated is skipped, wherever its price goes (4.31)
  payZero(t, 7); tick(t, 3)
  check(orderPanel(t) == 'B4 done,MS done,C&O done,> GT <,NY,PR', 'C&O operated, got ' .. orderPanel(t))
  check(warnings(t, 'Next to operate: GT, after C&O buys its trains') == 1, 'GT is next, after the trains')
  payZero(t, 7)
  check(#t.env.operated == 3, 'a second payout marks nothing more')
  -- A price that moves during the OR changes the order of those waiting
  moveToPrice(t, ny, 60); tick(t, 1)
  check(orderPanel(t):find('> GT <,NY,PR', 1, true) ~= nil, 'the panel waits for the token to settle')
  tick(t, 2)
  check(orderPanel(t):find('> NY <,GT,PR', 1, true) ~= nil, 'NY now goes first, got ' .. orderPanel(t))
  ny.held_by_color = 'Red'; tick(t, 3)
  check(orderPanel(t):find('> NY <,GT,PR', 1, true) ~= nil, 'a token in a hand changes nothing')
  ny.held_by_color = nil; tick(t, 3)

  -- Ending the OR early names those waiting
  t.env.nextRoundPressed({'Red'})
  check(lastMessage(t):find('Not operated yet: NY, GT, PR', 1, true) ~= nil, 'the confirmation names them: ' .. lastMessage(t))

  -- Saved and loaded
  local saved = t.env.onSave()
  check(#saved.operated == 3, 'the marks are saved')
  local t2 = setupTable(0)
  for _, o in ipairs(t.world.allObjects) do table.insert(t2.world.allObjects, o) end
  t2.env.onLoad(saved); tick(t2, 1)
  check(orderPanel(t2) == orderPanel(t), 'and loaded, got ' .. orderPanel(t2))
  check(warnings(t2, 'order:') == 0, 'a load announces nothing')

  t.env.nextRoundPressed({'Red'})
  -- OR 1.2: highest price first, all marks gone
  check(orderPanel(t) == '> MS <,B4,PR,GT,NY,C&O', 'OR 1.2 highest first, got ' .. orderPanel(t))
  for _ = 1, 5 do t.map.env['orderRow' .. (#t.env.operated + 1) .. 'Click']() end
  payZero(t, 7)
  check(lastMessage(t):find('C&O: no payout', 1, true) ~= nil and warnings(t, 'C&O is the last to operate in OR 1.2') == 1, 'says when all have operated')
  t.env.nextRoundPressed({'Red'})
  check(lastMessage(t):find('Not operated', 1, true) == nil, 'nobody waiting, nothing to name')
  t.env.nextRoundPressed({'Red'})
  check(orderPanel(t) == '' and #t.env.operated == 0, 'the Stock Round clears the panel')

  -- Phase III closes the independents
  t.env.independents[13].status, t.env.independents[14].status = 'bought', 'closed'
  endRound(t)
  check(orderPanel(t):find('MS', 1, true) == nil and orderPanel(t):find('B4', 1, true) == nil, 'independents bought or closed do not operate, got ' .. orderPanel(t))
  t.env.operated = {12}
  t.env.newGame(3)
  check(#t.env.operated == 0 and orderPanel(t) == '', 'a new game clears the order')
end

do -- the order waits for the 5.52 price moves
  local t = setupTable(4)
  endRound(t); endRound(t); endRound(t)
  local ny = priceToken(t, 'NY', 100); priceToken(t, 'PR', 90)
  tick(t, 3)
  endRound(t)
  tick(t, 2)
  moveToPrice(t, ny, 80)       -- as a smooth move that lands a moment later
  tick(t, 4)
  check(warnings(t, 'OR 2.1 order:') == 0, 'the countdown restarts when a token moves')
  tick(t, 2)
  check(warnings(t, 'OR 2.1 order: PR, NY') == 1, 'announced with the new prices')
end

local function undo(t) t.env.undoPressed(nil, 'Red'); t.env.undoPressed(nil, 'Red') end
-- All the money, as one string
local function moneyOf(t)
  local list = {}
  for entity = 1, 15 do table.insert(list, string.format('%g', treasury(t, entity))) end
  return table.concat(list, ',')
end

do -- undo a transfer: the button, the confirmation, several steps back
  local t = setupTable(4)
  local b = button(t.bank, 'undoButton')
  check(b.label == '[b]UNDO[/b]' and b.color == t.env.PALE and b.width > 0, 'a new game has nothing to undo, got ' .. b.label)
  undo(t)
  check(lastMessage(t):find('Nothing to undo', 1, true) ~= nil, 'and says so')
  local start = moneyOf(t)
  transfer(t, 1, 15, '50')
  local one = moneyOf(t)
  transfer(t, 2, 3, '20')
  local two = moneyOf(t)
  check(one ~= start and two ~= one, 'the money moved')
  check(plain(t.bank, 'undoButton') == 'UNDO\n$20 Seat 2 to Seat 3' and b.color == t.env.TAN, 'the button names the last payment, got ' .. b.label)
  t.env.undoPressed(nil, 'Red')
  check(moneyOf(t) == two and b.color == t.env.CONFIRM_RED, 'the first click only asks')
  check(lastMessage(t) == 'Red: Click again to undo: Transferred $20 from Seat 2 to Seat 3', 'and says what, got ' .. lastMessage(t))
  t.world.timers[#t.world.timers]()
  check(b.color == t.env.TAN, 'the question goes away')
  -- A payment between the two clicks: the second click asks again
  t.env.undoPressed(nil, 'Red')
  transfer(t, 4, 15, '10')
  local three = moneyOf(t)
  check(b.color == t.env.TAN, 'a new payment cancels the question')
  t.env.undoPressed(nil, 'Red')
  check(moneyOf(t) == three, 'a new payment is never undone by the old question')
  t.env.undoPressed(nil, 'Red')
  check(moneyOf(t) == two and logHas(t, 'Undone: Transferred $10 from Seat 4 to BANK'), 'undone, and in the log')
  undo(t)
  check(moneyOf(t) == one, 'then the one before')
  check(label(t.seats[2], 'moneyLabel'):find(tostring(treasury(t, 2)), 1, true) ~= nil, 'the boards show it')
  undo(t)
  check(moneyOf(t) == start and b.color == t.env.PALE, 'back to the start, nothing left')
  -- A payment that fails leaves nothing to undo
  transfer(t, 1, 15, '9999')
  check(#t.env.undoHistory == 0 and t.env.undoAction == nil, 'a refused payment is not recorded')
  for _ = 1, 25 do transfer(t, 15, 1, '10') end
  check(#t.env.undoHistory == t.env.UNDO_LIMIT, 'the list has a limit')
  -- Saved and loaded
  local before = moneyOf(t)
  local t2 = setupTable(0)
  t2.env.onLoad(t.env.onSave())
  check(plain(t2.bank, 'undoButton') == 'UNDO\n$10 BANK to Seat 1', 'the list is loaded, got ' .. label(t2.bank, 'undoButton'))
  undo(t2)
  check(treasury(t2, 1) == treasury(t, 1) - 10 and moneyOf(t) == before, 'and can be undone')
  t.env.newGame(4)
  check(#t.env.undoHistory == 0 and b.color == t.env.PALE, 'a new game clears the list')
  t.env.buttonPressNewGame()
  check(b.width == 0, 'hidden while choosing the players')
end

do -- undo a payout: the money, the price token, the mark and the income
  local t = setupTable(4)
  sharesOnCharters(t)
  moveShares(t, 12, 1, 'PR President Share', 1)
  moveShares(t, 12, 2, 'PR Share', 3)
  local pr = priceToken(t, 'PR', 100, -0.4)
  priceToken(t, 'NY', 90)
  tick(t, 3)
  endRound(t); tick(t, 8)
  t.env.incomePaid = true
  local before, x, z = moneyOf(t), pr.position.x, pr.position.z
  local panel = orderPanel(t)
  pays(t, 12, '200', 'payFullDividends')
  check(moneyOf(t) ~= before and #t.env.operated == 1 and pr.position.x ~= x and not t.env.incomePaid, 'PR paid')
  check(plain(t.bank, 'undoButton') == 'UNDO\nPR ran $200', 'the button names the payout')
  tick(t, 3)
  undo(t); tick(t, 3)
  check(moneyOf(t) == before, 'everybody gives the dividends back')
  check(pr.position.x == x and pr.position.z == z, 'the token is back on its exact spot')
  check(#t.env.operated == 0 and orderPanel(t) == panel, 'PR has not operated, got ' .. orderPanel(t))
  check(t.env.incomePaid == true, 'the private income counts as paid again')
  -- At once, while the token still slides and is not in its new column yet
  pays(t, 12, '0', 'withholdDividends')
  pr.position.x, pr.moving = x, true
  local moves = pr.moves
  undo(t)
  check(pr.moves == moves + 1 and pr.position.x == x, 'a token still moving is sent back')
  pr.moving = false; tick(t, 3)
  -- Somebody moved the token since: it stays, with a warning
  pays(t, 12, '0', 'withholdDividends'); tick(t, 3)
  moveToPrice(t, pr, 150); tick(t, 3)
  moves = pr.moves
  undo(t)
  check(pr.moves == moves and warnings(t, 'The PR price token was moved: put it back on $100 by hand') == 1, 'a token moved by hand stays')
  check(moneyOf(t) == before, 'the money comes back all the same')
  -- A mark made by hand before the payout stays
  moveToPrice(t, pr, 100); tick(t, 3)
  t.env.markOperated(12)
  pays(t, 12, '0', 'withholdDividends'); tick(t, 3)
  undo(t)
  check(#t.env.operated == 1, 'the payout did not make that mark')
end

do -- undo the end of a round, with its 5.52 price moves
  local t = setupTable(4)
  sharesOnCharters(t)
  local pr, ny = priceToken(t, 'PR', 100), priceToken(t, 'NY', 100, -0.75)
  moveShares(t, 12, 16, 'PR Share', 1); moveShares(t, 11, 16, 'NY Share', 1)
  tick(t, 3)
  local function spots() return table.concat({pr.position.x, pr.position.z, ny.position.x, ny.position.z}, ',') end
  local before = spots()
  local function round() return plain(t.map, 'roundButton') end
  endRound(t); tick(t, 3)
  check(spots() ~= before and round() == 'END OR 1.1', 'OR 1.1, prices moved')
  undo(t); tick(t, 8)
  check(spots() == before and round() == 'END STOCK ROUND 1', 'back in the Stock Round with its prices, got ' .. round())
  local call = t.world.setupCalls[#t.world.setupCalls]
  check(call.name == 'moveRoundMarker' and call.playerCount == 1, 'the Round marker goes back')
  check(orderPanel(t) == '' and warnings(t, 'OR 1.1 order:') == 0, 'no order in a Stock Round')
  -- The marks of the round come back
  endRound(t); tick(t, 3)
  pays(t, 12, '0', 'withholdDividends'); tick(t, 3)
  endRound(t)
  check(#t.env.operated == 0 and round() == 'END OR 1.2', 'OR 1.2')
  t.env.nextRoundPressed({'Red'})
  undo(t)
  check(round() == 'END OR 1.1' and #t.env.operated == 1 and t.env.operated[1] == 12, 'OR 1.1 again, PR has operated, got ' .. round())
  local told = warnings(t, ' order:')
  tick(t, 8)
  check(warnings(t, ' order:') == told, 'the order of OR 1.1 is not announced again')
  undo(t)
  check(#t.env.operated == 0, 'then the payout')
end

do -- undo the price drop of a President's sale
  local t = setupTable(4)
  sharesOnCharters(t)
  local pr = priceToken(t, 'PR', 100)
  moveShares(t, 12, 1, 'PR President Share', 1); moveShares(t, 12, 1, 'PR Share', 4)
  tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  check(t.env.sharePrice(12) == 90 and plain(t.bank, 'undoButton') == 'UNDO\nSeat 1 sold 1 PR', 'the sale can be undone, got ' .. label(t.bank, 'undoButton'))
  undo(t); tick(t, 3)
  check(t.env.sharePrice(12) == 100, 'the price is back')
  check(warnings(t, 'Now move 1 PR share back from the Stock Market to Seat 1: no money moves') == 1, 'the players move the shares')
  moveShares(t, 16, 1, 'PR Share', 1); tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  check(t.env.sharePrice(12) == 90, 'the next sale drops the price again')
  undo(t); tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  check(t.env.sharePrice(12) == 90, 'also with the first share still in the market')
end

do -- undo the private income and an independent's run; what clears the list
  local t = setupTable(4)
  tick(t)
  table.insert(t.zones[1].cards, card('Lake Shore Line')); table.insert(t.zones[3].cards, card('Big 4'))
  transfer(t, 1, 15, '10')
  tick(t, 3)
  check(t.env.independents[13].funded and #t.env.undoHistory == 0, 'funding an independent clears the list')
  local before = moneyOf(t)
  t.env.buttonPressPrivateIncome(nil, 'Red')
  check(treasury(t, 1) == 405 and plain(t.bank, 'undoButton') == 'UNDO\nprivate income', 'income paid, got ' .. treasury(t, 1))
  undo(t)
  check(moneyOf(t) == before and not t.env.incomePaid, 'income undone; it can be paid again at once')
  t.env.buttonPressPrivateIncome(nil, 'Red')
  check(moneyOf(t) ~= before, 'and is')
  undo(t)
  pays(t, 13, '40', 'payHalfDividends')
  check(moneyOf(t) ~= before and plain(t.bank, 'undoButton') == 'UNDO\nB4 ran $40', 'Big 4 ran')
  undo(t)
  check(moneyOf(t) == before, 'both halves come back')
  transfer(t, 13, 15, '40'); transfer(t, 1, 15, '10')
  removeCard(t.zones[3], 'Big 4'); table.insert(t.zones[12].cards, card('Big 4')); tick(t, 3)
  check(t.env.independents[13].status == 'bought' and #t.env.undoHistory == 0, 'a purchase clears the list, also with an empty treasury')
  transfer(t, 1, 15, '10')
  toPhase(t, 3)
  check(#t.env.undoHistory == 0, 'phase III clears the list')
end

-- The supply stacks of price tokens above the track
local function tokenSupply(t, name, count)
  local stack = {count = count, position = vec(0, 1, t.env.TOKEN_SUPPLY_Z)}
  stack.getName = function() return name .. ' Token' end
  stack.getPosition = function() return stack.position end
  stack.setPositionSmooth = function(p) stack.position = vec(p[1], p[2], p[3]) end
  stack.isSmoothMoving = function() return false end
  stack.getQuantity = function() return stack.count > 1 and stack.count or -1 end
  stack.takeObject = function(p)
    assert(stack.count > 1, 'a single token is not a stack')
    stack.count = stack.count - 1
    local token = {position = vec(p.position[1], p.position[2], p.position[3])}
    token.getName, token.getPosition = stack.getName, function() return token.position end
    token.isSmoothMoving = function() return token.moving == true end
    token.setPositionSmooth = function(q) token.position = vec(q[1], q[2], q[3]) end
    token.getQuantity = function() return -1 end
    table.insert(t.world.allObjects, token)
    stack.last = token
    return token
  end
  stack.putObject = function(token)
    stack.count = stack.count + 1
    for i, o in ipairs(t.world.allObjects) do if o == token then table.remove(t.world.allObjects, i) break end end
  end
  table.insert(t.world.allObjects, stack)
  return stack
end

do -- launch (5.34): the certificate on a seat asks for the price; one click pays
  local t = setupTable(4)
  sharesOnCharters(t)
  local supply = tokenSupply(t, 'PR', 5)
  local ny = priceToken(t, 'NY', 100)
  tick(t)
  local start = moneyOf(t)
  moveShares(t, 12, 1, 'PR President Share', 1)
  tick(t)
  check(t.env.launchingSeat(12) == nil, 'not before the certificate stays')
  t.env.entityButtonPress2(); type(t, '50'); t.env.paysAnother(nil, 'Red')
  check(t.env.pickingReceiver, 'a payment is half done')
  tick(t, 2)
  check(t.env.selected == 12 and not t.env.pickingReceiver and label(t.bank, 'operationValueLabel') == '$', 'the Bank selects PR')
  check(warnings(t, 'Seat 1 launches PR: choose its share price on the Bank') == 1, 'and says so')
  check(plain(t.bank, 'selectedLabel'):find('choose its share price', 1, true) ~= nil, 'the band too')
  check(plain(t.bank, 'launchTitle') == 'LAUNCH PR\nSeat 1 pays twice the share price', 'the title says who pays')
  check(button(t.bank, 'payFullButton').width == 0 and button(t.bank, 'getsButton').width == 0 and button(t.bank, 'paysAnotherButton').label == '', 'the payments give way')
  check(plain(t.bank, 'launchButton100') == '$100\npays $200', 'got ' .. label(t.bank, 'launchButton100'))
  check(moneyOf(t) == start, 'nothing is paid yet')
  -- Looking at another board and back
  t.env.entityButtonPress2()
  check(button(t.bank, 'launchButton100').width == 0 and button(t.bank, 'getsButton').width == 1030, 'a seat has its payments')
  t.env.entityButtonPress11()
  check(button(t.bank, 'launchButton100').width == 0, 'NY is not launching')
  t.env.entityButtonPress12()
  check(button(t.bank, 'launchButton100').width > 0, 'PR still waits')
  -- The player cannot pay
  transfer(t, 1, 15, '150')      -- $250 left
  t.env.entityButtonPress12()
  local before = moneyOf(t)
  check(button(t.bank, 'launchButton124').color == t.env.TAN and button(t.bank, 'launchButton137').color == t.env.PALE, '$248 is possible, $274 is not')
  t.env.launchAt137(nil, 'Red')
  check(moneyOf(t) == before and lastMessage(t):find('only has $250', 1, true) ~= nil and t.env.launchingSeat(12) == 1, 'refused: ' .. lastMessage(t))
  check(supply.count == 5 and t.env.undoAction == nil, 'and nothing happens')
  -- Launched at $100, below NY in its column
  t.env.launchAt100(nil, 'Red'); tick(t, 3)
  check(treasury(t, 1) == 50 and treasury(t, 12) == 200, 'Seat 1 paid $200 into the treasury')
  check(logHas(t, 'Seat 1 launched PR at $100: $200 to its treasury'), 'logged')
  check(supply.count == 4 and t.env.sharePrice(12) == 100, 'a token from the supply is on $100')
  check(supply.last.position.z < ny.position.z and table.concat(t.env.priceOrder(), ',') == '11,12', 'below NY (4.33)')
  check(button(t.bank, 'launchButton100').width == 0 and button(t.bank, 'payFullButton').width > 0, 'PR has its payments')
  check(plain(t.bank, 'undoButton') == 'UNDO\nPR launch at $100', 'it can be undone')
  t.env.launchAt100(nil, 'Red')
  check(treasury(t, 12) == 200, 'never paid twice')
  -- Undo: the money, the token, and the price can be picked again
  t.env.entityButtonPress2()
  undo(t); tick(t, 3)
  check(moneyOf(t) == before and supply.count == 5 and t.env.sharePrice(12) == nil, 'all back')
  check(t.env.selected == 12 and button(t.bank, 'launchButton100').width > 0, 'and the prices are there again')
  t.env.launchAt40(nil, 'Red')
  supply.last.position, supply.last.moving = vec(0, 5, 21.5), true     -- still flying to the track
  undo(t)
  check(supply.count == 5 and moneyOf(t) == before, 'a token on its way goes back too')
  t.env.launchAt40(nil, 'Red'); tick(t, 3)
  -- Saved and loaded: launched, and a waiting launch still waits
  moveShares(t, 8, 2, 'ER President Share', 1); tick(t, 3)
  local t2 = setupTable(0)
  for company = 1, 16 do if t.zones[company] then t2.zones[company].cards = t.zones[company].cards end end
  t2.env.onLoad(t.env.onSave()); tick(t2, 2)
  check(t2.env.launchingSeat(12) == nil and t2.env.launchingSeat(8) == 2, 'PR is launched, ER still waits after a load')
  -- A President change moves the certificate: no new launch
  moveShares(t, 1, 2, 'PR President Share', 1); tick(t, 3)
  check(t.env.launchingSeat(12) == nil, 'a new President launches nothing')
  removeCard(t.zones[2], 'PR President Share'); tick(t, 4)
  table.insert(t.zones[3].cards, card('PR President Share')); tick(t, 3)
  check(t.env.launchingSeat(12) == nil, 'nor a slow swap')
  -- Back on the charter: available again
  moveShares(t, 3, 12, 'PR President Share', 1); tick(t, 3)
  check(warnings(t, 'The PR President certificate is back on its charter') == 1, 'says UNDO gives the money back')
  moveShares(t, 12, 4, 'PR President Share', 1); tick(t, 3)
  check(t.env.launchingSeat(12) == 4, 'it can be launched again')
  -- In the draft nothing launches
  t.env.setDraftRunning({true})
  check(t.env.launchingSeat(12) == nil, 'not during the draft')
  t.env.setDraftRunning({false})
  -- Another game on the same table
  t.env.newGame(4); tick(t, 3)
  check(t.env.launchingSeat(12) == nil and t.env.launchingSeat(8) == nil, 'certificates left on the seats are no launch')
end

do -- launch: the IC bonus (5.35), by hand, and tokens already on the track
  local t = setupTable(4)
  sharesOnCharters(t)
  local last = tokenSupply(t, 'IC', 1)
  tick(t)
  moveShares(t, 10, 3, 'IC President Share', 1); tick(t, 3)
  check(button(t.bank, 'launchButton80').tooltip:find('$80 bonus', 1, true) ~= nil, 'the tooltip tells the bonus')
  local before, bank = moneyOf(t), treasury(t, 15)
  t.env.launchAt80(nil, 'Red'); tick(t, 3)
  check(treasury(t, 3) == 240 and treasury(t, 10) == 240 and treasury(t, 15) == bank - 80, 'IC gets $160 and $80 from the bank')
  check(t.env.sharePrice(10) == 80 and logHas(t, 'and a $80 bonus from the bank'), 'the last token of the supply is used')
  undo(t); tick(t, 3)
  check(moneyOf(t) == before and t.env.onTokenSupply(last.position), 'undone, with the bonus; the last token is back')
  -- A token put on the track by hand moves to the price
  local er = priceToken(t, 'ER', 60)
  moveShares(t, 8, 1, 'ER President Share', 1); tick(t, 3)
  local x = er.position.x
  t.env.launchAt90(nil, 'Red'); tick(t, 3)
  check(t.env.sharePrice(8) == 90 and treasury(t, 8) == 180, 'the token on the track is used')
  undo(t); tick(t, 3)
  check(er.position.x == x, 'and goes back to where it was')
  t.env.launchAt60(nil, 'Red')
  check(er.position.x == x and er.moves == 2, 'a token already on the price stays')
  -- No token: the money moves all the same
  moveShares(t, 9, 2, 'GT President Share', 1); tick(t, 3)
  t.env.launchAt50(nil, 'Red')
  check(treasury(t, 9) == 100 and lastMessage(t) ~= nil and warnings(t, 'Put one GT token on $50 by hand') == 1, 'says what to do')
  -- By hand
  moveShares(t, 11, 4, 'NY President Share', 1); tick(t, 3)
  before = moneyOf(t)
  t.env.launchByHand(nil, 'Red'); tick(t, 1)
  check(moneyOf(t) == before and t.env.launchingSeat(11) == nil and button(t.bank, 'payFullButton').width > 0, 'by hand: no money moves')
  check(logHas(t, 'Seat 4 launched NY by hand'), 'and it is logged')
  -- A save from before launches: every President counts as launched
  local saved = t.env.onSave(); saved.launched = nil
  local t2 = setupTable(0)
  t2.zones[1].cards = {card('PR President Share')}
  t2.env.onLoad(saved); tick(t2, 3)
  check(t2.env.launchingSeat(12) == nil, 'an old save asks for no launch')
end

do -- share trades are paid (5.21, 5.32, 5.33)
  local t = setupTable(4)
  sharesOnCharters(t)
  moveShares(t, 12, 1, 'PR President Share', 1); moveShares(t, 12, 2, 'PR Share', 2)
  t.env.launched[12] = true
  local pr = priceToken(t, 'PR', 100)
  tick(t, 3)
  local start = moneyOf(t)
  -- From the charter: the corporation gets the money
  moveShares(t, 12, 3, 'PR Share', 1); tick(t)
  check(moneyOf(t) == start, 'not before the share stays')
  tick(t, 2)
  check(treasury(t, 3) == 300 and treasury(t, 12) == 100, 'Seat 3 paid PR')
  check(logHas(t, 'Seat 3 bought 1 PR share for $100, paid to PR') and plain(t.bank, 'undoButton') == 'UNDO\nSeat 3 bought 1 PR', 'logged, can be undone')
  tick(t, 5)
  check(treasury(t, 3) == 300, 'paid once')
  -- A seller who is not the President: money, and the price stays
  local bank = treasury(t, 15)
  moveShares(t, 2, 16, 'PR Share', 2); tick(t, 3)
  check(treasury(t, 2) == 600 and treasury(t, 15) == bank - 200 and priceAt(t, pr) == 100, 'Seat 2 sold two for $200')
  -- From the Stock Market: the bank gets the money
  moveShares(t, 16, 4, 'PR Share', 1); tick(t, 3)
  check(treasury(t, 4) == 300 and treasury(t, 15) == bank - 100 and treasury(t, 12) == 100, 'Seat 4 paid the bank')
  check(logHas(t, 'Seat 4 bought 1 PR share for $100 from the Stock Market'), 'and the log says so')
  -- A Presidency swap and a share back to the charter: no money
  local before = moneyOf(t)
  moveShares(t, 1, 3, 'PR President Share', 1); tick(t, 3)
  moveShares(t, 3, 1, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) == before, 'shares between seats move no money')
  moveShares(t, 4, 12, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) == before, 'nor back to the charter')
  -- One sells while another buys from the charter, settled together
  moveShares(t, 1, 16, 'PR Share', 1); moveShares(t, 12, 2, 'PR Share', 1); tick(t, 3)
  check(treasury(t, 1) == 500 and treasury(t, 2) == 500 and treasury(t, 12) == 200, 'both are paid')
  -- Two buyers, two sources: not clear, so nothing is paid
  before = moneyOf(t)
  moveShares(t, 16, 1, 'PR Share', 1); moveShares(t, 12, 4, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) == before and warnings(t, 'pay those trades by hand') == 1, 'two at once: asks to pay by hand')
  -- Two seats lose shares, one sale and one swap: not clear either
  moveShares(t, 1, 16, 'PR Share', 1); moveShares(t, 4, 3, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) == before and warnings(t, 'pay those trades by hand') == 2, 'a sale and a swap at once too')
  -- Two buyers, one source: clear
  moveShares(t, 12, 1, 'PR Share', 1); moveShares(t, 12, 2, 'PR Share', 1); tick(t, 3)
  check(treasury(t, 1) == 400 and treasury(t, 2) == 400, 'two buyers from the charter')
  -- In an OR a purchase is not possible: nothing is paid
  endRound(t); tick(t, 5)
  before = moneyOf(t)
  moveShares(t, 12, 1, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) == before, 'no purchase in an OR')
end

do -- a sale is paid at one price; the price settles before the next trade
  local t = setupTable(4)
  sharesOnCharters(t)
  moveShares(t, 12, 1, 'PR President Share', 1); moveShares(t, 12, 1, 'PR Share', 3)
  t.env.launched[12] = true
  local pr = priceToken(t, 'PR', 100)
  tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  moveShares(t, 1, 16, 'PR Share', 1); tick(t, 3)
  check(treasury(t, 1) == 600 and priceAt(t, pr) == 90, 'both shares of the sale pay $100, got ' .. treasury(t, 1))
  -- A buyer right after the sale, with the token in a hand: waits for the price
  pr.held_by_color = 'Red'
  moveShares(t, 16, 2, 'PR Share', 1); tick(t, 4)
  check(treasury(t, 2) == 400, 'waits while the token is held')
  pr.held_by_color = nil; tick(t, 4)
  check(treasury(t, 2) == 310, 'then pays the new price, got ' .. treasury(t, 2))
end

do -- trades: launch, no money, no price, undo and the way back
  local t = setupTable(4)
  sharesOnCharters(t)
  tokenSupply(t, 'PR', 5)
  tick(t)
  moveShares(t, 12, 1, 'PR President Share', 1); tick(t, 3)
  check(treasury(t, 1) == 400, 'the certificate is paid by the launch, not as a trade')
  moveShares(t, 12, 2, 'PR Share', 1); tick(t, 3)
  check(treasury(t, 2) == 400 and warnings(t, 'PR has no share price: pay by hand') == 1, 'a share before the price is chosen')
  t.env.launchAt150(nil, 'Red'); tick(t, 4)
  check(treasury(t, 1) == 100 and treasury(t, 12) == 300, 'launched')
  -- Seat 1 cannot pay $150
  local before = moneyOf(t)
  moveShares(t, 12, 1, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) == before and warnings(t, 'Seat 1 cannot pay $150 for 1 PR share (it has $100). Put the shares back') == 1, 'says who cannot pay')
  moveShares(t, 1, 12, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) == before and #t.env.tradeReturns == 0 and warnings(t, 'no money moves') == 1, 'and back')
  -- Undo a purchase from the Stock Market: putting it back is not a sale
  moveShares(t, 2, 16, 'PR Share', 1); tick(t, 3)
  before = moneyOf(t)
  moveShares(t, 16, 3, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) ~= before, 'Seat 3 bought it')
  undo(t)
  check(moneyOf(t) == before and #t.env.onSave().tradeReturns == 1, 'the money is back; the way back is saved')
  moveShares(t, 3, 16, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) == before and #t.env.tradeReturns == 0, 'the share goes back for free')
  moveShares(t, 16, 3, 'PR Share', 1); tick(t, 3)
  check(moneyOf(t) ~= before, 'the next purchase is paid')
  -- Not put back before the round ends: forgotten
  undo(t)
  endRound(t)
  check(#t.env.tradeReturns == 0, 'the end of a round forgets it')
  t.env.tradeReturns = {{company = 12, from = 3, to = 16, count = 1}}
  t.env.newGame(4)
  check(#t.env.tradeReturns == 0, 'a new game too')
end

do -- the draft: cards that move are not trades
  local t = setupTable(4)
  sharesOnCharters(t)
  priceToken(t, 'PR', 100); tick(t, 3)
  t.env.setDraftRunning({true})
  moveShares(t, 12, 2, 'PR Share', 1); tick(t, 3)
  t.env.setDraftRunning({false}); tick(t, 3)
  check(treasury(t, 2) == 400, 'nothing is paid')
end

-- Cards the Bank can move: a pile of plain shares in a zone. A card taken
-- lands in the zone of the board it is sent to.
local function sharePileFake(t, holder, name, count, x)
  local function single(zone, position)
    local c = card(name .. ' Share')
    c.position = position
    c.getPosition = function() return c.position end
    c.getRotation = function() return vec(0, 90, 0) end
    c.setPositionSmooth = function(p)
      for i, o in ipairs(t.zones[zone].cards) do if o == c then table.remove(t.zones[zone].cards, i) break end end
      zone = p[1] > 35 and 16 or holder
      c.position = vec(p[1], p[2], p[3])
      table.insert(t.zones[zone].cards, c)
    end
    table.insert(t.zones[zone].cards, c)
    return c
  end
  local contents = {}
  for i = 1, count do contents[i] = {name = name .. ' Share', guid = name .. i} end
  local pile = {type = 'Deck', position = vec(x, 1, 0)}
  pile.getObjects = function() return contents end
  pile.getPosition = function() return pile.position end
  pile.getRotation = function() return vec(0, 90, 0) end
  pile.takeObject = function(p)
    assert(#contents > 0 and contents[1].guid ~= nil and p.guid ~= nil, 'takes a card by its guid')
    table.remove(contents)
    single(p.position[1] > 35 and 16 or holder, vec(p.position[1], p.position[2], p.position[3]))
  end
  table.insert(t.zones[holder].cards, pile)
  return pile
end
-- GT as in the 6.31 example: $60, 4 shares held by players, 2 in the market, 4 in the treasury
local function gtExample()
  local t = setupTable(4)
  t.zones[1].cards = {card('GT President Share'), card('GT Share')}
  t.zones[2].cards = {card('GT Share')}
  sharePileFake(t, 9, 'GT', 4, 14)
  t.zones[16].cards = {}
  local a, b = card('GT Share'), card('GT Share')
  for _, c in ipairs({a, b}) do
    c.getPosition = function() return vec(38.2, 1, 3.5) end
    c.getRotation = function() return vec(0, 90, 0) end
    c.setPositionSmooth = function(p)
      for i, o in ipairs(t.zones[16].cards) do if o == c then table.remove(t.zones[16].cards, i) break end end
      table.insert(t.zones[9].cards, c)
    end
    table.insert(t.zones[16].cards, c)
  end
  t.env.launched[9] = true
  local gt = priceToken(t, 'GT', 60)
  tick(t, 3)
  endRound(t); tick(t, 3)
  moveToPrice(t, gt, 60); tick(t, 6)      -- the round moved it
  t.env.entityButtonPress9(); tick(t)
  return t, gt
end

do -- issue shares (6.31)
  local t, gt = gtExample()
  local issue, redeem = button(t.bank, 'issueButton'), button(t.bank, 'redeemButton')
  check(issue.label == '[b]ISSUE 1 SHARE[/b]\ngets $50, up to 2' and issue.color == t.env.TAN, 'the example of 6.31, got ' .. issue.label)
  check(button(t.bank, 'getsButton').height == t.env.PAYMENT_HEIGHT, 'the PAYS buttons make room')
  local bank, start = treasury(t, 15), moneyOf(t)
  t.env.issuePressed(nil, 'Red')
  check(moneyOf(t) == start, 'the money follows the card')
  t.env.issuePressed(nil, 'Red')
  check(lastMessage(t):find('Wait for the last share', 1, true) ~= nil, 'one at a time')
  tick(t, 3)
  check(treasury(t, 9) == 50 and treasury(t, 15) == bank - 50 and t.env.shareCounts[16][9] == 3, 'issued one for $50')
  check(priceAt(t, gt) == 60, 'the price stays (6.33)')
  check(logHas(t, 'GT issued 1 share for $50') and plain(t.bank, 'undoButton') == 'UNDO\nGT issued 1', 'logged, can be undone')
  check(redeem.label:find('it issued in this OR', 1, true) ~= nil and redeem.color == t.env.PALE, 'not both in one OR, got ' .. redeem.label)
  t.env.issuePressed(nil, 'Red'); tick(t, 3)
  check(treasury(t, 9) == 100 and issue.label:find('the market is full', 1, true) ~= nil, 'a second one; then the limit, got ' .. issue.label)
  local before = moneyOf(t)
  t.env.issuePressed(nil, 'Red')
  check(moneyOf(t) == before and t.env.shareCounts[16][9] == 4, 'no more')
  -- By hand, past the limit: refused, and the way back is free
  moveShares(t, 9, 16, 'GT Share', 1); tick(t, 3)
  check(moneyOf(t) == before and warnings(t, 'GT cannot issue 1 share: the market is full. Put the shares back on the GT charter') == 1, 'refused by hand too')
  moveShares(t, 16, 9, 'GT Share', 1); tick(t, 3)
  check(moneyOf(t) == before and #t.env.tradeReturns == 0 and warnings(t, 'cannot redeem') == 0, 'and back')
  -- Undo moves the card back by itself
  undo(t); tick(t, 3)
  check(treasury(t, 9) == 50 and t.env.shareCounts[16][9] == 3 and #t.env.tradeReturns == 0, 'undone, with the card, got ' .. t.env.shareCounts[16][9])
  undo(t); tick(t, 3)
  check(moneyOf(t) == start and redeem.color == t.env.PALE and redeem.label:find('costs $70', 1, true) ~= nil, 'and REDEEM is possible again, but for the money: ' .. redeem.label)
  -- Saved with the game, forgotten in the next OR
  t.env.issuePressed(nil, 'Red'); tick(t, 3)
  check(#t.env.onSave().issues == 1, 'what it did is saved')
  endRound(t)
  check(#t.env.issues == 0, 'a new OR')
  undo(t)
  check(#t.env.issues == 1, 'undoing the end of the round brings it back')
end

do -- redeem shares (6.32)
  local t, gt = gtExample()
  transfer(t, 15, 9, '150'); tick(t)
  t.env.entityButtonPress9()
  local redeem = button(t.bank, 'redeemButton')
  check(redeem.label == '[b]REDEEM 1 SHARE[/b]\npays $70, up to 2', 'one price higher, got ' .. redeem.label)
  t.env.redeemPressed(nil, 'Red'); tick(t, 3)
  check(treasury(t, 9) == 80 and t.env.shareCounts[16][9] == 1 and t.env.shareCounts[9][9] == 5, 'redeemed for $70')
  check(plain(t.bank, 'undoButton') == 'UNDO\nGT redeemed 1' and priceAt(t, gt) == 60, 'the price stays')
  check(button(t.bank, 'issueButton').label:find('it redeemed in this OR', 1, true) ~= nil, 'and no issue')
  t.env.redeemPressed(nil, 'Red'); tick(t, 3)
  check(treasury(t, 9) == 10 and redeem.label:find('none in the market', 1, true) ~= nil, 'the last one, got ' .. redeem.label)
  -- After it ran
  undo(t); tick(t, 3)
  payZero(t, 9); tick(t, 3)
  check(redeem.label:find('only before it runs', 1, true) ~= nil, 'not after it ran, got ' .. redeem.label)
end

do -- issue for a forced train (6.86): the price falls first, all shares get one price
  local t, gt = gtExample()
  payZero(t, 9); tick(t, 3)
  moveToPrice(t, gt, 137); tick(t, 4)
  local issue = button(t.bank, 'issueButton')
  check(issue.label == '[b]ISSUE 1 SHARE[/b]\nfor a train: $112', 'one share: to $124, gets $112, got ' .. issue.label)
  local start = moneyOf(t)
  t.env.issuePressed(nil, 'Red'); tick(t, 5)
  check(treasury(t, 9) == 112 and priceAt(t, gt) == 124, 'the first: $112, price $124')
  check(issue.label:find('$88', 1, true) ~= nil, 'two shares bring 2 x $100: the second adds $88, got ' .. issue.label)
  t.env.issuePressed(nil, 'Red'); tick(t, 5)
  check(treasury(t, 9) == 200 and priceAt(t, gt) == 112, 'both got $100, price $112, got ' .. treasury(t, 9))
  check(logHas(t, 'GT issued 1 share for $88, for a forced train'), 'logged')
  undo(t); tick(t, 5)
  check(treasury(t, 9) == 112 and priceAt(t, gt) == 124 and issue.label:find('$88', 1, true) ~= nil, 'undone: one share issued, got ' .. issue.label)
  undo(t); tick(t, 5)
  check(moneyOf(t) == start and priceAt(t, gt) == 137 and issue.label:find('$112', 1, true) ~= nil, 'all undone')
  -- Both at once, dragged by hand
  moveShares(t, 9, 16, 'GT Share', 1); moveShares(t, 9, 16, 'GT Share', 1); tick(t, 5)
  check(treasury(t, 9) == 200 and priceAt(t, gt) == 112, 'two together are the same')
end

do -- issue: no money at the bottom of the track, nothing left over in a new game
  local t, gt = gtExample()
  moveToPrice(t, gt, 10); tick(t, 4)
  check(button(t.bank, 'issueButton').label:find('brings no money', 1, true) ~= nil, 'a $10 price brings $0')
  moveToPrice(t, gt, 60); tick(t, 4)
  t.env.issuePressed(nil, 'Red'); tick(t, 3)
  check(#t.env.issues == 1, 'issued')
  t.env.newGame(4)
  check(#t.env.issues == 0, 'a new game forgets it')
end

do -- where the Bank puts the shares
  local t = gtExample()
  local moved
  t.zones[9].cards[1].takeObject = function(p) moved = p.position end
  t.env.issuePressed(nil, 'Red')
  check(moved[1] == 38.2 and moved[3] == 3.5, 'on the pile of the company')
  t.zones[16].cards = {{type = 'Card', getName = function() return 'PR Share' end, getPosition = function() return vec(38.2, 1, 3.5) end}}
  t.env.moveShares(9, 9, 16, 1)
  check(moved[1] == 38.2 and math.abs(moved[3] - 0.9) < 1e-9, 'or on the first free spot, got ' .. moved[3])
  t.zones[9].cards = {}
  t.env.moveShares(9, 9, 16, 1)
  check(lastMessage(t):find('Move 1 GT share from the GT charter to the Stock Market by hand', 1, true) ~= nil, 'no card found: by hand')
  -- In a Stock Round the buttons are away and the charter does not issue
  local t2 = setupTable(4)
  sharesOnCharters(t2); priceToken(t2, 'PR', 100); tick(t2, 3)
  t2.env.entityButtonPress12()
  check(button(t2.bank, 'issueButton').width == 0 and button(t2.bank, 'getsButton').height == 930, 'not in a Stock Round')
  t2.env.launched[12] = true
  moveShares(t2, 12, 1, 'PR President Share', 1); tick(t2, 3)
  local before = moneyOf(t2)
  moveShares(t2, 12, 16, 'PR Share', 1); tick(t2, 3)
  check(moneyOf(t2) == before, 'no money either')
end

do -- phases begin with the first train on a charter (6.82)
  local t = setupTable(4)
  local boxes = {}
  for i, guid in ipairs(t.env.PHASE_BOXES) do boxes[i] = newZone(t.world, guid) end
  boxes[1].cards = {deck({'2 Train', '2 Train'})}
  boxes[2].cards = {deck({'3/5 or 4 Train', '3/5 or 4 Train'})}
  local function changes()
    local list = {}
    for _, c in ipairs(t.world.setupCalls) do if c.name == 'changePhase' then table.insert(list, c) end end
    return list
  end
  tick(t, 3)
  -- 2 trains: still phase I
  t.zones[12].cards = {card('2 Train'), card('2 Train')}; tick(t, 3)
  check(t.env.gamePhase == 1 and #changes() == 0, 'phase I')
  -- A phase II train while 2 trains are left
  t.zones[6].cards = {card('3/5 or 4 Train')}; tick(t, 5)
  check(t.env.gamePhase == 1 and warnings(t, 'B&O has a phase II train, but 2 of phase I must be sold first (6.81)') == 1, 'warns once, no phase II')
  t.zones[6].cards = {}; tick(t, 3)
  t.zones[6].cards = {card('3/5 or 4 Train')}; tick(t, 3)
  check(warnings(t, 'must be sold first') == 2, 'warns again the next time')
  t.zones[6].cards = {}; tick(t, 3)
  -- Sold out: the next one counts, after it stays
  boxes[1].cards = {}
  transfer(t, 1, 15, '10')
  local held = card('3/5 or 4 Train'); held.held_by_color = 'Red'
  t.zones[6].cards = {held}; tick(t, 4)
  check(t.env.gamePhase == 1, 'not while it is held')
  t.zones[6].cards = {card('3/5 or 4 Train')}; tick(t)
  check(t.env.gamePhase == 1, 'not before it stays')
  tick(t)
  check(t.env.gamePhase == 2 and logHas(t, 'Phase II begins: B&O has the first train'), 'phase II')
  check(warnings(t, 'Phase II begins. Green tiles') == 1 and #changes() == 1, 'says what it does')
  check(#t.env.undoHistory == 1, 'undo stays')
  -- Phase III: the Mail Contract of a corporation stays
  boxes[2].cards = {}
  t.zones[7].cards = {card('Mail Contract')}; tick(t, 3)
  local asked
  t.world.Global.call = function(name, p) if name == 'changePhase' then asked = p end end
  t.zones[6].cards = {card('3/5 or 4 Train'), card('4/6 or 5 Train')}; tick(t, 3)
  check(t.env.gamePhase == 3 and asked.phase == 3 and asked.keepMail == true, 'phase III keeps the Mail Contract')
  check(#asked.closed == 2 and warnings(t, 'The Mail Contract stays with C&O') == 1, 'both independents close')
  check(t.env.onSave().gamePhase == 3, 'the phase is saved')
  -- Phased out trains: gone after the run, and not counted
  endRound(t); tick(t, 2)
  payZero(t, 12)
  check(warnings(t, 'PR ran: remove its 2 phased out trains (6.69)') == 1, 'PR loses its 2 trains after it runs')
  payZero(t, 6)
  check(warnings(t, 'B&O ran: remove') == 0, 'B&O has none')
  t.zones[12].cards = {card('2 Train'), deck({'4/6 or 5 Train', '4/6 or 5 Train', '3/5 or 4 Train'})}; tick(t, 4)
  check(warnings(t, 'PR has 4 trains') == 0 and warnings(t, 'the limit is 3') == 0, 'three that count: at the limit')
  t.zones[12].cards[2] = deck({'4/6 or 5 Train', '4/6 or 5 Train', '3/5 or 4 Train', '3/5 or 4 Train'}); tick(t, 5)
  check(warnings(t, 'PR has 4 trains, and the limit is 3: it turns in 1 for no money (6.83)') == 1, 'one too many, said once')
  -- Phase IV: the limit falls to 2 and the II trains stop counting
  t.zones[12].cards[2] = deck({'4/6 or 5 Train', '4/6 or 5 Train', '4/6 or 5 Train'}); tick(t, 3)
  t.zones[6].cards = {card('6 or 7/8 Train')}; tick(t, 3)
  check(t.env.gamePhase == 4 and asked.phase == 4 and #asked.closed == 0, 'phase IV')
  check(warnings(t, 'PR has 3 trains, and the limit is 2') == 1, 'the new limit')
  -- Loading
  local saved = t.env.onSave()
  local t2 = setupTable(0)
  t2.env.onLoad(saved)
  check(t2.env.gamePhase == 4, 'the phase is loaded')
  saved.gamePhase, saved.phaseIII = nil, true
  t2 = setupTable(0); t2.env.onLoad(saved)
  check(t2.env.gamePhase == 3, 'an older save knows phase III')
  -- The Mail Contract of a player closes
  local t3 = setupTable(4)
  t3.world.Global.call = function(name, p) if name == 'changePhase' then asked = p end end
  t3.zones[1].cards = {card('Mail Contract')}; tick(t3, 3)
  toPhase(t3, 3)
  check(t3.env.gamePhase == 3 and asked.keepMail == false, 'a player loses the Mail Contract')
  check(t3.env.independents[14].status == 'closed', 'both phases at once when the boxes are empty')
end

do -- Global.lua moves the pieces of a phase change
  local function phaseWorld()
    local world, env, bag = setupWorld()
    local all = {}
    world.getAllObjects = function()
      local list = {}
      for _, o in ipairs(all) do if not o.gone and not contains_(bag.contents, o.guid) then table.insert(list, o) end end
      return list
    end
    local w = {world = world, env = env, bag = bag}
    function w.card(guid, name, zone)
      local c = addPiece(world, guid, 0, 0)
      c.type = 'Card'
      c.getName = function() return name end
      c.getGUID = function() return guid end
      c.getRotation = function() return c.rotation end
      c.rotation = vec(0, 90, 0)
      table.insert(all, c)
      if zone ~= nil then table.insert(zone.cards, c) end
      return c
    end
    function w.deck(guid, names, zone)
      local d = addPiece(world, guid, 5, 5)
      d.type = 'Deck'
      local contents = {}
      for i, name in ipairs(names) do contents[i] = {name = name, guid = guid .. i} end
      d.getName = function() return '' end
      d.getGUID = function() return guid end
      d.getObjects = function() return contents end
      d.takeObject = function(p)
        for i, inside in ipairs(contents) do
          if inside.guid == p.guid then
            table.remove(contents, i)
            p.callback_function(w.card(inside.guid, inside.name))
            return
          end
        end
        error('not in the deck')
      end
      d.contents = contents
      table.insert(all, d)
      if zone ~= nil then table.insert(zone.cards, d) end
      return d
    end
    function w.zone(name) return newZone(world, env.CORPORATIONS[name].zone) end
    function w.away(guid) return contains_(bag.contents, guid) end
    addPiece(world, env.PHASE_MARKER, 0, 0)
    for _, c in pairs(env.CORPORATIONS) do newZone(world, c.zone) end
    return w
  end

  local w = phaseWorld()
  local env = w.env
  local pr, ny = w.zone('PR'), w.zone('NY')
  local own = w.card('own', '2 Train', pr)
  local stack = w.deck('stack', {'PR Share', '2 Train', '3/5 or 4 Train'}, ny)
  w.card('returned', '2 Train')
  w.card('5c5afc', 'Big 4 2-train'); local ms = w.card('94f183', 'Michigan Southern 2-train')
  -- The Lake Shore Line lies in a pile of shares
  w.world.objects[env.PRIVATES['Lake Shore Line'].card] = nil
  local pile = w.deck('pile', {'B&O Share', 'B&O Share'})
  pile.contents[1] = {name = 'Lake Shore Line', guid = env.PRIVATES['Lake Shore Line'].card}
  env.changePhase({phase = 3, closed = {'Big 4'}, keepMail = true})
  check(w.world.objects[env.PHASE_MARKER].position.x == env.PHASE_SPOTS[3][1], 'the phase marker moves')
  check(own.rotation.y == 180 and not w.away('own'), 'a 2 train of a corporation turns sideways')
  check(w.world.objects.stack2.rotation.y == 180 and #stack.contents == 2, 'also out of a deck, alone')
  check(w.away('returned'), 'a 2 train nobody owns goes away')
  check(w.away('5c5afc') and w.away('92e068'), 'the closed Big 4 loses its train and token')
  check(ms.rotation.y == 180 and not w.away('45a20f'), 'the bought Michigan Southern does not')
  for name, private in pairs(env.PRIVATES) do
    check(w.away(private.card) == (name ~= 'Mail Contract'), name .. ' at phase III')
    for _, token in ipairs(private.tokens or {}) do check(not w.away(token), 'the markers of ' .. name .. ' stay') end
  end
  check(#pile.contents == 1, 'the shares of the pile stay')

  local two = w.card('two', '3/5 or 4 Train', pr)
  w.card('turnedIn', '3/5 or 4 Train')
  env.changePhase({phase = 4, closed = {}, keepMail = false})
  for name, private in pairs(env.PRIVATES) do
    for _, token in ipairs(private.tokens or {}) do check(w.away(token), 'the markers of ' .. name .. ' go at phase IV') end
  end
  check(w.away('own') and w.away('stack2') and w.away('94f183'), 'the last 2 trains go')
  check(two.rotation.y == 180 and not w.away('two') and w.away('turnedIn'), 'the II trains phase out')
  check(not w.away(env.PRIVATES['Mail Contract'].card), 'the Mail Contract stays')

  w = phaseWorld()
  w.card('a', '2 Train')
  w.env.changePhase({phase = 2, closed = {}, keepMail = false})
  check(#w.bag.contents == 0 and w.world.objects[w.env.PHASE_MARKER].position.x == w.env.PHASE_SPOTS[2][1], 'phase II only moves the marker')
  w.env.changePhase({phase = 3, closed = {}, keepMail = false})
  check(w.away(w.env.PRIVATES['Mail Contract'].card), 'a Mail Contract of a player goes')
end

do -- the bank runs out: the game ends after the second OR of this set (10.1)
  for players, added in pairs({[2] = 5000, [3] = 5500, [4] = 4500, [5] = 3000}) do
    local t = setupTable(players)
    local bank = treasury(t, 15)
    transfer(t, 15, 1, tostring(bank - 1))
    check(not t.env.bankBroken and t.env.endSet == nil, 'one dollar left')
    transfer(t, 15, 1, '1')
    check(t.env.bankBroken and treasury(t, 15) == added, players .. ' players: $' .. added .. ' goes in, got ' .. treasury(t, 15))
    transfer(t, 15, 1, tostring(added + 100))
    check(treasury(t, 15) == -100, 'only once; the bank goes on paying')
  end

  local t = setupTable(4)
  local pr = priceToken(t, 'PR', 100)
  tick(t, 3)
  endRound(t); endRound(t); endRound(t)
  check(t.env.roundSet == 2 and t.env.currentRound == 1, 'Stock Round 2')
  local before = moneyOf(t)
  transfer(t, 15, 1, '9000')
  check(t.env.endSet == 2 and warnings(t, 'The game ends after OR 2.2 (10.1)') == 1, 'says when')
  -- Undo: the $500s go back too
  undo(t)
  check(moneyOf(t) == before and not t.env.bankBroken and t.env.endSet == nil, 'undone')
  transfer(t, 15, 1, '9000')
  local saved = t.env.onSave()
  local t2 = setupTable(0); t2.env.onLoad(saved)
  check(t2.env.bankBroken and t2.env.endSet == 2, 'saved and loaded')
  endRound(t)
  check(warnings(t, 'OR 2.1 begins. Pay the private income first (PRIVATE INCOME on the Bank). The game ends after OR 2.2') == 1, 'OR 2.1 says it')
  check(label(t.map, 'roundButton') == '[b]END OR 2.1[/b]', 'not the last one')
  endRound(t)
  check(warnings(t, 'This is the last round of the game') == 1, 'OR 2.2 says it')
  check(label(t.map, 'roundButton') == '[b]END THE GAME[/b]', 'the button ends the game, got ' .. label(t.map, 'roundButton'))
  -- The scores
  local shown
  t.world.Global.call = function(name, p) if name == 'showScores' then shown = p.scores end end
  t.env.gameEntities[1].treasury, t.env.gameEntities[2].treasury = 500, 800
  t.env.gameEntities[3].treasury, t.env.gameEntities[4].treasury = 300, 10
  t.env.launched[12] = true; t.env.launched[11] = true
  moveToPrice(t, pr, 100)
  t.zones[1].cards = {card('PR President Share'), card('PR Share'), card('NY Share')}   -- NY has no price
  t.zones[3].cards = {card('Mail Contract'), card('Big 4')}
  tick(t, 5)
  t.env.gameEntities[3].treasury = 300
  t.env.nextRoundPressed({'Red'})
  check(shown == nil and label(t.map, 'roundButton') == '[b]CLICK AGAIN TO CONFIRM[/b]', 'asks first')
  pr.held_by_color = 'Red'
  pr.position = vec(0, 5, 18); tick(t)
  t.env.nextRoundPressed({'Red'})
  if shown ~= nil then check(false, 'waits for the price token') end
  check(lastMessage(t):find('Wait for the price tokens', 1, true) ~= nil, 'says so, got ' .. lastMessage(t))
  pr.held_by_color = nil
  moveToPrice(t, pr, 100); tick(t, 4)
  local rounds = t.env.currentRound
  t.env.nextRoundPressed({'Red'}); t.env.nextRoundPressed({'Red'})
  check(#shown == 4 and shown[1].seat == 1 and shown[2].seat == 2, 'a tie: by seat')
  check(shown[1].total == 800 and shown[1].cash == 500 and shown[1].shares == 300 and shown[1].winner and shown[2].winner, 'both win')
  check(shown[3].seat == 3 and shown[3].privates == 120 and shown[3].total == 420 and not shown[3].winner, 'before phase III the privates count, without the debt')
  check(logHas(t, 'End of the game. Seat 1 and Seat 2 win with $800') and logHas(t, '3. Seat 3 $420: cash $300, shares $0, privates $120'), 'in the log')
  check(t.env.currentRound == rounds and label(t.map, 'roundButton') == '[b]END THE GAME[/b]', 'can be counted again')
  t.env.gamePhase = 3
  t.env.gameEntities[2].treasury = 801
  t.env.nextRoundPressed({'Red'}); t.env.nextRoundPressed({'Red'})
  check(shown[1].seat == 2 and not shown[2].winner and shown[3].privates == 0, 'after phase III they do not')
  check(warnings(t, 'End of the game. Seat 2 wins with $801!') == 1, 'one winner')
  t.env.newGame(4)
  check(not t.env.bankBroken and t.env.endSet == nil, 'a new game starts over')
end

do -- 2 players: the last phase IV train
  local t = setupTable(2)
  tick(t, 3)
  t.env.gamePhase = 4
  t.zones[12].cards = {card('6 or 7/8 Train'), card('6 or 7/8 Train')}
  t.zones[11].cards = {card('6 or 7/8 Train')}; tick(t, 3)
  check(t.env.endSet == nil, 'one left')
  t.zones[11].cards = {deck({'6 or 7/8 Train', '6 or 7/8 Train'})}; tick(t, 5)
  check(t.env.endSet == 2 and warnings(t, 'The last phase IV train is bought: the game ends after OR 2.2') == 1, 'one set later, said once')
  transfer(t, 15, 1, '9000')
  check(t.env.endSet == 1, 'sooner when the bank runs out')
  undo(t)
  check(t.env.endSet == 2, 'undone: the train still ends it')
  local t3 = setupTable(3)
  t3.env.gamePhase = 4
  t3.zones[11].cards = {deck({'6 or 7/8 Train', '6 or 7/8 Train', '6 or 7/8 Train', '6 or 7/8 Train'})}; tick(t3, 4)
  check(t3.env.endSet == nil, 'only with 2 players')
end

do -- the score window
  local world, env = setupWorld()
  world.Player = setmetatable({}, {__index = function(_, color) return {seated = color == 'Red', steam_name = 'Ana'} end})
  world.getSeatedPlayers = function() return {'Red', 'Blue'} end
  env.showScores({scores = {
    {seat = 2, name = 'Seat 2', cash = 500, shares = 300, privates = 0, total = 800, winner = true},
    {seat = 1, name = 'Seat 1', cash = 1, shares = 0, privates = 40, total = 41},
  }})
  local ui = world.ui
  check(ui.scorePanel.active == 'true' and ui.scorePanel.visibility == 'Grey|Black|Red|Blue', 'everyone sees it')
  check(ui.score1Name.value == 'Seat 2 - Ana' and ui.score2Name.value == 'Seat 1' and ui.score1Total.value == '$800', 'names and totals')
  check(ui.score1Privates.value == '-' and ui.score2Privates.value == '$40', 'privates')
  check(ui.score1.color ~= ui.score2.color and ui.score3.active == 'false', 'the winner stands out; rows not used are away')
  env.closeScores({color = 'Red'})
  check(ui.scorePanel.visibility == 'Grey|Black|Blue' and ui.scorePanel.active == 'true', 'Red closes it only for Red')
  for _, color in ipairs({'Blue', 'Grey', 'Black'}) do env.closeScores({color = color}) end
  check(ui.scorePanel.active == 'false', 'closed for all')
  -- The list prices match the draft's
  local t = setupTable(2)
  for name, price in pairs(env.PRICES) do
    local debt = env.PRIVATE_INFO[name].price and tonumber(env.PRIVATE_INFO[name].price:match('%+ %$(%d+)')) or 0
    check(t.env.PRIVATE_PRICES[name] == price - debt, 'list price of ' .. name)
  end
end

print(string.format('%d passed, %d failed', passed, failures))
os.exit(failures == 0 and 0 or 1)
