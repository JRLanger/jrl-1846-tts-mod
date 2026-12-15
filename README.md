# JRL 1846 – código do mod

Os scripts Lua do mod ficam em `scripts/`. Edite estes arquivos, não os saves.

| Arquivo | Objeto no TTS |
|---|---|
| `Bank.lua` | The Bank (`b539bd`): caixa, transferências, dividendos, log, contagem de ações |
| `Seat.lua` | Seat 1–5 (`{{N}}` vira o número do assento no build). O título mostra o nome Steam de quem está sentado na cor do assento ("Seat 1 - JR.Langer"), atualizado pelo `Global.lua` quando alguém senta, sai ou troca de cor; nomes longos são cortados em 13 letras |
| `Company.lua` | B&O, C&O, ER, GT, IC, NY, PR |
| `StockMarket.lua` | Stock Market |
| `Private.lua` | Big 4 e Michigan Southern (`{{NAME}}` vira o nome no build) |
| `Global.lua` e `Global.xml` | Global: arruma a mesa para o número de jogadores (remoções, trens, Priority Deal, baralho do draft das privadas) e conduz o draft das privadas, com os painéis em `Global.xml`. O The Bank chama na primeira escolha de número de jogadores |
| `Board.lua`, `BoardCabinet.lua`, `Extend.lua`, `Table.lua` | mesa e tabuleiro (sem mudanças desde a 0.12) |

## Gerar um save

```bash
python3 Mod/build.py "Save Games/Publicado 2018-10-15 (Workshop 1539180846)/1539180846.json" "Save Games/0.23 - Em desenvolvimento/TS_Save_4.json" "1846 - The Race for the Midwest"
```

O mod está publicado no Steam Workshop como "1846 - The Race for the Midwest" (item 1539180846).
Use como base o save dessa publicação, guardado em `Save Games/` (fora deste repositório).

O build copia o save base, troca os scripts, dá nome às peças, completa as peças de um jogo de 5 jogadores, põe o saco "Removed at setup" (na borda de madeira da esquerda, logo abaixo do livro de regras) e o livro de regras (um PDF do TTS com a 2ª edição, de 2021: uma cópia sem alterações do PDF da GMT, no Steam Cloud), faz as privadas e as Player Cards esconderem nome e face quando viradas para baixo (também no draft à mão), trava os tabuleiros dos assentos (uma tecla ou um clique perdido não os apaga nem arrasta; os scripts ainda os movem), limpa o estado do Bank (o jogo começa sem iniciar) e arruma a mesa. Ele confere se todo GUID citado no `Global.lua` existe no save. O build usa as imagens da 2ª edição já hospedadas no Steam Cloud. Para trocar as URLs, use `--deck-url` e `--pork-url`. As fichas das companhias e os marcadores têm versões de 1024 px, tiradas da arte vetorial do livro de regras de 2021, em `HD Images/` (fora do repositório). Elas estão no Cloud Manager (pasta "HD Images") e o build já usa as URLs delas, de `HD_IMAGES` no `build.py`; com uma URL vazia, o build mantém a imagem antiga. O mapa (6000 px) e as cartas de trem (folhas 3x2, `HD_DECKS`) foram ampliados com IA no Upscayl e também estão no Cloud Manager.

O mod usa a 2ª edição (2021). O sorteio inclui Little Miami no grupo laranja e Boomtown no azul. Com 2, 3, 4 ou 5 jogadores ficam, respectivamente, 2, 1, 2 ou 3 privadas de cada grupo. As fichas acompanham Boomtown. Com Auto setup desligado, faça o sorteio à mão. Os jogadores aplicam as habilidades e retiram os marcadores no início da fase IV.

A arrumação da mesa fica em `layout.py`: cada grupo de peças tem uma posição exata (fichas nos círculos das cartas das companhias, trens nas caixas das fases do mapa, privadas na ordem do setup, tiles por cor). As medidas foram tiradas no TTS e nas imagens; os comentários do arquivo explicam cada uma.
Para jogar, gere o `.json` direto na pasta de saves do TTS. No Mac ela é `~/Library/Tabletop Simulator/Saves`; no Windows, `Documents/My Games/Tabletop Simulator/Saves`.

## Setup automático

Na mesa ainda não iniciada, escolher o número de jogadores no The Bank faz o setup das regras (seções 2 e 3 do livro de regras da GMT, 2016) e, com 2 jogadores, da variante de Tom Lehmann:

- guarda os assentos que não serão usados e espalha os outros (e as mãos dos jogadores) por todo o comprimento da mesa;
- remove privadas e companhias ao acaso por grupo (laranja, azul, verde; com 2 jogadores, uma de {GT, NY, ER, PR} e uma de {B&O, C&O, IC}). A companhia removida deixa uma ficha cinza na cidade de origem e, com 2 jogadores, outra na cidade bloqueada; as cartas de companhia que ficam se juntam na grade, sem buracos;
- tira os trens a mais (5/6/7, 4/5/6 e 3/4/5 para 3/4/5 jogadores; 5/5/3/4 com 2);
- sorteia os lugares (regra 2.1): os jogadores sentados vão para os assentos 1 a N em ordem aleatória, que é a ordem de jogo, e o assento 1 recebe o Priority Deal. Se o número de jogadores sentados não bate, ninguém muda de lugar e o Priority Deal vai para um assento ao acaso;
- 3 a 5 jogadores: embaralha as privadas em jogo com uma Player Card por jogador num baralho virado para baixo ("Private Draft"); 2 jogadores: deixa as privadas abertas numa fila;
- tudo o que sai vai para o saco "Removed at setup"; os botões dos assentos e das companhias removidos ficam desligados no The Bank.

