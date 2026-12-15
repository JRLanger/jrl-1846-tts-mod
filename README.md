# JRL 1846 – código do mod

Os scripts Lua do mod ficam em `scripts/`. Edite estes arquivos, não os saves.

| Arquivo | Objeto no TTS |
|---|---|
| `Bank.lua` | The Bank (`b539bd`): caixa, transferências, dividendos, log, contagem de ações |
| `Seat.lua` | Seat 1–5 (`{{N}}` vira o número do assento no build). O título mostra o nome Steam de quem está sentado na cor do assento ("Seat 1  JR.Langer"), atualizado pelo `Global.lua` quando alguém senta, sai ou troca de cor; nomes longos são cortados em 13 letras |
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

O mod usa a 2ª edição (2021). O sorteio inclui Little Miami no grupo laranja e Boomtown no azul. Com 2, 3, 4 ou 5 jogadores ficam, respectivamente, 2, 1, 2 ou 3 privadas de cada grupo. As fichas acompanham Boomtown. Com Auto setup desligado, faça o sorteio à mão. Os jogadores aplicam as habilidades; os marcadores saem sozinhos no início da fase IV.

A arrumação da mesa fica em `layout.py`: cada grupo de peças tem uma posição exata (fichas nos círculos das cartas das companhias, trens nas caixas das fases do mapa, privadas na ordem do setup, tiles por cor). As medidas foram tiradas no TTS e nas imagens; os comentários do arquivo explicam cada uma.
Para jogar, gere o `.json` direto na pasta de saves do TTS. No Mac ela é `~/Library/Tabletop Simulator/Saves`; no Windows, `Documents/My Games/Tabletop Simulator/Saves`.

### Save de teste (meio de jogo)

Para testar sem refazer o setup e o draft, `tools/test_save.py` pega o save que o build gerou e escreve outro já no meio de um jogo: 5 jogadores, começo da Stock Round 2 (depois da OR 1.2). PR, NY, B&O, C&O e GT foram lançadas, com fichas de preço na trilha ($112, $100, $80, $70, $70) e fichas de origem no mapa; ER e IC estão livres. Cada assento tem privadas (Ohio & Indiana está com a NY), Big 4 e Michigan Southern já receberam o caixa, as quatro primeiras companhias têm um trem 2 e há dinheiro em todos. Ao fim da Stock Round, B&O cai (ações na Stock Market) e C&O sobe (100% com jogadores); o presidente da PR tem ações para vender.

```bash
python3 Mod/tools/test_save.py "Save Games/0.23 - Em desenvolvimento/TS_Save_4.json" ~/Library/"Tabletop Simulator"/Saves/"JRL 1846 v0.27 Test.json" "JRL 1846 v0.27 Test"
```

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

Um NEW GAME (no rodapé do Bank) depois disso só zera o dinheiro e o log. Para mudar o número de jogadores, carregue o save de novo.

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

## Pagamentos no The Bank

1. Clique num assento ou numa companhia. Uma moldura dourada mostra quem está selecionado, e a seleção continua depois do pagamento. Cada botão mostra o dinheiro atual.
2. Digite o valor. CLR limpa o valor; outro clique limpa a seleção.
3. Clique no pagamento:
   - PAY FULL, PAY HALF e WITHHOLD pagam os dividendos e já mostram o valor por ação e o novo preço. Passe o mouse para ver quanto cada um recebe. A corrida tem que ser múltipla de $10. Michigan Southern e Big 4 têm só SPLIT 50/50;
   - PAYS THE BANK e GETS FROM BANK pagam ao banco ou recebem dele;
   - PAYS ANOTHER paga a outro assento ou companhia: clique nele em seguida. CANCEL desiste.

Um botão claro não pode ser usado agora; nos dividendos ele diz por quê, e nos outros um clique diz. Cada pagamento é uma linha no log; o chat diz quanto cada um recebeu.
A seleção é uma só para todos os jogadores.

## Rodadas e movimento dos preços

- O botão sob os círculos de rodada, no mapa (Map.lua), mostra a rodada atual: "END STOCK ROUND 1", "END OR 1.1", "END OR 1.2". O primeiro clique pede confirmação (fica vermelho por 4 segundos); o segundo encerra a rodada. O Bank move o marcador de rodada, registra no log e guarda a rodada no save.
- No começo de cada OR o Bank lembra de pagar a renda das privadas (até a fase III). A primeira OR do jogo avisa que vai em ordem inversa de preço.
- O Bank move a ficha de preço na trilha:
  - depois de um pagamento (6.75): sem pagamento ou menos da metade do preço, uma coluna para a esquerda; até o preço, fica; até o dobro, uma para a direita; o dobro ou mais, duas; a partir de $165, o triplo ou mais, três. Uma companhia que não rodou (a primeira OR) digita 0 e WITHHOLD;
  - no fim da rodada de ações (5.52), na ordem dos preços: uma para a esquerda se tem ações na Stock Market, uma para a direita se os jogadores têm 100%;
  - quando o presidente vende ações na rodada de ações (5.22): uma para a esquerda por venda. Uma venda dura a vez do jogador: outras ações da mesma companhia arrastadas depois, uma a uma, são a mesma venda até outro assento mudar de ações, o vendedor comprar, a rodada acabar ou passar um minuto sem nada novo. O chat e o log dizem quem vendeu e quantas ações.
