#!/usr/bin/env python3
"""Builds a Tabletop Simulator save from the .lua files in scripts/.

Usage:
  python3 Mod/build.py <base save .json> <output save .json> [save name]

It copies the base save and replaces the Lua script of each object listed in
SCRIPTS (by GUID) with the file from scripts/. It also names the unnamed game
pieces (cards, tokens, decks, zones) and adds the missing B&O station tokens.
Everything else (positions, assets, saved state) comes from the base save.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS_DIR = os.path.join(HERE, 'scripts')

SEATS = {'dbf0d5': 1, '1bcbb3': 2, '78805b': 3, '3f5103': 4, '28fb48': 5}
COMPANIES = ['69f0bf', '5c9deb', '755642', 'e229e0', '12f343', 'ae2232', '8da37d']
CABINETS = ['3dcbdd', '7d257b', '2fa11f', '390971', 'e2b080', 'b1ab11']

PRIVATES = {'231f80': 'Big 4', '36b3f7': 'Michigan Southern'}

# Names for the private company cards, by CardID (sheet 4 of the save).
# TTS shows the name on hover, and the Bank finds Big 4 and Michigan Southern by it.
CARD_NAMES = {
    400: 'Steamboat Company',
    401: 'Meat Packing Company',
    402: 'Michigan Southern 2-train',
    403: 'Michigan Southern',
    404: 'Big 4 2-train',
    405: 'Big 4',
    406: 'Chicago and Western Indiana',
    407: 'Lake Shore Line',
    408: 'Ohio & Indiana',
    409: 'Michigan Central',
    410: 'Priority Deal',
    411: 'Pass 5',
    412: 'Pass 4',
    413: 'Pass 3',
    414: 'Pass 2',
    415: 'Pass 1',
    416: 'Tunnel Blasting Company',
    417: 'Mail Contract',
    # Train cards (sheet 3) have a different train on each side: face / back.
    300: '6 or 7/8 Train',
    301: '4/6 or 5 Train',
    302: '3/5 or 4 Train',
    303: '2 Train',
}

# Hover text for cards whose two sides differ.
CARD_DESCRIPTIONS = {
    300: 'Face: 6-train, $800. Back: 7/8-train, $900.',
    301: 'Face: 4/6-train, $450. Back: 5-train, $500.',
    302: 'Face: 3/5-train, $160. Back: 4-train, $180.',
}

# Names for the other unnamed pieces, by GUID. A name the save already has is kept.
OBJECT_NAMES = {
    '054fbf': 'Map',
    '18e8a9': 'Phase Marker',
    'b0820d': 'Round Marker',
    '92e068': 'Big 4 Station Token',
    '45a20f': 'Michigan Southern Station Token',
    '91f9d9': 'Steamboat Port Token',
    '590e53': 'Steamboat Corporation Token',
    '0d5d21': 'Meat Packing Token',
    'f89b95': 'Meat Packing Token',
    # Decks
    '9f6c6c': 'BO Shares', '482be2': 'CO Shares', 'a79b60': 'ER Shares', '1975ad': 'GT Shares',
    '8b17b5': 'IC Shares', 'bee6e3': 'NY Shares', '81fd22': 'PR Shares',
    '7b3479': '2 Trains', 'a30b56': '3/5 or 4 Trains', '1df6a8': '4/6 or 5 Trains', 'efb4b9': '6 or 7/8 Trains',
    # Scripting zones (the Bank finds them by GUID; the names are for people and setup code)
    '1bcaf0': 'Seat 1 Zone', '90cb08': 'Seat 2 Zone', '91956e': 'Seat 3 Zone', 'fd9fc1': 'Seat 4 Zone', 'f282f1': 'Seat 5 Zone',
    'ac5e99': 'BO Charter Zone', '15e5d5': 'CO Charter Zone', '3168d5': 'ER Charter Zone', 'b1cba2': 'GT Charter Zone',
    'a0f3db': 'IC Charter Zone', '2216e5': 'NY Charter Zone', '80566d': 'PR Charter Zone',
    'dd4497': 'Stock Market Zone',
    '193002': '2 Trains Zone', 'dad55e': '3/5 or 4 Trains Zone', '0fe74f': '4/6 or 5 Trains Zone', '78823b': '6 or 7/8 Trains Zone',
}

# Corporation tokens, by the last part of their image URL. Tokens on a charter
# are station tokens; the stacks of 6 in the supply row are the token supply.
TOKEN_IMAGES = {
    '57EFE96AC5E25573EE331C3B96F87A21818398A9': 'BO',
    '2FB18D0EC4D50EDE4F3699AA62FC2FD58E19DFA3': 'CO',
    'A0976932276D71B60AEAEDBF2B9F62623C6F5B9D': 'ER',
    '09E7FF24CDFBC98CF1D25472656EF34AB3EFCCEF': 'GT',
    '6F555111F73C3330E1F370A051BFD8C49E487329': 'IC',
    'A1B4BDCDC4FC871E9D8ED30A8A1DE61405E80150': 'NY',
    'C9A03846589067257E690E5900D0C99D8E533E4F': 'PR',
}


def name_for(obj):
    """The name the build gives an object, or None to leave it as it is."""
    if obj.get('CardID') in CARD_NAMES:
        return CARD_NAMES[obj['CardID']]
    if obj.get('GUID') in OBJECT_NAMES:
        return OBJECT_NAMES[obj['GUID']]
    image = obj.get('CustomImage', {}).get('ImageURL', '').rstrip('/').split('/')[-1]
    if image in TOKEN_IMAGES:
        if obj.get('Name') == 'Custom_Tile_Stack':
            return TOKEN_IMAGES[image] + ' Token Supply'
        return TOKEN_IMAGES[image] + ' Station Token'
    return None

# The published save has no B&O station tokens on the B&O charter (every other
# charter has its tokens). The build copies the Erie tokens, which sit in the
# same column, onto the B&O charter with the B&O token image.
ERIE_CHARTER, BO_CHARTER = '755642', '69f0bf'
ERIE_TOKENS = ['30e3b2', 'bc8660', '4104b0', '5e6378']
BO_TOKEN_GUIDS = ['b0a001', 'b0a002', 'b0a003', 'b0a004']
BO_TOKEN_IMAGE = ('http://cloud-3.steamusercontent.com/ugc/958592200489866400/'
                  '57EFE96AC5E25573EE331C3B96F87A21818398A9/')

SCRIPTS = {
    'b539bd': 'Bank.lua',
    '98515e': 'StockMarket.lua',
    '437cd7': 'Board.lua',
    '0b2ed0': 'Table.lua',
    'ac7918': 'Extend.lua',
    'dcbdb2': 'Extend.lua',
}
SCRIPTS.update({guid: 'Company.lua' for guid in COMPANIES})
SCRIPTS.update({guid: 'BoardCabinet.lua' for guid in CABINETS})
SCRIPTS.update({guid: 'Seat.lua' for guid in SEATS})
SCRIPTS.update({guid: 'Private.lua' for guid in PRIVATES})


def script_for(guid):
    with open(os.path.join(SCRIPTS_DIR, SCRIPTS[guid]), encoding='utf-8') as f:
        text = f.read()
    if guid in SEATS:
        text = text.replace('{{N}}', str(SEATS[guid]))
    if guid in PRIVATES:
        text = text.replace('{{NAME}}', PRIVATES[guid])
    return text


def add_bo_tokens(save):
    """Puts the 4 B&O station tokens on the B&O charter. Returns how many it added."""
    import copy
    top = {obj.get('GUID'): obj for obj in save['ObjectStates']}
    if any(guid in top for guid in BO_TOKEN_GUIDS):
        return 0
    if any(obj.get('Name') == 'Custom_Tile' and BO_TOKEN_IMAGE in obj.get('CustomImage', {}).get('ImageURL', '')
           for obj in save['ObjectStates']):
        return 0
    offset_x = top[BO_CHARTER]['Transform']['posX'] - top[ERIE_CHARTER]['Transform']['posX']
    offset_z = top[BO_CHARTER]['Transform']['posZ'] - top[ERIE_CHARTER]['Transform']['posZ']
    for erie_guid, new_guid in zip(ERIE_TOKENS, BO_TOKEN_GUIDS):
        token = copy.deepcopy(top[erie_guid])
        token['GUID'] = new_guid
        token['Transform']['posX'] += offset_x
        token['Transform']['posZ'] += offset_z
        token['CustomImage']['ImageURL'] = BO_TOKEN_IMAGE
        save['ObjectStates'].append(token)
    return len(BO_TOKEN_GUIDS)


def main():
    base, output = sys.argv[1], sys.argv[2]
    with open(base, encoding='utf-8') as f:
        save = json.load(f)
    if len(sys.argv) > 3:
        save['SaveName'] = sys.argv[3]

    with open(os.path.join(SCRIPTS_DIR, 'Global.lua'), encoding='utf-8') as f:
        save['LuaScript'] = f.read()

    tokens = add_bo_tokens(save)
    found = set()
    named = 0

    def walk(objects):
        nonlocal named
        for obj in objects:
            guid = obj.get('GUID')
            name = name_for(obj)
            if name is not None and obj.get('Nickname', '') in ('', name):
                obj['Nickname'] = name
                named += 1
                if obj.get('CardID') in CARD_DESCRIPTIONS and not obj.get('Description'):
                    obj['Description'] = CARD_DESCRIPTIONS[obj['CardID']]
            if guid in SCRIPTS:
                obj['LuaScript'] = script_for(guid)
                found.add(guid)
            if guid in OBJECT_NAMES:
                found.add(guid)
            walk(obj.get('ContainedObjects', []))

    walk(save['ObjectStates'])
    missing = (set(SCRIPTS) | set(OBJECT_NAMES)) - found
    if missing:
        sys.exit('Objects not found in the base save: ' + ', '.join(sorted(missing)))

    os.makedirs(os.path.dirname(os.path.abspath(output)), exist_ok=True)
    with open(output, 'w', encoding='utf-8') as f:
        json.dump(save, f, indent=2, ensure_ascii=False)
    print('Wrote', output, 'with', len(set(SCRIPTS)), 'object scripts,', named, 'named objects and', tokens, 'B&O tokens')


if __name__ == '__main__':
    main()
