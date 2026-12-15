#!/usr/bin/env python3
"""Builds a Tabletop Simulator save from the .lua files in scripts/.

Usage:
  python3 Mod/build.py <base save .json> <output save .json> [save name]

It copies the base save and replaces the Lua script of each object listed in
SCRIPTS (by GUID) with the file from scripts/. It also names the unnamed game
pieces (cards, tokens, decks, zones), adds the missing B&O station tokens and\nthe trains of a 5 player game and the Removed at setup bag, clears the Bank state so the game starts uninitialized, and lays out the
table (layout.py).
Everything else (positions, assets, saved state) comes from the base save.
"""
import argparse
import copy
import json
import os
import sys
from urllib.parse import urlsplit

import layout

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
    411: 'Player Card 5',
    412: 'Player Card 4',
    413: 'Player Card 3',
    414: 'Player Card 2',
    415: 'Player Card 1',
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
    '92e068': 'Big 4 Token',
    '45a20f': 'Michigan Southern Token',
    '91f9d9': 'Steamboat Port Token',
    '590e53': 'Steamboat Corporation Token',
    '0d5d21': 'Meat Packing Token',
    'f89b95': 'Meat Packing Token',
    # Decks
    '9f6c6c': 'B&O Shares', '482be2': 'C&O Shares', 'a79b60': 'ER Shares', '1975ad': 'GT Shares',
    '8b17b5': 'IC Shares', 'bee6e3': 'NY Shares', '81fd22': 'PR Shares',
    '7b3479': '2 Trains', 'a30b56': '3/5 or 4 Trains', '1df6a8': '4/6 or 5 Trains', 'efb4b9': '6 or 7/8 Trains',
    # Scripting zones (the Bank finds them by GUID; the names are for people and setup code)
    '1bcaf0': 'Seat 1 Zone', '90cb08': 'Seat 2 Zone', '91956e': 'Seat 3 Zone', 'fd9fc1': 'Seat 4 Zone', 'f282f1': 'Seat 5 Zone',
    'ac5e99': 'B&O Charter Zone', '15e5d5': 'C&O Charter Zone', '3168d5': 'ER Charter Zone', 'b1cba2': 'GT Charter Zone',
    'a0f3db': 'IC Charter Zone', '2216e5': 'NY Charter Zone', '80566d': 'PR Charter Zone',
    'dd4497': 'Stock Market Zone',
    '193002': '2 Trains Zone', 'dad55e': '3/5 or 4 Trains Zone', '0fe74f': '4/6 or 5 Trains Zone', '78823b': '6 or 7/8 Trains Zone',
}

# Corporation tokens (on the charters and in the stacks of the supply row),
# by the last part of their image URL.
TOKEN_IMAGES = {
    '57EFE96AC5E25573EE331C3B96F87A21818398A9': 'B&O',
    '2FB18D0EC4D50EDE4F3699AA62FC2FD58E19DFA3': 'C&O',
    'A0976932276D71B60AEAEDBF2B9F62623C6F5B9D': 'ER',
    '09E7FF24CDFBC98CF1D25472656EF34AB3EFCCEF': 'GT',
    '6F555111F73C3330E1F370A051BFD8C49E487329': 'IC',
    'A1B4BDCDC4FC871E9D8ED30A8A1DE61405E80150': 'NY',
    'C9A03846589067257E690E5900D0C99D8E533E4F': 'PR',
}


# Names in the published save that the build replaces: B&O and C&O get their
# ampersand. The Bank matches share cards by these exact names.
RENAMES = {
    'BO': 'B&O', 'BO Share': 'B&O Share', 'BO President Share': 'B&O President Share',
    'CO': 'C&O', 'CO Share': 'C&O Share', 'CO President Share': 'C&O President Share',
}


# Old names in earlier builds: the player cards were called Pass 1-5.
RENAMES.update({'Pass %d' % n: 'Player Card %d' % n for n in range(1, 6)})


def name_for(obj):
    """The name the build gives an object, or None to leave it as it is."""
    if obj.get('Nickname') in RENAMES:
        return RENAMES[obj['Nickname']]
    if obj.get('CardID') in CARD_NAMES:
        return CARD_NAMES[obj['CardID']]
    if obj.get('GUID') in OBJECT_NAMES:
        return OBJECT_NAMES[obj['GUID']]
    image = obj.get('CustomImage', {}).get('ImageURL', '').rstrip('/').split('/')[-1]
    if image in TOKEN_IMAGES:
        return TOKEN_IMAGES[image] + ' Token'
    return None

