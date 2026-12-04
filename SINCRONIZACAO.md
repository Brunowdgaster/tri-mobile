# O núcleo que os três apps têm de calcular igual

Este projeto escreve **o mesmo app** em Kotlin (Android), Objective-C/Swift
(iOS) e Dart (Flutter). Antes de qualquer tela, ele fixa aqui o que os três
têm de concordar — e o que *não* é objeto deste repositório.

## O que este projeto NÃO afirma

Que algum APK foi gerado, que algum IPA foi assinado, que alguma tela foi
renderizada. **Nada aqui vai para um aparelho.** Não há SDK do Android nem
Xcode nesta máquina, e inventar números de *startup* ou de tamanho de binário
sem produzi-los seria a única coisa que este portfólio não faz.

O que está aqui é o **núcleo de sincronização**: o código que decide o estado
final quando dois aparelhos editaram o mesmo diário offline. É onde moram os
defeitos que importam, é o que dá para verificar sem aparelho nenhum, e é a
parte que cada plataforma reimplementa na sua linguagem.

> A tabela de LOC/startup/tamanho que o plano promete depende de um build
> real. Ela entra quando houver build real, e não antes. Até lá, a linha do
> ROADMAP que a promete está marcada como **não cumprida**, e não como feita.

## O problema, concretamente

Um diário de treino. O aparelho funciona **offline**: toda edição vira uma
entrada num log local. Quando dois aparelhos se encontram, os logs se juntam.

A pergunta que decide se o app presta:

> Dois aparelhos que editaram offline e sincronizaram em **ordens diferentes**
> chegam ao **mesmo estado**?

Se a resposta for "quase sempre", o app perde dados de usuário em silêncio. É
o pior defeito possível num diário: ninguém percebe até precisar do histórico.

## O registro

Uma entrada do log, em texto de largura fixa por campo, separado por `|`:

```
<relogio>|<aparelho>|<seq>|<acao>|<treino>|<campo>|<valor>
```

| campo | largura | o quê |
|---|---|---|
| `relogio` | 10 dígitos | relógio de Lamport, com zeros à esquerda |
| `aparelho` | 4 chars | identificador do aparelho (`A001`, `B002`, …) |
| `seq` | 6 dígitos | contador local do aparelho, começando em 1 |
| `acao` | 6 chars | `CRIAR `, `ALTER `, `APAGAR` — preenchido com espaços |
| `treino` | 8 chars | identificador do treino editado |
| `campo` | 10 chars | o campo editado, preenchido com espaços |
| `valor` | até 20 chars | o valor, preenchido com espaços |

A largura fixa não é capricho: ela faz a comparação entre linguagens ser
`cmp` e não "parse os dois e compare as estruturas". Um parser diferente em
cada linguagem seria uma terceira coisa a verificar.

### O preenchimento é **qualquer byte `≤ 0x20`**, e isso é normativo

Não apenas o espaço. A regra precisa ser dita porque as linguagens discordam
dela por omissão:

| | o que `trim()` remove |
|---|---|
| **Java** | todo caractere com código `≤ 0x20` — inclui os de controle |
| **Kotlin** | o que `Char.isWhitespace()` aceita — **não** inclui `0x01` |

Com preenchimento de espaço comum os dois concordam. Com um byte de controle
num campo — de um arquivo truncado, de uma serialização malfeita, de um campo
copiado de outro sistema — eles passam a devolver **estados diferentes, sem
erro nenhum**.

Fixar a regra aqui torna o `trim()` padrão do Kotlin simplesmente **errado**,
em vez de "uma diferença de interpretação". O cenário `c08` existe para que
isso seja verificado e não confiado.

## A regra de junção

O estado final de um treino é construído assim:

1. **União, com deduplicação por `(aparelho, seq)`.** O mesmo evento pode
   chegar por dois caminhos; ele conta uma vez.
2. **Por campo, vence o maior `relogio`.** É *last-write-wins* sobre relógio
   de Lamport, e não sobre hora do aparelho — relógio de parede de celular
   anda para trás, e um LWW sobre ele apaga edições novas com edições velhas.
3. **Empate de `relogio` resolve por `aparelho`, lexicográfico, maior vence.**
   Empate acontece: dois aparelhos offline chegam ao mesmo Lamport sem se
   falarem. Sem uma regra total, a junção deixa de ser determinística — e é
   exatamente aí que os dois aparelhos divergem em silêncio.
4. **`APAGAR` é uma lápide e vence qualquer `ALTER` de relógio menor ou
   igual.** Um `ALTER` com relógio ESTRITAMENTE maior ressuscita o treino.

> A regra 4 é uma decisão, não uma consequência. A alternativa — apagar vence
> sempre — faz o usuário perder uma edição feita *depois* do apagamento, em
> outro aparelho, e ele nunca saberá por quê. A escolha aqui é a que preserva
> o trabalho mais recente, e o preço é que ressuscitar é possível.

## As três propriedades, que são o verdadeiro teste

Comparar a saída de três implementações num corpus fixo mostra que elas
**concordam**. Não mostra que a regra está certa. Estas três mostram:

| propriedade | o que diz | o que quebra sem ela |
|---|---|---|
| **independente de ordem** | toda permutação das réplicas dá o mesmo estado | a ordem do encontro muda o estado |
| **idempotente** | repetir uma réplica não muda nada | sincronizar duas vezes duplica ou altera dados |

As duas juntas fazem a junção ser **determinística sob qualquer topologia de
sincronização**, que é a propriedade que o usuário percebe como "meus dados
estão certos".

A suíte verifica ambas sobre **todas as `n!` permutações** do corpus, e não
sobre uma amostra.

> **Esta tabela tinha três linhas, e a do meio não era testável.** Ela
> prometia associatividade — `junta(junta(A,B),C) == junta(A,junta(B,C))` — e
> essa expressão **não é bem-tipada** neste desenho: a junção recebe *logs* e
> devolve um *estado*, e o estado não é um log (não tem `seq`, não tem `acao`,
> e perdeu os eventos vencidos). `junta(A,B)` não pode entrar numa segunda
> junção.
>
> Eu escrevi a linha antes de existir implementação, e ela soava certa. Para
> uma junção **n-ária** a pergunta correta é a independência de ordem, que
> cobre o que a associatividade cobriria: se toda permutação dá o mesmo
> resultado, nenhuma topologia de sincronização produz estado diferente.

## Os casos de borda que o corpus tem de conter

| # | caso | por que existe |
|---|---|---|
| 1 | dois aparelhos, mesmo campo, relógios diferentes | o LWW básico |
| 2 | dois aparelhos, mesmo campo, **mesmo relógio** | força a regra 3; sem ela, não-determinismo |
| 3 | `APAGAR` e `ALTER` no mesmo relógio | força a regra 4 |
| 4 | `ALTER` com relógio **maior** que o `APAGAR` | a ressurreição, que é a decisão declarada |
| 5 | evento duplicado em dois logs | força a deduplicação |
| 6 | três aparelhos, cadeia de edições | força a associatividade |
| 7 | campos diferentes do mesmo treino | a junção é por CAMPO, não por treino |
| 8 | byte de **controle** no preenchimento | força a regra `≤ 0x20`; o `trim()` padrão do Kotlin falha aqui |
