#!/usr/bin/env python3
"""Builds a Tabletop Simulator save from the .lua files in scripts/.

Usage:
  python3 Mod/build.py <base save .json> <output save .json> [save name]

It copies the base save and replaces the Lua script of each object listed in
SCRIPTS (by GUID) with the file from scripts/. Everything else (positions,
assets, saved state) comes from the base save.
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


def main():
    base, output = sys.argv[1], sys.argv[2]
    with open(base, encoding='utf-8') as f:
        save = json.load(f)
    if len(sys.argv) > 3:
        save['SaveName'] = sys.argv[3]

    with open(os.path.join(SCRIPTS_DIR, 'Global.lua'), encoding='utf-8') as f:
        save['LuaScript'] = f.read()

    found = set()

    def walk(objects):
        for obj in objects:
            guid = obj.get('GUID')
            if guid in SCRIPTS:
                obj['LuaScript'] = script_for(guid)
                found.add(guid)
            walk(obj.get('ContainedObjects', []))

    walk(save['ObjectStates'])
    missing = set(SCRIPTS) - found
    if missing:
        sys.exit('Objects not found in the base save: ' + ', '.join(sorted(missing)))

    os.makedirs(os.path.dirname(os.path.abspath(output)), exist_ok=True)
    with open(output, 'w', encoding='utf-8') as f:
        json.dump(save, f, indent=2, ensure_ascii=False)
    print('Wrote', output, 'with', len(found), 'object scripts')


if __name__ == '__main__':
    main()