# The published save has no B&O station tokens on the B&O charter (every other
# charter has its tokens). The build copies the Erie tokens, which sit in the
# same column, onto the B&O charter with the B&O token image.
ERIE_CHARTER, BO_CHARTER = '755642', '69f0bf'
ERIE_TOKENS = ['30e3b2', 'bc8660', '4104b0', '5e6378']
BO_TOKEN_GUIDS = ['b0a001', 'b0a002', 'b0a003', 'b0a004']
BO_TOKEN_IMAGE = ('http://cloud-3.steamusercontent.com/ugc/958592200489866400/'
                  '57EFE96AC5E25573EE331C3B96F87A21818398A9/')

# The published save holds the trains of a 4 player game. A 5 player game has
# one more 2-train, 3/5-or-4 train and 4/6-or-5 train (the charters print 5-7,
# 4-6 and 3-5 for 3 to 5 players). The build copies a card of each deck.
FIVE_PLAYER_TRAINS = {   # deck GUID: (cards in a 5 player game, GUID of the added card)
    '7b3479': (7, 'f5a002'),   # 2 Trains
    'a30b56': (6, 'f5a035'),   # 3/5 or 4 Trains
    '1df6a8': (5, 'f5a046'),   # 4/6 or 5 Trains
}

# The Bank with no saved state starts a new 5 player game when the save loads,
# so the published 2 player money and log are dropped.
BANK = 'b539bd'

