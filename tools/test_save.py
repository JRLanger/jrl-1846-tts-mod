#!/usr/bin/env python3
"""Makes a test save in the middle of a game, from a save that build.py wrote.

Usage (from the "JRL Mod" folder):
  python3 Mod/tools/test_save.py <built save .json> <output .json> [save name]

The game: 5 players, the start of Stock Round 2 (after OR 1.2). Five
corporations are launched, with their price tokens on the track and their
home tokens on the map; ER and IC are still free. Every seat has two
privates, one is on a charter, Big 4 and Michigan Southern are funded, the
first four corporations own a 2-train, and every seat and treasury has money.
End the Stock Round and B&O (shares in the Stock Market) falls while C&O
(100% held by players) rises; PR has a President with shares to sell.

Positions follow the scripts: the share price track in Bank.lua (9d, 9f),
the draft's private spots on the seats and the markers in Global.lua.
"""
import copy
import json
import random
import sys

SEATS = ['dbf0d5', '1bcbb3', '78805b', '3f5103', '28fb48']
STOCK_MARKET = (21.17, 4.58)
REMOVED_BAG = 'ba9001'

# Share price track (Bank.lua 9d, 9f)
PRICE_TRACK = [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 112, 124, 137, 150,
               165, 180, 195, 212, 230, 250, 270, 295, 320, 345, 375, 405, 440, 475, 510, 550]
TRACK_X0, TRACK_PITCH = -20.139, 1.1724
ROW_TOP_Z, ROW_PITCH = 18.45, 0.75
MAP_TOKEN_Y = 0.9

# Corporations (Global.lua CORPORATIONS): charter, share deck, token supply, first token, home
CORPS = {
    'B&O': {'charter': (-29.5, 12.95), 'deck': '9f6c6c', 'supply': 'c6eb22', 'home_token': 'b0a001', 'home': (2.93, 1.24)},
    'C&O': {'charter': (-40.0, 5.95), 'deck': '482be2', 'supply': 'fc8e1c', 'home_token': 'd93057', 'home': (-2.51, -2.44)},
    'GT': {'charter': (-40.0, 12.95), 'deck': '1975ad', 'supply': 'dd21b8', 'home_token': 'ac81a2', 'home': (-1.16, 12.72)},
    'NY': {'charter': (-40.0, 19.95), 'deck': 'bee6e3', 'supply': '278d54', 'home_token': '8d9226', 'home': (3.47, 8.18)},
    'PR': {'charter': (-40.0, -1.05), 'deck': '81fd22', 'supply': '64aa09', 'home_token': 'de813b', 'home': (3.93, 3.71)},
}

# The game. Shares: (holder, corporation, plain shares, President certificate?).
# holder: seat number, or 'market'. The rest stay in the treasury deck.
PRICES = [('PR', 112), ('NY', 100), ('B&O', 80), ('C&O', 70), ('GT', 70)]   # GT came after C&O: below it
SHARES = [
    (1, 'PR', 2, True), (2, 'PR', 1, False), (3, 'PR', 1, False), ('market', 'PR', 1, False),
    (2, 'NY', 2, True), (1, 'NY', 1, False), (5, 'NY', 1, False),
    (3, 'B&O', 1, True), (4, 'B&O', 1, False), ('market', 'B&O', 2, False),
    (4, 'C&O', 3, True), (1, 'C&O', 2, False), (2, 'C&O', 1, False), (5, 'C&O', 2, False),
    (5, 'GT', 1, True),
]
PRIVATES = {   # card GUIDs (Global.lua PRIVATES)
    1: ['e5ffba', '9b78bd'],    # Michigan Southern, Steamboat Company
    2: ['d44637', 'e7b9ac'],    # Big 4, Lake Shore Line
    3: ['4cfc24', 'ccde9a'],    # Meat Packing Company, Michigan Central
    4: ['0b55c4', 'ae0419'],    # Chicago and Western Indiana, Boomtown
    5: ['4a6215'],              # Mail Contract
}
ON_CHARTER = {'NY': 'c3c9ad'}   # Ohio & Indiana, sold to NY
MARKERS = {'9b78bd': ['91f9d9', '590e53'], '4cfc24': ['0d5d21', 'f89b95'], 'ae0419': ['ae0420', 'ae0421']}
REMOVED = ['045d33', 'ae0418',   # Tunnel Blasting (blue), Little Miami (orange): 5 players remove one of each
           '50cd9e', 'd643a3', 'a7faec', '2d90aa', '3a70bf']   # the player cards