- Uma ficha que entra numa coluna fica abaixo das que já estão lá (4.33); com a coluna cheia, empilha. O preço para em $550; em $0 o Bank avisa que a companhia fecha (5.26). Cada movimento diz o motivo no chat.
- Numa OR, o painel OPERATING ORDER, à direita dos círculos de rodada, mostra quem opera e em que ordem (4.2, 4.31): Michigan Southern, Big 4 e as companhias por preço, da maior para a menor (na OR 1.1, da menor para a maior). No empate, de cima para baixo na coluna. O chat e o log dizem a ordem no começo de cada OR.
  - Pagar dividendos ou usar WITHHOLD marca a companhia como "done", e o chat diz quem é a próxima. Um clique no nome marca ou desmarca à mão.
  - Se um preço muda durante a OR, a ordem das que ainda não operaram muda junto.
  - Ao encerrar a OR, o pedido de confirmação diz quem ainda não operou.

## Lançar uma companhia

Ponha o certificado de Presidente no tabuleiro de um assento. O Bank seleciona a companhia e mostra os preços iniciais, de $40 a $150 (regra 5.34). Um clique no preço faz o resto:

- o jogador paga o dobro do preço para a tesouraria da companhia. A IC recebe também o preço uma vez, do banco (5.35);
- uma ficha da companhia sai da pilha acima da trilha e vai para o preço, abaixo das que já estão na coluna;
- a ficha inicial vai para a cidade de origem, como antes.

Os preços que o jogador não pode pagar ficam claros. "BY HAND" não move nada: o dinheiro e a ficha ficam com vocês. Escolheu o preço errado? UNDO devolve tudo e mostra os preços de novo.

## Compra e venda de ações

Arraste a carta da ação; o dinheiro vai sozinho, cerca de um segundo depois, pelo preço atual:

- do assento para a Stock Market: o banco paga o vendedor (5.21). Vale também numa OR, quando o presidente vende para comprar um trem obrigatório (6.88);
- da Stock Market para o assento: o jogador paga o banco (5.32);
- da carta da companhia para o assento: o jogador paga a companhia (5.33).

Todas as ações de uma mesma venda recebem o mesmo preço, mesmo arrastadas uma a uma; depois o preço cai se quem vendeu é o presidente. Trocas entre jogadores (mudança de presidente) não movem dinheiro. Se o jogador não pode pagar, o Bank avisa e pede para devolver a ação. Arrastou por engano? Aperte UNDO primeiro e depois devolva a ação: a volta não move dinheiro.

## Emitir e recomprar ações

Numa OR, selecione a companhia no Bank. Aparecem dois botões, uma ação por clique:

- **ISSUE 1 SHARE**: a companhia vende uma ação da sua carta para a Stock Market e recebe o preço uma coluna à esquerda (6.31). A Stock Market não pode ter mais ações dela do que os jogadores.
- **REDEEM 1 SHARE**: a companhia recompra uma ação da Stock Market pelo preço uma coluna à direita (6.32), só antes de operar.

O Bank move a carta e o dinheiro; arrastar a carta à mão dá no mesmo. A companhia não pode emitir e recomprar na mesma OR, e o preço da ação não muda.

Depois que a companhia operou, ISSUE vale como emissão para um trem obrigatório (6.86): o preço cai uma coluna por ação, e todas recebem o preço abaixo desse. O Bank não confere se ela precisa mesmo do trem.

## Fases e limite de trens

A fase muda sozinha quando o primeiro trem da fase seguinte fica na carta de uma companhia. Antes disso, todos os trens da fase atual precisam ter saído da caixa no mapa (6.81); se não, o Bank só avisa.

- **Fase II:** o marcador de fase anda e o Bank diz o que muda.
- **Fase III:** as privadas vão para a sacola (a Mail Contract fica, se for de uma companhia). A Big 4 e a Michigan Southern que ninguém comprou fecham, e o dinheiro delas volta ao banco. Os trens 2 viram de lado.
- **Fase IV:** saem os marcadores das privadas e os trens 2. Os trens 3/5 e 4 viram de lado.

Trem de lado está obsoleto: roda mais uma vez e não conta no limite. Depois que a companhia opera, o Bank lembra de retirá-lo (6.69). O Bank também avisa quando uma companhia passa do limite de trens (6.83), mas não bloqueia.

A mudança de fase não pode ser desfeita. As peças ficam na sacola "Removed at setup".

## Fim de jogo

Quando o banco fica sem dinheiro, o Bank soma as notas de $500 separadas no setup e avisa quando o jogo acaba: depois da segunda OR da sequência em que ele quebrou (10.1). Com 2 jogadores, comprar o último trem da fase IV também marca o fim, uma sequência completa depois.

Na última OR o botão do mapa vira **END THE GAME**. Depois do último pagamento, clique duas vezes: uma janela mostra a classificação de todos, e o log guarda os números. A conta é dinheiro mais ações pelo preço final (10.3). Os caixas das companhias não contam. As privadas só contam, pelo preço de lista sem a dívida, se o jogo acabar antes da fase III.

O botão não muda nada na mesa: se faltou corrigir algo, corrija e clique de novo. Se o jogo acabar por falência de todos menos um (10.2), conte à mão.

## Desfazer (UNDO)

O botão UNDO, embaixo no The Bank, desfaz a última ação e mostra qual é ela. O primeiro clique pergunta (o botão fica vermelho); o segundo desfaz. Dá para voltar várias ações, uma por vez, até 20.

- Desfaz pagamentos, compras e vendas de ações, o lançamento de uma companhia, dividendos (com a ficha de preço e a marca "done" da companhia), a renda das privadas, o fim de uma rodada e a queda de preço da venda do presidente.
- As cartas e ações não voltam sozinhas: mova à mão. Se alguém moveu a ficha de preço depois, o Bank avisa em que preço colocá-la.
- O log guarda a ação e a linha "Undone".
- Não dá para voltar além do dinheiro inicial ou da compra da Big 4 ou da Michigan Southern, do começo da fase III ou de um jogo novo.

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
| v0.26 | publicada em 2026-12-15 | tag `v0.26` |
| v0.27 | em desenvolvimento | — |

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