SCRIPTS = {
    'b539bd': 'Bank.lua',
    '98515e': 'StockMarket.lua',
    '437cd7': 'Board.lua',
    '0b2ed0': 'Table.lua',
    'ac7918': 'Extend.lua',
    'dcbdb2': 'Extend.lua',
    '054fbf': 'Map.lua',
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


# Bag for the pieces the setup removes (Global.lua puts them here).
REMOVED_BAG = 'ba9001'


DRAFT_CARD_NAMES = {
    'Lake Shore Line', 'Michigan Central', 'Ohio & Indiana', 'Steamboat Company',
    'Meat Packing Company', 'Tunnel Blasting Company', 'Chicago and Western Indiana',
    'Mail Contract', 'Big 4', 'Michigan Southern', 'Boomtown', 'Little Miami',
} | {'Player Card %d' % n for n in range(1, 6)}


def hide_draft_cards_face_down(save):
    """The privates and player cards go into the face-down draft deck: a face-down
    card must not show its name or face on hover, in the automatic draft or by hand."""
    cards = [o for o in save['ObjectStates']
             if o.get('Name') == 'Card' and o.get('Nickname') in DRAFT_CARD_NAMES]
    for card in cards:
        card['HideWhenFaceDown'] = True
    if len(cards) != len(DRAFT_CARD_NAMES):
        sys.exit('Expected %d draft cards, found %d' % (len(DRAFT_CARD_NAMES), len(cards)))


def add_removed_bag(save):
    """Adds the Removed at setup bag. Returns 1 if it added it."""
    if any(obj.get('GUID') == REMOVED_BAG for obj in save['ObjectStates']):
        return 0
    # posY: on the wooden table edge (top at y 1.70; the bag's base is 0.2
    # below its position), with a small drop
    save['ObjectStates'].append({
        'GUID': REMOVED_BAG, 'Name': 'Bag',
        'Transform': {'posX': 0.0, 'posY': 1.6, 'posZ': 0.0, 'rotX': 0.0, 'rotY': 180.0, 'rotZ': 0.0,
                      'scaleX': 1.0, 'scaleY': 1.0, 'scaleZ': 1.0},
        'Nickname': 'Removed at setup',
        'Description': 'Pieces removed for the number of players. Not used in this game.',
        'GMNotes': '', 'ColorDiffuse': {'r': 0.3, 'g': 0.3, 'b': 0.3},
        'Locked': False, 'Grid': True, 'Snap': True, 'IgnoreFoW': False, 'MeasureMovement': False,
        'DragSelectable': True, 'Autoraise': True, 'Sticky': True, 'Tooltip': True,
        'GridProjection': False, 'HideWhenFaceDown': False, 'Hands': False,
        'MaterialIndex': -1, 'MeshIndex': -1, 'LuaScript': '', 'LuaScriptState': '', 'XmlUI': '',
        'ContainedObjects': [],
    })
    return 1


RULEBOOK = 'b18460'
# GMT's own copy of the rulebook (2nd edition, 2021, with the 2 player
# variant), an unchanged copy JR uploaded to the Steam Cloud so it keeps
# working if GMT moves its file
RULEBOOK_URL = 'https://steamusercontent-a.akamaihd.net/ugc/13510764747947312533/EEC120C192A4E6F89E5ECA36BEFDAC5F86C307AE/'


def add_rulebook(save):
    """Adds the rulebook as a TTS PDF on the left wooden edge of the table, beside
    the charters, facing the seats. Locked and lying on the wood (top at y 1.70):
    the PDF loads as a small square and grows when it arrives, and an unlocked
    one flipped over as it grew. Returns 1 if it added it."""
    if any(obj.get('GUID') == RULEBOOK for obj in save['ObjectStates']):
        return 0
    save['ObjectStates'].append({
        'GUID': RULEBOOK, 'Name': 'Custom_PDF',
        'Transform': {'posX': -53.5, 'posY': 1.82, 'posZ': 4.0, 'rotX': 0.0, 'rotY': 180.0, 'rotZ': 0.0,
                      'scaleX': 2.6, 'scaleY': 1.0, 'scaleZ': 2.6},
        'Nickname': '1846 Rules (GMT Games, 2nd edition)',
        'Description': 'Official rulebook, loaded from GMT Games. Hover it and use the arrows to turn pages. '
                       'The second printing adds Little Miami and Boomtown. Pork Production markers expire in phase IV.',
        'GMNotes': '', 'ColorDiffuse': {'r': 1.0, 'g': 1.0, 'b': 1.0},
        'Locked': True, 'Grid': False, 'Snap': False, 'IgnoreFoW': False, 'MeasureMovement': False,
        'DragSelectable': True, 'Autoraise': True, 'Sticky': True, 'Tooltip': True,
        'GridProjection': False, 'HideWhenFaceDown': False, 'Hands': False,
        'CustomPDF': {'PDFUrl': RULEBOOK_URL, 'PDFPassword': '', 'PDFPage': 0, 'PDFPageOffset': 0},
        'LuaScript': '', 'LuaScriptState': '', 'XmlUI': '',
    })
    return 1


PRIVATE_DECK_URL = 'https://steamusercontent-a.akamaihd.net/ugc/12888703007669656355/752C3316998A1C7AF744382DEE69D2469B593627/'
PORK_FRONT_URL = 'https://steamusercontent-a.akamaihd.net/ugc/14114495793896108208/B33E4FC443B229EF342F2CAA728196FE63091291/'
PRINTING_GUIDS = {'ae0418', 'ae0419', 'ae0420', 'ae0421'}


# Sharper tokens and markers (1024 px), drawn from the 2021 rulebook's vector art.
# The files are in "JRL Mod/HD Images" (outside the repo). Upload each one with the
# TTS Cloud Manager and put its URL here; an empty URL keeps the old image.
# file: (new URL, [old URLs in the base save it replaces])
HD_IMAGES = {
    'Marker Big 4 Front.png': ('https://steamusercontent-a.akamaihd.net/ugc/10898911640488809905/7C75E57E79A3FDEFDE29CA2D755ABAB321C76456/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489833672/1562C3F8404D3792D99660036D0D8395F6170859/',
    ]),
    'Marker MS Front.png': ('https://steamusercontent-a.akamaihd.net/ugc/10190551219965871096/10A16F602D8DDEC58A5B86FDB642C6C833BA8DC8/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489842113/D663630CC1E92CBC6AA131169061AD951D3D8D77/',
    ]),
    'Marker Meatpack Front.png': ('https://steamusercontent-a.akamaihd.net/ugc/10113611699146758593/4AF67137256EEFAD64AF10C955D6B35F4D338F35/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489840487/C2EFF5A5C77A7B2F52DD034AF7CE7D2192A6310A/',
    ]),
    'Marker Phase Front.png': ('https://steamusercontent-a.akamaihd.net/ugc/10976370465397146132/2BD0567B1F884B1F08FDEB49BBCC04B73C3DF83B/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489855456/BCE80E598E4C2BAE98B667E14FD76A476A2E0DA3/',
    ]),
    'Marker Remove III.png': ('https://steamusercontent-a.akamaihd.net/ugc/16976505064255266230/96B21F09A74858F0592295D07901A27E61FBDE4D/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489834064/7A68E92FB735D293856DF6CE25E3695F9EBC0A70/',
        'http://cloud-3.steamusercontent.com/ugc/958592200489842476/3308A4A5C74F6712E5B16B5AAFC8A1BA05826777/',
    ]),
    'Marker Remove IV.png': ('https://steamusercontent-a.akamaihd.net/ugc/10158737669142938573/97CE88560897BA3C1F839206D16E5D0A76C306DB/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489840967/49DFD296279E8515661974EAB80DB5CC3779858E/',
        'http://cloud-3.steamusercontent.com/ugc/958592200489862219/0E3E479AC7763877B78B2A028996FBEE8D38B3CC/',
    ]),
    'Marker Round Front.png': ('https://steamusercontent-a.akamaihd.net/ugc/14152197249149388463/1FBBC44359193361430745A8315C3AB4EBA79AD9/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489858948/08C95F5A74CA95DEFCA0DF8518E3B43B508375A7/',
    ]),
    'Marker Steamboat 1 Front.png': ('https://steamusercontent-a.akamaihd.net/ugc/17646869136880821093/C9E4896700D14B213C3970716909B51EDE35F88D/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489861719/75977A92ECF4FDE142A6514506A5F1A31BC41843/',
    ]),
    'Marker Steamboat 2 Back.png': ('https://steamusercontent-a.akamaihd.net/ugc/17829839852713224246/6D78947FDA3E22124FA1FD5BABC3A6FCE93F99F2/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489863997/F164CD33A3C7F4DF891D13BDF1D406C8F6A6350A/',
    ]),
    'Marker Steamboat 2 Front.png': ('https://steamusercontent-a.akamaihd.net/ugc/13912471913145858702/DD1EAC6DAD485663F6C370E49DA1E74E91182D8D/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489863511/0534FE42D3BEAE7260BA3CEC36185109C806A985/',
    ]),
    'Token BO.png': ('https://steamusercontent-a.akamaihd.net/ugc/15353105445838047107/31A183AD726F3D25476B3B8D0E9EC2407DDBCA19/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489866400/57EFE96AC5E25573EE331C3B96F87A21818398A9/',
    ]),
    'Token CO.png': ('https://steamusercontent-a.akamaihd.net/ugc/16237400024842357120/754EF7A9B366EAC53BD3C83C684BA7F41458A6B3/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489868409/2FB18D0EC4D50EDE4F3699AA62FC2FD58E19DFA3/',
    ]),
    'Token ER.png': ('https://steamusercontent-a.akamaihd.net/ugc/11050242819477577700/7C72FCF3419E874D361A5D5F6EECA3EAF6290EDE/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489869484/A0976932276D71B60AEAEDBF2B9F62623C6F5B9D/',
    ]),
    'Token GT.png': ('https://steamusercontent-a.akamaihd.net/ugc/13666427181804615135/5F575B4DAE7C2F257CC3A30C625E10031B759CED/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489870631/09E7FF24CDFBC98CF1D25472656EF34AB3EFCCEF/',
    ]),
    'Token IC.png': ('https://steamusercontent-a.akamaihd.net/ugc/13180860236920023686/73E69DAAB7AC3A123E6EDBDFF21CE7BB265B4E15/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489871814/6F555111F73C3330E1F370A051BFD8C49E487329/',
    ]),
    'Token NY.png': ('https://steamusercontent-a.akamaihd.net/ugc/11508158241508743398/6E86046CB37C8F94AA9458DD5E2E23D5DC8C29BE/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489872825/A1B4BDCDC4FC871E9D8ED30A8A1DE61405E80150/',
    ]),
    'Token PR.png': ('https://steamusercontent-a.akamaihd.net/ugc/17923116428509184610/CB696A9E763BDD141AA5D2969410EDCD2DFFE6E2/', [
        'http://cloud-3.steamusercontent.com/ugc/958592200489873859/C9A03846589067257E690E5900D0C99D8E533E4F/',
    ]),
    # The map at 6000 px, upscaled 2x from the 3000 px original with Upscayl
    # (UltraSharp model): no sharper source exists, the rulebook's map is no larger
    'Map HD.png': ('https://steamusercontent-a.akamaihd.net/ugc/11092464789231718007/521644F9CFEB229D552CAE8631300FCC4C8D91F7/', [
        'http://cloud-3.steamusercontent.com/ugc/967597981819181985/E53E507546B6E37C1FA1C57D693EFF0B65E79259/',
    ]),
}

