# JRL 1846 – notes for coding agents

This repo holds the code of a Tabletop Simulator (TTS) mod of the board game
1846 (GMT Games). The owner, JR, wrote it in 2018 and revived it in December 2026.
It is on the Steam Workshop as "1846 - The Race for the Midwest" (item 1539180846).
README.md (Portuguese) explains every feature in detail. Read it first.

JR writes in Portuguese or English: answer in the language of his message.
Text that players see in the mod (buttons, panels, log) is in English.
README.md stays in Portuguese. Keep prose plain: short sentences, active voice.

## Layout

The repo is the `Mod/` folder inside `/Users/jrlanger/Projetos/JRL Mod`.
The parent folder (not in git) holds the saves (`Save Games/`), the images and
the rulebooks (`Regras/`: GMT 2016 rules and Lehmann's 2 player variant).
The repo holds code only: never add saves, images or PDFs.

- `scripts/*.lua`: the object scripts. Edit these, never the saves.
  - `Global.lua` + `Global.xml`: table setup for the number of players, the
    private draft (rules 3.2-3.23) and its UI panels, seat names.
  - `Bank.lua`: money, transfers, dividends, log, share counting, new game,
    Auto setup / Auto draft switches. 10 numbered sections; see README.
  - `Seat.lua`, `Company.lua`, `StockMarket.lua`, `Private.lua`: labels on
    the boards (`{{N}}` and `{{NAME}}` are filled in by the build).
- `build.py`: builds a save from the 2018 Workshop save: swaps in the scripts
  and XML, names pieces, adds missing pieces, the "Removed at setup" bag and
  the rulebook PDF, locks the seat boards, then runs `layout.py`.
  It checks that every GUID in Global.lua exists in the save.
- `layout.py`: exact positions of every piece group on the table.
- `tests/test_scripts.lua`: runs the scripts against a fake TTS API.
- `tools/tts_run.py`: runs Lua inside a running TTS (see "Testing live").

## Workflow

Run the tests after every change (they must end with `0 failed`):

```bash
cd Mod && lua tests/test_scripts.lua
```

In the fake world `Wait.time` and `Wait.frames` run at once. When you add a
test for a fix, break the fix on purpose and check that the test fails.

Build the save and copy it to TTS (run from the parent folder):

```bash
python3 Mod/build.py "Save Games/Publicado 2018-10-15 (Workshop 1539180846)/1539180846.json" "Save Games/0.23 - Em desenvolvimento/TS_Save_4.json" "JRL 1846 v0.26"
cp "Save Games/0.23 - Em desenvolvimento/TS_Save_4.json" ~/Library/Tabletop\ Simulator/Saves/"JRL 1846 v0.26.json"
```

(The output folder still says 0.23; ask JR before you create a new folder.)

For a quick live test, also write the mid-game test save (5 players, Stock
Round 2; see the docstring of `tools/test_save.py`) and tell JR to load
"JRL 1846 v0.26 Test" instead of setting up and drafting again:

```bash
python3 Mod/tools/test_save.py "Save Games/0.23 - Em desenvolvimento/TS_Save_4.json" ~/Library/"Tabletop Simulator"/Saves/"JRL 1846 v0.26 Test.json" "JRL 1846 v0.26 Test"
```

If a script change moves a piece the scenario places (the track, the seat
spots, the markers), update the constants at the top of `tools/test_save.py`.
JR then loads "JRL 1846 v0.26" in TTS and tests. Tell him exactly what to check.

Commit and push when a change works and the tests pass. The repo's git config
already uses JR's GitHub noreply email; never put his Gmail in commits.
Commit messages: a short title, then a body that says what was wrong and why
the change fixes it.

Versions: the version changes only when JR uploads to the Workshop. He does
the upload himself. When he says it is uploaded: tag the uploaded commit
(`git tag -a v0.25 <commit> -m "v0.25, uploaded to the Workshop on <date>"`),
push the tag, and update the versions table in README.md. v0.25 was uploaded
on 2026-12-14; the code in development is v0.26. JR also wants Steam change
notes in English BBCode for each upload (`[b]`, `[list]`, `[*]`).

## Testing live in TTS

With TTS open and a game loaded:

```bash
python3 tools/tts_run.py -1 some.lua        # -1 = Global; or an object GUID
```

The Lua runs as a new chunk: it sees globals, not the script's `local`s.
It moves real pieces in JR's game, so tell him what you did. TTS facts learned
the hard way:

- `setPosition` into a hand zone does NOT put a card in the hand; `deal` does.
  Hovering a deck and pressing a number draws from the TOP.
- Pieces that slide along the table push each other. The setup moves them with
  `travel()` (locked, up to `CRUISE_Y`, across, down). Use it for new moves.
- A locked object can still be moved by script (`setPositionSmooth`).
- `interactable = false` blocks pick up and flip; `tooltip = false` hides the
  hover name; `hide_when_face_down` hides name and face of face-down cards.
- A Custom_PDF object loads as a 2x2 square and grows when the file arrives:
  keep it locked or it flips over.
- The table edge (wood) top is at y 1.70; the felt is at about y 0.75.

## Backlog (agreed with JR, in suggested order)

Rule numbers refer to the GMT rulebook. Do one item at a time, with tests,
and let JR test it live before the next.

1. Done (v0.24): when the Bank funds the Big 4 or Michigan Southern (its card
   reached a player board), Global `placeIndependentToken` puts its token on
   Indianapolis (G9) or Detroit (C15). An unbought independent keeps its token.
2. Done (v0.26): "PRIVATE INCOME" button on the Bank (section 7c) pays each
   private's income to the holder of its card (seat or charter zone) (6.1A).
   `PRIVATE_INCOME` in Bank.lua must match `PRIVATE_INFO` (a test checks).
   A second click before any payout asks to confirm; nothing after phase III.
3. Done (v0.26): holding and certificate limit warnings (Bank section 9b).
   Seat boards show "Certificates n/limit" (right-aligned at x 1.33, measured live), red when over; a warning goes
   out once per crossing. A corporation with no shares on any board for
   `CLOSED_STABLE_TICKS` counts as closed. 2 players: 70%, 19 (16).
4. Done (v0.26): President change warning (5.24, 5.37), Bank section 9c.
   Also (JR's request): when a President certificate first stays on a seat,
   Global `placeHomeToken` puts the corporation's first token on its home.
5. Done (v0.26): share price reader, Bank section 9d. A corporation token
   (named "<corp> Token") on the track at the top of the map gives its price
   (`sharePrice`); `priceOrder` sorts by price, top first in a column. The
   `TRACK_*` positions come from the map image; each new price goes to the log and the chat.
6. Done (v0.26): rounds and automatic price moves. The NEXT ROUND button
   under the round circles (Map.lua, position measured live; TTS mirrors
   button x on the map) calls Bank `nextRoundPressed` (section 9e:
   `currentRound` 1 SR, 2 OR 1, 3 OR 2; `roundSet`; saved). Section 9f moves
   the price tokens: payouts (6.75; type 0 and WITHHOLD for a $0 run), end
   of the Stock Round (5.52, in price order), entering below (4.33), $550
   cap. Section 9g: a President's sale in a Stock Round moves one left (5.22),
   once per turn: it ends when another seat's shares change, the seller
   buys, the round ends, or after `SALE_TIMEOUT_TICKS` with nothing new.
7. Done (v0.26): operating order panel (4.2, 4.31). Bank section 9h works out
   the order (`waitingToOperate`: MS, Big 4, corporations by price; OR 1.1
   lowest first; ties top to bottom) again after each price change, among the
   companies not in `operated` (saved). A payout or WITHHOLD marks a company;
   a click on its row marks or unmarks it. Map.lua draws the rows right of the
   round circles (position checked live). The order of a new OR is announced
   once the price tokens settle (`pricesSettled`).
8. Done (v0.26): launch (5.34, 5.35), Bank section 9c. When a President
   certificate first stays on a seat, the Bank selects the corporation and
   shows `LAUNCH_PRICES` in the place of its payments until one is clicked
   (`launchingSeat`, `launchPressed`). The seat pays twice the price, the IC
   gets its bonus, and `placePriceToken` takes a token from the supply above
   the track. `launched` (saved) holds those done; a certificate back on its
   charter clears it. BY HAND moves nothing. It is one undo step.
9. Done (v0.26): issue and redeem (Bank section 9i). In an OR, a selected
   corporation shows ISSUE and REDEEM under the PAYS buttons. A button only
   moves one card (`moveShares`); the money follows the card through
   `checkShareTrades`, so dragging by hand is the same. `shareTerms` has the
   rules: 6.31 (one column left, market <= players), 6.32 (one column right,
   only before it runs), not both in one OR. After it ran, an issue counts as
   a forced train purchase (6.86): the price falls a column per share and all
   shares get the price below that, so each next share brings the difference.
   `issues` (saved, cleared each round). UNDO moves the cards back by itself.
   The Bank does not check that the corporation really needs a train.
10. Done (v0.26): phases and train limit (Bank section 9j). `checkPhase`
    counts the trains on the charters by card name. The first one of a later
    phase starts it, once the box of the current phase is empty (6.81; else a
    warning). `gamePhase` is saved (older saves: `phaseIII`). `startPhase`
    announces the effects, closes the unbought independents at III, and calls
    Global `changePhase`, which moves the pieces: phase marker, privates (III,
    but not a corporation's Mail Contract), their markers (IV), phased out
    trains sideways on charters and into the bag elsewhere. It warns over the
    train limit (6.83) and, when a corporation ran, to remove its phased out
    trains (6.69). A phase change cannot be undone. The PHASE III buttons on
    the Big 4 and Michigan Southern boards are gone.
11. Done (v0.26): game end (Bank section 9k). At $0 or less `breakBank` adds
    the money set aside ($12,000 minus the bank size, once; `bankBroken`) and
    sets `endSet`: the game ends after OR <endSet>.2 (10.1). 2 players: the
    4th phase IV train on the charters sets it one set later. In the last OR
    the round button says END THE GAME: `endGame` counts `finalScores` (cash,
    shares at the track price, and list prices of the privates before phase
    III; no treasuries) into the log and Global `showScores` (window
    `scorePanel` in Global.xml, closed per player). It changes nothing, so it
    can be pressed again after a correction. UNDO also takes back a broken
    bank. A game ended by bankruptcy (10.2) is not noticed.
12. Done (v0.26): UNDO button (Bank section 6b). An action (transfer, payout,
    private income, end of a round, the price drop of a President's sale)
    records its money, price tokens, `operated` mark, `incomePaid` and round
    between `startAction` and `finishAction`; `undoHistory` keeps the last 20
    (saved). New features that move money on a click must do the same: money
    that moves outside an action clears the list (`recordMoney`), as it goes
    with cards on the table (funding, purchase, draft, phase III). Cards and
    shares never move back. A token moved by hand since stays, with a warning.
13. Done (v0.26): private markers follow their card. When a Boomtown,
    Steamboat or Meat Packing card stays on a seat board or charter (Bank
    `checkPrivateMarkers`), Global `movePrivateMarkers` puts its markers on
    the card, except markers on the map. Works for the draft reveal, a draft
    by hand and a sale to a corporation.
14. Dropped (JR, 2026-12-15): charging for a private put on a seat. Every
    private is sold in the draft (3.2), and the automatic draft already
    charges; players never trade privates (11). A corporation buys one at an
    agreed price (6.91), paid with PAYS ANOTHER.
15. Done (v0.26): share trades are paid (Bank section 9g, `checkShareTrades`).
    Each company's settled shares are compared with the last settled state:
    seat to Stock Market pays the seller (any round: 6.88), Stock Market to
    seat pays the bank and charter to seat pays the corporation (Stock Round
    only). Seat to seat and back to a charter move no money; the launch pays
    for the President certificate. Shares of one sale get one price. It waits
    while the price token moves (`priceSettled`). `tradeReturns` (saved,
    cleared each round) are shares to put back after an UNDO or a purchase
    nobody could pay. Two unclear trades in the same second: pay by hand.
    Known gap: if a President swaps the certificate before selling, the
    price does not drop, as the seller is no longer the President.
16. Done (v0.26): new Bank board (JR's request). One selection drives every
    payment (section 5): `selectEntity` puts a gold frame on a seat or company,
    which stays selected; `updatePayments` redraws the buttons with the result
    or the reason they are pale, each refresh, editing only what changed
    (`setBankButton`). PAYS THE BANK, GETS FROM BANK and PAYS ANOTHER
    (`pickingReceiver`) replace FROM / TO / TRANSFER. `showNewGameArea` draws
    the bottom of the board. Look: parchment, ink and gold (section 1 colors);
    flat panels are buttons that do nothing (`addPanel`); labels take BBCode
    ([b], [RRGGBB]text[-]), not HTML tags; TTS draws a button 0.00058 wide per
    unit at scale 0.28; a line of NBSPs keeps the left aligned log in place.
    A test checks that no buttons overlap in any state. Positions checked live. Items 8 and 9 can add
    buttons for the selected company.
17. Done (v0.26): the other boards follow the Bank's look (JR's request).
    Each script repeats the colors it needs, as scripts cannot share them:
    change Bank.lua section 1 and the copies in Map, Seat, Private, Company,
    StockMarket, Board and the hex codes in Global.xml together. Seats and
    independents have an ink header band (`header`, a flat button just below
    the labels); the title moves with its length to start at the left edge.
    On these boards the band must be at y 0.1: at 0.08 it is hidden inside
    the board. On the map, `orderFrame` is the gold frame around the company
    that operates now, below its row. A company charter has one treasury
    label, "$290   3 shares".

Not worth it: route revenue, tile placement checks, forced train purchases.

## 2nd edition only (2021)

The rulebook on the table is already the 2nd edition (Steam Cloud copy of GMT's PDF, URL in build.py).
The rules are the same except:

- Two new privates. Little Miami: orange group, $40, income $15, two extra $0
  tile lays/upgrades in Cincinnati (H12) and Dayton (G13). Boomtown: blue
  group, $40, income $10, a $20 Pork Production marker for Cincinnati.
- Removals (2.3), from blue privates / orange privates / green corporations:
  5 players 1/1/0, 4 players 2/2/1, 3 players 3/3/2. With 2 players keep two privates per group.
- Small rules that matter only once prices are automated: the 100%-held rise
  stops at $550; redeeming at $550 costs $600; in a forced train purchase no
  share may be issued below $20; a corporation at its train limit cannot buy
  an independent; a bankruptcy sells shares without moving the price.

The build uses the Steam Cloud URLs in build.py for the deck and Pork Production markers.

Sharper tokens and markers: `HD_IMAGES` in build.py maps each 1024 px image in
"JRL Mod/HD Images" to the old URLs it replaces. JR uploaded all 17 to the
Cloud Manager folder "HD Images" (2026-12-14); the build swaps 51 references.
To find a new upload's URL, match the file's SHA-1 to its entry in Steam's
userdata/<id>/286160/remote/CloudInfo.bson. An empty URL keeps the old image.
The map ("Map HD.png", 6000 px) and the train sheets ("Deck Trains Front/Back
HD.png", 3x2 grid, `HD_DECKS`) are AI upscales made with Upscayl (UltraSharp
for the map, Standard for the trains), uploaded on 2026-12-14. The rulebook PDF is JR's unchanged copy on the Steam Cloud (RULEBOOK_URL). "Marker Remove IV.png" fixes
the old backs that said "remove VI" (the markers go in phase IV).
