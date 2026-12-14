"""Table layout for the start of a game: puts every loose piece on an exact grid.

build.py calls apply(save). Positions are world coordinates (x to the right,
z away from the players). Sizes were measured in TTS with getBoundsNormalized,
and the spots on the charters and the map were measured on their images.
Only x, z and rotation change: heights (y), scales and locked objects stay.
"""

# --------------------------------------------------------------------------
# Sizes and fixed objects
# --------------------------------------------------------------------------

CARD_W, CARD_D = 3.06, 2.14        # a card turned sideways (rotY 90)
HEX_W, HEX_D = 2.50, 2.88          # a map tile at rotY 210 (point up)
FELT_TOP, FELT_LEFT, FELT_RIGHT = 24.05, -47.9, 47.9

MAP_X0, MAP_X1, MAP_Z0, MAP_Z1 = -21.48, 16.82, -9.97, 23.07   # locked
BANK_X1, BANK_Z = 16.18, 4.58                                  # locked
MAP_CX = (MAP_X0 + MAP_X1) / 2

# --------------------------------------------------------------------------
# Charters (left): 2 columns, top row level with the top of the map
# --------------------------------------------------------------------------

CHARTER_H = 6.24
CHARTER_COLUMNS = (-40.0, -29.5)
CHARTER_PITCH = 7.0
CHARTER_ROW0 = MAP_Z1 - CHARTER_H / 2

# name: (GUID, column, row, width, zone GUID, share deck GUID)
CHARTERS = {
    'NY':  ('ae2232', 0, 0, 9.48, '2216e5', 'bee6e3'),
    'IC':  ('12f343', 1, 0, 9.48, 'a0f3db', '8b17b5'),
    'GT':  ('e229e0', 0, 1, 9.40, 'b1cba2', '1975ad'),
    'B&O': ('69f0bf', 1, 1, 9.48, 'ac5e99', '9f6c6c'),
    'C&O': ('5c9deb', 0, 2, 9.40, '15e5d5', '482be2'),
    'ER':  ('755642', 1, 2, 9.40, '3168d5', 'a79b60'),
    'PR':  ('8da37d', 0, 3, 9.47, '80566d', '81fd22'),
}

# Token circles printed on each charter, as fractions of its width (from the
# left); all sit at 0.25 of its height (from the top).
TOKEN_SPOTS = {
    'GT': (0.1625, 0.26, 0.3575),
    'PR': (0.068, 0.165, 0.262, 0.358, 0.447),
}
FOUR_TOKEN_SPOTS = (0.1125, 0.209, 0.306, 0.403)
TOKEN_SPOT_Y = 0.25
TREASURY_SPOT = (0.74, 0.50)       # centre of the open treasury box

# Independent railroads, in the row under the charters. Each board holds its
# 2-train card (lower left) and its station token (upper left).
INDEPENDENTS = {
    'Big 4':             ('231f80', 0, 'Big 4 2-train', 'Big 4 Token'),
    'Michigan Southern': ('36b3f7', 1, 'Michigan Southern 2-train', 'Michigan Southern Token'),
}
BOARD_W, BOARD_H = 9.45, 6.23

# --------------------------------------------------------------------------
# Private companies (under the map, centred), in setup order
# --------------------------------------------------------------------------

PRIVATE_PITCH_X = CARD_W + 0.8
PRIVATE_ROWS = [
    # always in the game
    ['Big 4', 'Michigan Southern', 'Chicago and Western Indiana', 'Mail Contract'],
    # blue square group, then orange circle group (setup removes from these)
    ['Boomtown', 'Steamboat Company', 'Meat Packing Company', 'Tunnel Blasting Company',
     'Lake Shore Line', 'Michigan Central', 'Ohio & Indiana', 'Little Miami'],
    # one player card per player, and the priority deal
    ['Player Card 1', 'Player Card 2', 'Player Card 3', 'Player Card 4', 'Player Card 5', 'Priority Deal'],
]
PRIVATE_ROW_Z = [MAP_Z0 - 0.7 - CARD_D / 2]
PRIVATE_ROW_Z.append(PRIVATE_ROW_Z[0] - CARD_D - 0.8)
PRIVATE_TOKEN_Z = PRIVATE_ROW_Z[1] - CARD_D / 2 - 0.65
PRIVATE_ROW_Z.append(PRIVATE_TOKEN_Z - 0.65 - CARD_D / 2)
# tokens that go under their private card
PRIVATE_TOKENS = {
    'Boomtown': ['Pork Production Token', 'Pork Production Token'],
    'Steamboat Company': ['Steamboat Port Token', 'Steamboat Corporation Token'],
    'Meat Packing Company': ['Meat Packing Token', 'Meat Packing Token'],
}

# --------------------------------------------------------------------------
# Map spots (measured on the map image)
# --------------------------------------------------------------------------