# Sharper train cards. The old sheets hold the 4 double-sided train cards in 4
# of 70 slots (10x7), so each face got 410x585 px. The new sheets hold them on a
# 3x2 grid at 1640x2340 px each, upscaled 4x with Upscayl (Standard model, which
# smooths the JPEG blocks in the locomotive pictures). Slots 0-3 keep the same
# card ids (300-303); slot 5, the last one, keeps the old hidden-card image.
# old face URL: (new face URL, new back URL, NumWidth, NumHeight)
HD_DECKS = {
    'http://cloud-3.steamusercontent.com/ugc/958591860104017424/C4DCA9522FF57CC9D4F93DDFA7B5573FED237FD7/':
        ('https://steamusercontent-a.akamaihd.net/ugc/10467345913706447174/9BA930B330791549315535E3ED5336FC485207F4/',
         'https://steamusercontent-a.akamaihd.net/ugc/9666617568936084462/236661D0D36B72351D6DA5FFCD52650E1669341E/', 3, 2),   # "Deck Trains Front HD.png", "Deck Trains Back HD.png"
}


def upgrade_images(save):
    """Points every token and marker at its sharper image. Returns how many images it swapped."""
    swap = {old: new for new, olds in HD_IMAGES.values() if new for old in olds}
    swapped = 0

    def walk(objects):
        nonlocal swapped
        for obj in objects:
            image = obj.get('CustomImage')
            if image:
                for key in ('ImageURL', 'ImageSecondaryURL'):
                    if image.get(key) in swap:
                        image[key] = swap[image[key]]
                        swapped += 1
            walk(obj.get('ContainedObjects', []))

    walk(save['ObjectStates'])
    return swapped