O setup anda devagar, um passo a cada 2 segundos: as peças sobem, atravessam a mesa por cima de tudo (travadas, para não empurrar nada) e descem no saco ou no mapa; quando uma carta de companhia muda de lugar, as peças dela esperam no ar e descem sobre ela depois, e cada passo aparece na tela e no log do The Bank.

Quem quiser montar a mesa à mão ou com regras da casa desliga o botão "Auto setup" no The Bank antes de escolher o número de jogadores: aí só o dinheiro é preparado.

Um New Game depois disso só zera o dinheiro e o log. Para mudar o número de jogadores, carregue o save de novo.

## Draft das privadas

Com 3 a 5 jogadores e o botão "Auto draft" do The Bank em ON (ele aparece ao lado do "Auto setup" antes de escolher o número de jogadores; com ele OFF, o log explica como fazer o draft à mão), o setup termina com uma pausa: as privadas em jogo ficam viradas para cima numa fileira embaixo do mapa, para todos verem as privadas e as companhias da partida. No topo da tela, "Start draft" embaralha as privadas e as Player Cards no baralho do draft e começa o draft automático (regras 3.2 a 3.23); "Draft by hand" faz o baralho e deixa o draft para os jogadores. O save guarda a pausa. No draft automático:

- começa o assento à direita do Priority Deal (o anterior) e segue em ordem inversa dos assentos;
- na sua vez, jogadores + 2 cartas saem do fundo do baralho e ficam viradas para baixo numa fila logo abaixo dele, centralizada. Um painel que só o jogador da vez vê lista as cartas com o preço, a renda e o que cada privada faz (o texto da carta, para quem não conhece o jogo); ele escolhe uma, que vai virada para baixo para a frente do seu assento. As outras voltam para o topo do baralho em ordem aleatória;
- quando sobra só uma privada e nenhuma Player Card, ela é oferecida aberta, na ordem: cada passe baixa $10 e, a $0, o jogador da vez fica com ela (regra 3.22);
- no fim, as privadas viram para cima no assento de cada um, o Bank cobra cada preço (Big 4 $100 e Michigan Southern $140, já com a dívida) e as Player Cards vão para o saco. Quando o Bank dá o dinheiro inicial da Big 4 ou da Michigan Southern (a carta chegou ao tabuleiro de um jogador), a ficha dela vai para Indianápolis (G9) ou Detroit (C15). Isso vale para qualquer forma de draft. Uma ferrovia independente que ninguém comprou fica com a ficha no próprio tabuleiro (regras 3.21 e 3.23);
- durante o draft o Bank não dá o dinheiro inicial da Big 4 e da Michigan Southern, para não revelar quem ficou com elas; o dinheiro entra depois da revelação;
- enquanto o draft corre, ninguém consegue pegar, virar ou mover o baralho, as cartas da fila e as escolhidas, nem ver o nome delas passando o mouse; elas voltam ao normal na revelação ou com "Draft by hand";
- um assento sem ninguém sentado é jogado pelo host (dá para testar sozinho);
- o botão "Draft by hand", no topo da tela, desliga o draft automático no meio e devolve ao baralho as cartas da vez; o save guarda um draft em andamento.

Com 2 jogadores a compra das privadas continua à mão.

As mãos dos jogadores ficam logo depois da beira da mesa, atrás do tabuleiro de cada assento, embaixo do nome do jogador. Em 2018 elas eram zonas minúsculas escondidas, e nenhuma carta entrava numa mão. No draft à mão, o jogador da vez passa o mouse no baralho "Private Draft" e aperta o número de cartas a tirar: elas vão direto para a mão dele.

## Marcadores das privadas

Boomtown, Steamboat Company e Meat Packing Company têm marcadores. Quando a carta de uma delas fica no tabuleiro de um jogador ou na carta de uma companhia, os marcadores vão para cima da carta. Isso vale na revelação do draft, no draft à mão e quando a privada é vendida a uma companhia. Um marcador que já está no mapa não sai do lugar: um jogador já o colocou. Durante o draft automático nada se move; os marcadores seguem as cartas depois da revelação.

## Renda das privadas

No começo de cada rodada de operações, aperte "PRIVATE INCOME" no The Bank (regras 4.2A e 6.1A). O Bank paga a renda de cada privada a quem tem a carta: o jogador (carta no tabuleiro do assento) ou a companhia (carta na carta da companhia). Passe o mouse no botão para ver quem vai receber quanto antes de apertar.