PHASE_BOX_X = (0.47, 4.98, 9.49, 14.00)        # phase I-IV train boxes
TRAIN_DECKS = [('7b3479', '193002'), ('a30b56', 'dad55e'),
               ('1df6a8', '0fe74f'), ('efb4b9', '78823b')]  # (deck, zone)
TRAIN_DECK_Z, TRAIN_ZONE_Z = -7.60, -6.93
PHASE_MARKER = ('18e8a9', -1.11, -4.15)        # on the phase I circle
ROUND_MARKER = ('b0820d', -5.62, -5.74)        # on the Stock Round circle

TOKEN_SUPPLY_ORDER = ['B&O', 'C&O', 'ER', 'GT', 'IC', 'NY', 'PR']
TOKEN_SUPPLY_PITCH = 1.6
TOKEN_SUPPLY_Z = (MAP_Z1 + FELT_TOP) / 2

# --------------------------------------------------------------------------
# Right side: Stock Market next to the Bank, then the map tiles by colour
# --------------------------------------------------------------------------

STOCK_MARKET = ('98515e', 'dd4497', 8.18)      # tile, zone, width
STOCK_MARKET_X = BANK_X1 + 0.9 + 8.18 / 2

HEX_COLUMNS = 6
HEX_PITCH_X = HEX_W + 0.8
HEX_PITCH_Z = HEX_D + 0.8
HEX_GROUP_GAP = 0.6
HEX_AREA_X0 = STOCK_MARKET_X + 8.18 / 2 + 1.0
HEX_X0 = HEX_AREA_X0 + ((FELT_RIGHT - 0.6 - HEX_AREA_X0) - ((HEX_COLUMNS - 1) * HEX_PITCH_X + HEX_W)) / 2 + HEX_W / 2
HEX_Z0 = FELT_TOP - 0.6 - HEX_D / 2
HEX_COLORS = [
    ('yellow', [5, 6, 7, 8, 9, 57, 291, 292, 293]),
    ('green', [14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 294, 295, 296, 298, 619]),
    ('brown', [39, 40, 41, 42, 43, 44, 45, 46, 47, 70, 297, 299, 611]),
    ('grey', [51, 290, 300]),
]

# --------------------------------------------------------------------------
# Seats: evenly spaced on the table edge, symmetric around the centre
# --------------------------------------------------------------------------

SEAT_Z = -27.57
SEAT_PITCH = 21.3
SEATS = [('dbf0d5', '1bcaf0', 'White'), ('1bcbb3', '90cb08', 'Red'), ('78805b', '91956e', 'Green'),
         ('3f5103', 'fd9fc1', 'Yellow'), ('28fb48', 'f282f1', 'Blue')]


HAND_Y = 2.5
HAND_Z = -34.5             # the table ends at z -32; the seat boards reach -30.7
HAND_SCALE = (9.5, 5.0, 4.0)
# Bag for the pieces the setup removes: off the felt, on the left wooden edge
# of the table below the rulebook, with a gap (the PDF reaches z -1.2; the bag is
# 1.9 deep). build.py adds it at a height that drops it onto the wood.
REMOVED_BAG = ('ba9001', -53.5, -4.2)


def _place(obj, x, z, rot_y=None, flat=True):
    t = obj['Transform']
    t['posX'], t['posZ'] = round(x, 3), round(z, 3)
    if rot_y is not None:
        t['rotY'] = rot_y
    if flat:
        t['rotX'], t['rotZ'] = 0.0, 0.0


def _charter_xz(column, row):
    return CHARTER_COLUMNS[column], CHARTER_ROW0 - row * CHARTER_PITCH


def _on_board(cx, cz, w, h, fx, fy):
    """World point at fractions (fx from the left, fy from the top) of a board."""
    return cx - w / 2 + fx * w, cz + h / 2 - fy * h