def upgrade_decks(save):
    """Points the train cards at their sharper 3x2 sheets. Returns how many cards and decks it changed."""
    changed = 0

    def walk(objects):
        nonlocal changed
        for obj in objects:
            for deck in (obj.get('CustomDeck') or {}).values():
                face, back, width, height = HD_DECKS.get(deck['FaceURL'], ('', '', 0, 0))
                if face and back:
                    deck.update(FaceURL=face, BackURL=back, NumWidth=width, NumHeight=height)
                    changed += 1
            walk(obj.get('ContainedObjects', []))

    walk(save['ObjectStates'])
    return changed



def add_second_printing(save, deck_url, pork_url):
    objects = save['ObjectStates']
    top = {obj['GUID']: obj for obj in objects}
    if PRINTING_GUIDS.intersection(top):
        sys.exit('Build from the original Workshop save: second-printing GUIDs already present.')
    # All cards sharing deck ID 4 need the same face sheet when TTS combines them.
    for obj in objects:
        sheet = obj.get('CustomDeck', {}).get('4')
        if sheet:
            sheet['FaceURL'] = deck_url
    for guid, card_id, name in [('ae0418', 418, 'Little Miami'), ('ae0419', 419, 'Boomtown')]:
        card = copy.deepcopy(top['e7b9ac'])
        card.update(GUID=guid, CardID=card_id, Nickname=name, Description='')
        objects.append(card)
    for guid in ('ae0420', 'ae0421'):
        token = copy.deepcopy(top['0d5d21'])
        token.update(GUID=guid, Nickname='Pork Production Token',
                     Description='Boomtown: +$20 in Cincinnati (H12). Remove in phase IV.')
        token['CustomImage']['ImageURL'] = pork_url
        objects.append(token)


def check_global_guids(save, script):
    """Every GUID Global.lua names must be in the save (top level)."""
    import re
    top = {obj.get('GUID') for obj in save['ObjectStates']}
    missing = sorted(set(re.findall(r"'([0-9a-f]{6})'", script)) - top)
    if missing:
        sys.exit('Global.lua names pieces that are not on the table: ' + ', '.join(missing))