INDEPENDENT_TOKENS = {'45a20f': (-3.02, 10.41), '92e068': (-10.47, 1.42)}   # Detroit, Indianapolis
TRAINS_DECK, TRAINS_TO = '7b3479', ['PR', 'NY', 'B&O', 'C&O']
PRIORITY_DEAL, PRIORITY_SEAT = '9dbf1b', 2

MONEY = {1: 185, 2: 240, 3: 160, 4: 205, 5: 310,                       # seats
         6: 150, 7: 95, 9: 210, 11: 300, 12: 230, 13: 40, 14: 70}     # B&O, C&O, GT, NY, PR, Big 4, MS
BANK_SIZE = 9000
LOG = ['Starting new 5 players game', 'Test save: Stock Round 2 of a 5 player game']


def main():
    source, output = sys.argv[1], sys.argv[2]
    name = sys.argv[3] if len(sys.argv) > 3 else 'JRL 1846 Test'
    save = json.load(open(source, encoding='utf-8'))
    objects = save['ObjectStates']
    by_guid = {o['GUID']: o for o in objects}
    used = set(by_guid)
    rng = random.Random(1846)

    def new_guid():
        while True:
            guid = '%06x' % rng.randrange(16 ** 6)
            if guid not in used:
                used.add(guid)
                return guid

    def place(obj, x, z, y=None, rot_y=None):
        t = obj['Transform']
        t['posX'], t['posZ'] = x, z
        if y is not None:
            t['posY'] = y
        if rot_y is not None:
            t['rotX'], t['rotY'], t['rotZ'] = 0.0, rot_y, 0.0

    def seat_xz(seat):
        t = by_guid[SEATS[seat - 1]]['Transform']
        return t['posX'], t['posZ']

    def board_y(seat):
        return by_guid[SEATS[seat - 1]]['Transform']['posY'] + 0.5

    # Cards out of a deck: one card, or a new deck of several
    def take_cards(deck_guid, nickname, count):
        deck = by_guid[deck_guid]
        taken = []
        for card in list(deck['ContainedObjects']):
            if len(taken) < count and card['Nickname'] == nickname:
                deck['ContainedObjects'].remove(card)
                taken.append(card)
        assert len(taken) == count, (deck_guid, nickname, count)
        deck['DeckIDs'] = [c['CardID'] for c in deck['ContainedObjects']]
        return taken

    def pile(cards, template_guid, x, z, y):
        if len(cards) == 1:
            card = copy.deepcopy(cards[0])
            card['GUID'] = new_guid()
            place(card, x, z, y, 90.0)
            return card
        deck = copy.deepcopy(by_guid[template_guid])
        deck['GUID'] = new_guid()
        deck['ContainedObjects'] = copy.deepcopy(cards)
        for c in deck['ContainedObjects']:
            c['GUID'] = new_guid()
        deck['DeckIDs'] = [c['CardID'] for c in cards]
        deck['Nickname'] = ''
        place(deck, x, z, y, 90.0)
        return deck

    added = []
    # Shares: President certificate and shares of one corporation together
    share_slots = {}     # seat -> next share spot
    market_row = 0
    for holder, corp, count, president in SHARES:
        info = CORPS[corp]
        cards = take_cards(info['deck'], corp + ' President Share', 1) if president else []
        cards += take_cards(info['deck'], corp + ' Share', count)
        if holder == 'market':
            x, z, y = STOCK_MARKET[0] - 1.8, STOCK_MARKET[1] + 3.5 - market_row * 2.6, 1.0
            market_row += 1
        else:
            sx, sz = seat_xz(holder)
            slot = share_slots.get(holder, 0)
            share_slots[holder] = slot + 1
            # Two spots in the top row (the privates' second row), a third beside the privates
            spots = [(-3.4, 1.2), (0.0, 1.2), (3.4, -1.2)]
            dx, dz = spots[slot]
            x, z, y = sx + dx, sz + dz, board_y(holder)
        added.append(pile(cards, info['deck'], x, z, y))

    # Privates on the seats, where the draft puts them, with their markers
    for seat, guids in PRIVATES.items():
        sx, sz = seat_xz(seat)
        for slot, guid in enumerate(guids):
            x, z, y = sx - 3.4 + slot * 3.4, sz - 1.2, board_y(seat)
            place(by_guid[guid], x, z, y, 90.0)
            for i, marker in enumerate(MARKERS.get(guid, [])):
                dx = -0.7 if i == 0 else 0.7
                place(by_guid[marker], x + dx, z - 0.45, y + 0.3)
    for corp, guid in ON_CHARTER.items():
        cx, cz = CORPS[corp]['charter']
        place(by_guid[guid], cx + 1.6, cz - 1.9, 1.0, 90.0)

    # 2-trains on the first four charters
    trains = take_cards(TRAINS_DECK, '2 Train', len(TRAINS_TO))
    for corp, card in zip(TRAINS_TO, trains):
        cx, cz = CORPS[corp]['charter']
        added.append(pile([card], TRAINS_DECK, cx - 1.8, cz - 1.9, 1.0))

    # Price tokens from the supply stacks, home tokens on the map
    rows = {}
    for corp, price in PRICES:
        info = CORPS[corp]
        column = PRICE_TRACK.index(price)
        row = rows.get(column, 0)
        rows[column] = row + 1
        stack = by_guid[info['supply']]
        stack['Number'] -= 1
        token = copy.deepcopy(stack)
        token['GUID'] = new_guid()
        token['Name'] = 'Custom_Tile'
        token.pop('Number', None)
        place(token, TRACK_X0 + (column + 0.5) * TRACK_PITCH, ROW_TOP_Z - row * ROW_PITCH, MAP_TOKEN_Y)
        added.append(token)
        hx, hz = info['home']
        place(by_guid[info['home_token']], hx, hz, MAP_TOKEN_Y)
    for guid, (x, z) in INDEPENDENT_TOKENS.items():
        place(by_guid[guid], x, z, MAP_TOKEN_Y)

    # Removed privates and the player cards go in the Removed at setup bag
    bag = by_guid[REMOVED_BAG]
    for guid in REMOVED:
        bag.setdefault('ContainedObjects', []).append(by_guid[guid])
        objects.remove(by_guid[guid])

    px, _ = seat_xz(PRIORITY_SEAT)
    place(by_guid[PRIORITY_DEAL], px, -21.8)
    objects.extend(added)

    # The Bank's saved state
    entities = {str(e): {'treasury': MONEY.get(e, 0)} for e in range(1, 15)}
    entities['15'] = {'treasury': BANK_SIZE - sum(MONEY.values())}
    log = ['%d - %s' % (i + 1, line) for i, line in enumerate(LOG)]
    by_guid['b539bd']['LuaScriptState'] = json.dumps({
        'gameEntities': entities,
        'gameLog': list(reversed(log)),
        'independents': [{'entity': 13, 'funded': True, 'status': 'open'},
                         {'entity': 14, 'funded': True, 'status': 'open'}],
        'phaseIII': False, 'incomePaid': False, 'gamePlayers': 5,
        'currentRound': 1, 'roundSet': 2,
        'gameStarted': True, 'autoSetup': True, 'autoDraft': True, 'draftRunning': False,
        'removedEntities': [],
    })
    save['SaveName'] = name
    with open(output, 'w', encoding='utf-8') as f:
        json.dump(save, f, indent=2)
    print('Wrote %s: Stock Round 2, 5 players, %d pieces added' % (output, len(added)))


if __name__ == '__main__':
    main()