def apply(save):
    """Moves the pieces. Returns how many objects it placed."""
    objects = save['ObjectStates']
    by_guid = {o['GUID']: o for o in objects}
    placed = set()

    def put(guid, x, z, rot_y=None, flat=True):
        _place(by_guid[guid], x, z, rot_y, flat)
        placed.add(guid)

    def loose(name, kind=None):
        found = [o for o in objects if o.get('Nickname') == name and (kind is None or o['Name'] == kind)]
        return sorted(found, key=lambda o: (o['Transform']['posX'], o['GUID']))

    # Charters, their zones, tokens and share decks
    for name, (guid, column, row, width, zone, deck) in CHARTERS.items():
        cx, cz = _charter_xz(column, row)
        put(guid, cx, cz, 180.0)
        put(zone, cx, cz, flat=False)
        tokens = loose(name + ' Token', 'Custom_Tile')
        spots = TOKEN_SPOTS.get(name, FOUR_TOKEN_SPOTS)
        if len(tokens) != len(spots):
            raise ValueError('%s has %d tokens and %d spots' % (name, len(tokens), len(spots)))
        for token, fx in zip(tokens, spots):
            x, z = _on_board(cx, cz, width, CHARTER_H, fx, TOKEN_SPOT_Y)
            put(token['GUID'], x, z, 180.0)
        x, z = _on_board(cx, cz, width, CHARTER_H, *TREASURY_SPOT)
        put(deck, x, z, 90.0)

    # Independent boards with their 2-train and token
    for name, (guid, column, train, token) in INDEPENDENTS.items():
        cx, cz = _charter_xz(column, 4)
        put(guid, cx, cz, 180.0)
        x = cx - BOARD_W / 2 + 0.45 + CARD_W / 2
        z = cz - BOARD_H / 2 + 0.45 + CARD_D / 2
        card = loose(train)[0]
        put(card['GUID'], x, z, 90.0)
        card['Transform']['posY'] = max(card['Transform']['posY'], 1.0)
        tok = loose(token, 'Custom_Tile')[0]
        put(tok['GUID'], cx - BOARD_W / 2 + 0.45 + 0.34, cz + BOARD_H / 2 - 0.155 * BOARD_H - 0.3 - 0.34, 180.0)
        tok['Transform']['posY'] = max(tok['Transform']['posY'], 1.0)

    # Private companies under the map
    for row_names, z in zip(PRIVATE_ROWS, PRIVATE_ROW_Z):
        x0 = MAP_CX - (len(row_names) - 1) * PRIVATE_PITCH_X / 2
        for i, name in enumerate(row_names):
            x = x0 + i * PRIVATE_PITCH_X
            put(loose(name, 'Card')[0]['GUID'], x, z, 90.0)
            for j, token_name in enumerate(PRIVATE_TOKENS.get(name, [])):
                token = [t for t in loose(token_name, 'Custom_Tile') if t['GUID'] not in placed][0]
                put(token['GUID'], x + (j - 0.5) * 0.9, PRIVATE_TOKEN_Z, 180.0)

    # Map spots
    for (deck, zone), x in zip(TRAIN_DECKS, PHASE_BOX_X):
        put(deck, x, TRAIN_DECK_Z, 90.0)
        put(zone, x, TRAIN_ZONE_Z, flat=False)
    for guid, x, z in (PHASE_MARKER, ROUND_MARKER):
        put(guid, x, z, 180.0)
    for i, name in enumerate(TOKEN_SUPPLY_ORDER):
        stack = loose(name + ' Token', 'Custom_Tile_Stack')[0]
        x = MAP_CX + (i - (len(TOKEN_SUPPLY_ORDER) - 1) / 2) * TOKEN_SUPPLY_PITCH
        put(stack['GUID'], x, TOKEN_SUPPLY_Z, 180.0)

    # Stock Market and map tiles
    tile, zone, _ = STOCK_MARKET
    put(tile, STOCK_MARKET_X, BANK_Z, 180.0)
    put(zone, STOCK_MARKET_X, BANK_Z, flat=False)
    tiles = {}
    for o in objects:
        name = o.get('Nickname', '')
        if name.startswith('Tile '):
            tiles.setdefault(int(name.split()[-1]), []).append(o)
    z = HEX_Z0
    for color, numbers in HEX_COLORS:
        group = [o for n in numbers for o in sorted(tiles.pop(n), key=lambda o: o['GUID'])]
        for i, o in enumerate(group):
            column, row = i % HEX_COLUMNS, i // HEX_COLUMNS
            put(o['GUID'], HEX_X0 + column * HEX_PITCH_X, z - row * HEX_PITCH_Z, 210.0)
        z -= ((len(group) - 1) // HEX_COLUMNS + 1) * HEX_PITCH_Z + HEX_GROUP_GAP
    if tiles:
        raise ValueError('Map tiles with no colour group: %s' % sorted(tiles))

    guid, x, z = REMOVED_BAG
    if guid in by_guid:
        put(guid, x, z, 180.0)

    # Seats, their zones and the player hands. A hand is a full-size zone just
    # past the table edge behind its seat board (the 2018 hands were tiny and
    # hidden, so no card could go into a hand): the draft by hand needs one.
    hands = {h['Color']: h for h in save['Hands']['HandTransforms']}
    for i, (seat, zone, color) in enumerate(SEATS):
        x = (i - 2) * SEAT_PITCH
        put(seat, x, SEAT_Z, 180.0)
        put(zone, x, SEAT_Z, flat=False)
        hand = hands[color]['Transform']
        hand.update({'posX': x, 'posY': HAND_Y, 'posZ': HAND_Z})
        hand.update({'scaleX': HAND_SCALE[0], 'scaleY': HAND_SCALE[1], 'scaleZ': HAND_SCALE[2]})

    return len(placed)