def add_five_player_trains(save):
    """Brings the train decks up to the 5 player counts. Returns how many cards it added."""
    top = {obj.get('GUID'): obj for obj in save['ObjectStates']}
    added = 0
    for deck_guid, (count, new_guid) in FIVE_PLAYER_TRAINS.items():
        deck = top[deck_guid]
        cards = deck['ContainedObjects']
        if len(cards) >= count:
            continue
        if len(cards) != count - 1:
            sys.exit('Deck %s has %d cards, expected %d' % (deck_guid, len(cards), count - 1))
        card = copy.deepcopy(cards[-1])
        card['GUID'] = new_guid
        cards.append(card)
        deck['DeckIDs'].append(card['CardID'])
        added += 1
    return added


def main():
    parser = argparse.ArgumentParser(description='Build the JRL 1846 TTS save.')
    parser.add_argument('base')
    parser.add_argument('output')
    parser.add_argument('name', nargs='?')
    parser.add_argument('--deck-url', default=PRIVATE_DECK_URL, help='Steam Cloud URL of Deck-Privates-2021.png')
    parser.add_argument('--pork-url', default=PORK_FRONT_URL, help='Steam Cloud URL of Pork-Front.png')
    args = parser.parse_args()
    for url in (args.deck_url, args.pork_url):
        parsed = urlsplit(url)
        if parsed.scheme not in ('http', 'https') or not parsed.hostname:
            parser.error('Texture URLs must be direct HTTP(S) links.')
    if args.deck_url == args.pork_url:
        parser.error('The two textures must have different URLs.')
    base, output = args.base, args.output
    with open(base, encoding='utf-8') as f:
        save = json.load(f)
    if args.name:
        save['SaveName'] = args.name

    with open(os.path.join(SCRIPTS_DIR, 'Global.lua'), encoding='utf-8') as f:
        save['LuaScript'] = f.read()
    with open(os.path.join(SCRIPTS_DIR, 'Global.xml'), encoding='utf-8') as f:
        save['XmlUI'] = f.read()

    tokens = add_bo_tokens(save)
    trains = add_five_player_trains(save)
    add_removed_bag(save)
    add_rulebook(save)
    found = set()
    named = 0

    def walk(objects):
        nonlocal named
        for obj in objects:
            guid = obj.get('GUID')
            name = name_for(obj)
            if name is not None and (obj.get('Nickname', '') in ('', name) or obj.get('Nickname') in RENAMES):
                obj['Nickname'] = name
                named += 1
                if obj.get('CardID') in CARD_DESCRIPTIONS and not obj.get('Description'):
                    obj['Description'] = CARD_DESCRIPTIONS[obj['CardID']]
            if guid == BANK:
                obj['LuaScriptState'] = ''
            if guid in SCRIPTS:
                obj['LuaScript'] = script_for(guid)
                found.add(guid)
            if guid in OBJECT_NAMES:
                found.add(guid)
            walk(obj.get('ContainedObjects', []))

    walk(save['ObjectStates'])
    add_second_printing(save, args.deck_url, args.pork_url)
    sharper = upgrade_images(save)   # after the Pork markers: they share the Meat Packing back
    sharper += upgrade_decks(save)
    placed = layout.apply(save)
    hide_draft_cards_face_down(save)
    # Seat boards are locked: a stray key or click must not delete or drag one
    # (scripts still move them, e.g. when the setup spreads the seats)
    for o in save['ObjectStates']:
        if o['GUID'] in SEATS:
            o['Locked'] = True
    check_global_guids(save, save['LuaScript'])
    missing = (set(SCRIPTS) | set(OBJECT_NAMES)) - found
    if missing:
        sys.exit('Objects not found in the base save: ' + ', '.join(sorted(missing)))

    os.makedirs(os.path.dirname(os.path.abspath(output)), exist_ok=True)
    with open(output, 'w', encoding='utf-8') as f:
        json.dump(save, f, indent=2, ensure_ascii=False)
    print('Wrote', output, 'with', len(set(SCRIPTS)), 'object scripts,', named, 'named objects,', tokens, 'B&O tokens,', trains, 'trains,', placed, 'placed pieces and', sharper, 'sharper images')


if __name__ == '__main__':
    main()