- Big 4 e Michigan Southern não têm renda (elas operam), e a Mail Contract rende $0.
- Cartas na mão, na bolsa ou fora dos tabuleiros não recebem.
- Se o dono da Steamboat Company é um jogador, o Bank lembra que ele pode designar o marcador do porto agora.
- Um segundo clique antes de alguma ferrovia pagar dividendos pede confirmação (o botão fica vermelho, "PAY INCOME AGAIN?"), para um clique duplo não pagar duas vezes.
- Depois da fase III as privadas saem do jogo e o botão só avisa. Durante o draft o botão não paga.

## Limites de ações e de certificados

O tabuleiro de cada assento mostra, acima das ações, a linha "Certificates 9/12", alinhada à direita sob o dinheiro: os certificados do jogador e o limite (regras 5.36 e 5.4). O Bank só avisa; ele não bloqueia nada.

- Cada ação conta um certificado, o certificado de presidente também conta um, e cada privada no tabuleiro do jogador conta um. Uma privada na carta de uma companhia não conta (5.42).
- O limite vem da tabela 5.4, pelo número de jogadores e de companhias em jogo. Com 2 jogadores vale a variante do Lehmann: 19 certificados (16 depois que uma companhia fecha) e 70% por companhia; com 3 a 5, 60%.
- Uma companhia conta como fechada (8.2) quando nenhuma ação dela aparece em assento, carta de companhia ou bolsa por uns 3 segundos.
- Acima de um limite, o texto do tabuleiro fica vermelho, a linha da companhia ganha ">60%" (">70%" com 2 jogadores) e o Bank avisa todos uma vez. Ele avisa de novo se o jogador voltar ao limite e passar outra vez.
- Ao carregar um save o tabuleiro mostra o estado, sem aviso. Durante o draft não há aviso.

## Presidentes e lançamento das companhias

- Quando o certificado de presidente de uma companhia fica pela primeira vez no tabuleiro de um jogador, a companhia foi lançada (5.34): a primeira ficha dela (a da esquerda, na carta da companhia) vai para a cidade de origem no mapa. Uma ficha que já está no mapa não sai do lugar. Uma troca de presidente não move ficha.
- Quando um jogador tem mais ações de uma companhia que o presidente, o Bank avisa todos e registra no log quem deve virar presidente (5.24, 5.37). Empate não troca; entre empatados vale o primeiro assento no sentido horário a partir do presidente. O Bank não troca os certificados: os jogadores trocam o certificado de presidente por duas ações.
- Ao carregar um save e durante o draft não há aviso nem ficha.

## Preços das ações

- Cada companhia tem uma ficha dela na trilha de preços no alto do mapa (31 colunas, de $0 a $550). O Bank lê onde a ficha está: a coluna dá o preço; numa coluna, a ficha mais acima chegou primeiro (4.31) e, numa pilha, a de baixo.
- Cada preço novo vai para o log e para o chat ("NY share price $90 (was $80)") quando a ficha para numa coluna. As colunas por onde ela passa não contam. Enquanto a ficha está na mão de um jogador, o Bank guarda o preço anterior.
- Duas fichas da mesma companhia na trilha: o Bank avisa uma vez e não lê preço até uma sair.
- As posições da trilha foram medidas na imagem do mapa (constantes `TRACK_*` na seção 9d do Bank.lua). Os próximos itens (mover preços, ordem de operação, emitir e resgatar) usam `sharePrice` e `priceOrder`.

## Versões

A versão muda só quando um lote vai para o Workshop. Entre uploads, os builds usam a próxima versão e sobrescrevem a pasta `Save Games/<versão> - Em desenvolvimento`.
Cada upload ganha uma tag no git (`v0.18`, `v0.22`…), para que qualquer versão publicada possa ser gerada de novo.

| Versão | Workshop | Commit |
|---|---|---|
| v0.18 | publicada em 2026-12-12 | tag `v0.18` |
| v0.22 | publicada em 2026-12-12 | tag `v0.22` |
| v0.23 | publicada em 2026-12-13 | tag `v0.23` |
| v0.24 | publicada em 2026-12-13 | tag `v0.24` |
| v0.25 | publicada em 2026-12-14 | tag `v0.25` |
| v0.26 | em desenvolvimento | — |

## Ideias futuras

- Bloquear (não só avisar) compras acima dos limites de ações e de certificados.

## Testes

```bash
cd Mod && lua tests/test_scripts.lua
```

Os testes rodam os scripts com uma imitação simples da API do TTS. Eles não substituem um teste dentro do jogo.

## Como o Bank.lua está organizado

O arquivo tem 10 seções numeradas (dados, botões, carregar/salvar, teclado, seleção, transferências, dividendos, log, ações, novo jogo).
As entidades são números: assentos 1–5, companhias 6–12, privadas 13–14, banco 15, bolsa 16. Use as constantes (`FIRST_COMPANY`, `BANK` etc.), não os números.
Os botões são criados com `addButton(nome, parâmetros)`, que dá o índice sozinho. Para mudar um botão depois, use `editBankButton(nome, mudanças)`.
