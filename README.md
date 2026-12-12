# JRL 1846 – código do mod

Os scripts Lua do mod ficam em `scripts/`. Edite estes arquivos, não os saves.

| Arquivo | Objeto no TTS |
|---|---|
| `Bank.lua` | The Bank (`b539bd`): caixa, transferências, dividendos, log, contagem de ações |
| `Seat.lua` | Seat 1–5 (`{{N}}` vira o número do assento no build) |
| `Company.lua` | BO, CO, ER, GT, IC, NY, PR |
| `StockMarket.lua` | Stock Market |
| `Private.lua` | Big 4 e Michigan Southern (`{{NAME}}` vira o nome no build) |
| `Global.lua` | vazio de propósito: a lógica fica no The Bank |
| `Board.lua`, `BoardCabinet.lua`, `Extend.lua`, `Table.lua` | mesa e tabuleiro (sem mudanças desde a 0.12) |

## Gerar um save

```bash
python3 Mod/build.py "Save Games/Publicado 2018-10-15 (Workshop 1539180846)/1539180846.json" "Save Games/0.16 - Pagamento das independentes/TS_Save_4.json" "1846 - The Race for the Midwest"
```

O mod está publicado no Steam Workshop como "1846 - The Race for the Midwest" (item 1539180846).
Use como base o save dessa publicação, guardado em `Save Games/` (fora deste repositório).

O build copia o save base e troca só os scripts. Posições, assets e estado salvo vêm do save base.
Para jogar, gere o `.json` direto na pasta de saves do TTS. No Mac ela é `~/Library/Tabletop Simulator/Saves`; no Windows, `Documents/My Games/Tabletop Simulator/Saves`.

## Testes

```bash
cd Mod && lua tests/test_scripts.lua
```

Os testes rodam os scripts com uma imitação simples da API do TTS. Eles não substituem um teste dentro do jogo.

## Como o Bank.lua está organizado

O arquivo tem 10 seções numeradas (dados, botões, carregar/salvar, teclado, seleção, transferências, dividendos, log, ações, novo jogo).
As entidades são números: assentos 1–5, companhias 6–12, privadas 13–14, banco 15, bolsa 16. Use as constantes (`FIRST_COMPANY`, `BANK` etc.), não os números.
Os botões são criados com `addButton(nome, parâmetros)`, que dá o índice sozinho. Para mudar um botão depois, use `editBankButton(nome, mudanças)`.
