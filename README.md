# tri-mobile — o mesmo app, três vezes, começando pela parte que custa dados

<!-- APRESENTACAO: gerado por p12-toolbelt/lua/apresenta.lua -->

## Sobre este repositório — **P08 de 14**

### O que este projeto faz

**Um aplicativo que funciona sem internet — e o problema que isso cria.**

Um diário de treino no celular precisa funcionar na academia, onde o sinal
falha. Então cada aparelho anota as coisas **localmente** e sincroniza depois.
Isso se chama *offline-first*.

E aí aparece o problema de verdade: **dois aparelhos editaram a mesma coisa
sem rede, cada um à sua maneira. Quando eles se encontram, qual versão vale?**

Se a regra que decide isso tiver qualquer falha, o aplicativo **apaga treinos
em silêncio** — e ninguém percebe até precisar do histórico. É o pior defeito
possível num diário.

Este repositório resolve exatamente essa regra, e a escreve **cinco vezes**,
nas cinco linguagens reais de aplicativo móvel. As cinco têm de chegar ao
mesmo estado final — inclusive quando a sincronização acontece em **ordens
diferentes**.

### Por que ele existe

Este é o **projeto P08 — `tri-mobile`**, o oitavo de **catorze projetos** de um portfólio
cuja finalidade é demonstrar domínio do **maior número possível de
linguagens de programação** — hoje **102 linguagens distintas**, e cada
uma **verificada por execução**, não por aparecer numa lista.

São catorze projetos em **quinze repositórios**: o décimo quinto é o **índice**, que guarda o
plano, o ambiente e a contagem do conjunto — e não é um projeto.

O que isso quer dizer, concretamente: nenhuma linguagem entra na contagem
por ter um arquivo no repositório. Ela entra quando existe uma suíte que a
**roda** e compara o resultado com uma referência independente — e quando
essa suíte passa na integração contínua, numa máquina limpa. São
**121 de 132** itens feitos no conjunto.

O índice — o plano dos catorze projetos, o ambiente completo e a contagem
auditável — está em
**[poliglota](https://github.com/Brunowdgaster/poliglota)**, onde este repositório
aparece como **P08**.

### As cinco linguagens deste projeto

- **Dart**
- **Java**
- **Kotlin**
- **Objective-C**
- **Swift**

### As ferramentas usadas, e por quê

Cinco implementações do mesmo núcleo de sincronização, e as ferramentas são
os **toolchains reais de aplicativo móvel** — sem aparelho. `default-jdk` e
`kotlin` dão o par Android (legado em Java, código novo em Kotlin, que num
app real convivem de verdade); `gobjc` + `libgnustep-base-dev` dão
Objective-C **sem Xcode**, com o Foundation do GNUstep; `swiftlang` dá Swift
**em Linux**, do `apt`; e o Dart vem do repositório `apt` **oficial do
Google**, porque o SDK não está no do Ubuntu.

O GNUstep rende um achado próprio: o GCC implementou as adições de 2006 do
Objective-C e **nunca** os literais `@[]`/`@{}` nem os blocos `^{ }`, que
vieram do Clang em 2012. A diferença para o Objective-C de hoje não é de
versão, é de **era** — e está medida recurso a recurso.

Toda ferramenta instalada para este portfólio está registrada no
**[AMBIENTE.md](https://github.com/Brunowdgaster/poliglota/blob/main/AMBIENTE.md)**
do índice — com versão, tamanho em disco, **o comando que a desinstala**
e o motivo de ela existir. **Nada foi pago**: a regra declarada do
portfólio é usar apenas o que é gratuito e sem cadastro.

### Como foi desenvolvido

A pergunta que decide se o app presta é: *dois aparelhos que editaram
offline e sincronizaram em **ordens diferentes** chegam ao mesmo estado?* Se
a resposta for "quase sempre", o app perde dados em silêncio — o pior defeito
possível num diário, porque ninguém percebe até precisar do histórico.

A suíte prova independência de ordem em **20 permutações**, idempotência, e
igualdade byte a byte entre as cinco. Há também uma implementação
**deliberadamente defeituosa** que a suíte precisa **reprovar** — porque um
verificador que nunca reprova nada não é evidência de nada.

O achado: o spec fixa que preenchimento é *qualquer byte `≤ 0x20`*, e o
`trim()` padrão das linguagens fecha **1 a 3** — só o do Java concorda. O
spec foi escrito contra o comportamento de **uma** delas, e quem usasse a
biblioteca erraria em três de quatro.

O método é o mesmo nos catorze repositórios: **a afirmação
vem sempre com o comando que a verifica**. Quando uma ferramenta falta, a
suíte diz `pulado` em vez de passar em silêncio — e a variável de
ambiente **`P08_EXIGE=1`** transforma pulo em falha, que é o modo que a
integração contínua usa. *Verde porque a ferramenta faltou* não é verde.

<!-- FIM APRESENTACAO -->

Um diário de treino **offline-first**: cada aparelho edita sem rede, e os logs
se juntam quando dois aparelhos se encontram.

Este repositório começa pelo **núcleo de sincronização** — o código que decide
o estado final quando dois aparelhos editaram offline. É onde moram os
defeitos que o usuário percebe como *"sumiu um treino"*, e é a única parte que
dá para verificar sem aparelho nenhum.

## `dart/` — a terceira via, e o **quarto dado** do `trim()`

Dart 3.14.0, do repositório apt **oficial do Google** — o SDK não está no apt do
Ubuntu (os pacotes com "dart" no nome de lá são outra coisa: a biblioteca de
robótica DART e o Dart Sass).

8/8 cenários idênticos ao esperado, byte a byte com o Java, e as três
propriedades valendo — na primeira rodada.

### O que o plano prometia e o que **não** está aqui

> Dart/Flutter é a terceira via, com medição de **tamanho de binário**, **tempo
> de startup** e **fidelidade de UI**.

Das quatro coisas, **uma** está aqui: o núcleo. Não há Flutter, widget, APK nem
tela — e portanto não há fidelidade de UI nem tempo de *startup de app*. Essa
tabela depende de build em aparelho real, o `ROADMAP` a marca como **não
cumprida**, e este diretório **não a cumpre**.

### O que ele acrescenta de verdade

O `SINCRONIZACAO.md` fixa que preenchimento é **qualquer byte `≤ 0x20`**. Com o
Dart, o placar das quatro linguagens do núcleo fecha:

| | remove o `0x01`? |
|---|---|
| **Java** `trim()` | **sim** |
| **Kotlin** `trim()` | não |
| **Swift** `.trimmingCharacters(in: .whitespaces)` | não |
| **Dart** `trim()` | não |

**Um a três** — e isso diz algo sobre o **spec**, não sobre as linguagens: a
regra normativa coincide exatamente com o `trim()` do **Java**, e três das
quatro discordam dela por omissão.

Não é que três linguagens estejam erradas. É que **o spec foi escrito contra o
comportamento de uma delas**. Quem implementasse "usando a biblioteca" estaria
errado em três de quatro — e é por isso que cada porte escreve a regra à mão,
como desigualdade sobre bytes.

### E o que ele **não** acrescenta, medido e rotulado

A `String` do Dart é sequência de **UTF-16**, igual à do Java. Então a
armadilha de *grapheme cluster* do Swift **não se repete**:

| `"e" + U+0301` | Swift | Dart | Java |
|---|---|---|---|
| "quantos caracteres?" | **1** | **2** | **2** |
| escalares Unicode | 2 | 2 | 2 |
| bytes UTF-8 | 3 | 3 | 3 |

Dizer isso é mais útil que não dizer: é uma **concordância que vem de graça**, e
concordância de graça não é evidência de nada. O parse continua por bytes
porque o *spec* fala em bytes — não porque o Dart obrigue.

## `swift/` — o iOS moderno, no Linux, **sem Apple nenhuma**

`swiftlang` 6.1.3, do apt do Ubuntu. Não há Xcode, não há SwiftUI, não há IPA:
o que roda aqui é o núcleo de junção — a única parte verificável sem aparelho,
exatamente como o resto deste repositório declara.

Resultado da primeira rodada: **8/8 cenários idênticos ao esperado** escrito à
mão a partir do `SINCRONIZACAO.md`, **byte a byte com o Java**, e as três
propriedades valem (independência de ordem em 20 permutações, idempotência,
concordância com o spec).

### Este item estava marcado como bloqueado, e a marcação era minha e errada

A declaração desta suíte dizia, por muitas rodadas:

> faltam Swift (**sem toolchain gratuito aqui**) e Dart

Era **falso**. O pacote está no apt, livre e sem cadastro. Eu classifiquei o
Swift como bloqueado **sem rodar `apt-cache policy`**, e a frase ficou numa
seção que existe precisamente para que ausências sejam *declaradas* em vez de
descobertas — afirmando um bloqueio que não existia.

Nenhuma guarda pega isso: nenhum programa sabe o que eu deixei de sondar. O que
resta é a regra, agora escrita: **antes de escrever "bloqueado", sondar.**

### O que só o Swift acrescenta: o terceiro dado do `trim()`

O `SINCRONIZACAO.md` fixa que o preenchimento é **qualquer byte `≤ 0x20`**, e o
cenário `c08` existe porque as linguagens discordam disso por omissão. Swift é o
terceiro dado, e `--trim` **mede**:

| | remove o `0x01`? |
|---|---|
| **Java** `trim()` | **sim** — todo caractere `≤ 0x20` |
| **Kotlin** `trim()` | não — `isWhitespace()` não o inclui |
| **Swift** `.trimmingCharacters(in: .whitespaces)` | **não** — `.whitespaces` é um conjunto *Unicode*, e `0x01` não é espaço em Unicode |

```
o valor cru tem 7 bytes: 0x01 'valor' 0x01

  pelo spec (byte <= 0x20)                "valor" -- 5 bytes
  por trimmingCharacters(.whitespaces)    "valor" -- 7 bytes
```

Então o `trim` de biblioteca do Swift está **errado para este spec**, do mesmo
modo que o do Kotlin. Por isso o `apara()` é uma desigualdade sobre bytes,
escrita à mão: **uma desigualdade não pode discordar de si mesma.**

E o teste exige que a biblioteca **discorde**. Se um dia ela passar a remover o
`0x01`, esta tabela deixa de valer e a suíte falha — em vez de ficar verde
porque ninguém conferiu.

### E uma armadilha que é só do Swift

`Character` em Swift é um *extended grapheme cluster* — não um byte, não um
*code unit*. Num formato de **largura fixa em bytes**, cortar por índice de
caractere é simplesmente outro formato. `--grafema` mede:

| a mesma string `"e" + U+0301` | conta |
|---|---|
| `s.count` (Characters/graphemes) | **1** |
| `s.unicodeScalars.count` | 2 |
| `s.utf16.count` | 2 |
| `s.utf8.count` | **3** |

Quatro perguntas, quatro números. "O campo tem 10 de largura" vira três
respostas diferentes: **Java** corta por *code unit* UTF-16, **C** por byte,
**Swift** por grapheme.

Por isso o `leLog()` trabalha em `[UInt8]` e nunca indexa `String` por
`Character`. Não é preferência: é o único dos quatro tipos de contagem que casa
com o spec.

## O que este projeto NÃO afirma

Que algum APK foi gerado, que algum IPA foi assinado, que alguma tela foi
renderizada. **Nada aqui vai para um aparelho.**

Não há SDK do Android nem Xcode nesta máquina. A tabela de LOC, *startup* e
tamanho de binário que o plano promete depende de um build real — ela entra
quando houver build real, e até lá a linha do roadmap está marcada como **não
cumprida**, não como feita.

## A pergunta que decide se o app presta

> Dois aparelhos que editaram offline e sincronizaram em **ordens diferentes**
> chegam ao **mesmo estado**?

Se a resposta for "quase sempre", o app perde dados em silêncio — o pior
defeito possível num diário, porque ninguém percebe até precisar do histórico.

A especificação completa (registro, regra de junção, casos de borda) está em
[`SINCRONIZACAO.md`](SINCRONIZACAO.md).

## Os três níveis de verificação, que não se misturam

| nível | o que mostra |
|---|---|
| **a resposta certa** | a saída bate com `esperado/`, **derivado do spec à mão** |
| **as propriedades** | independência de ordem sobre **todas as `n!` permutações**, e idempotência |
| **a concordância** | Java, Kotlin, Objective-C, Swift e **Dart** — **as cinco** saem **iguais byte a byte** nos 8 cenários |
| **a detecção** | o verificador **reprova** uma implementação com defeito |

O terceiro não é zelo: sem ele, os dois primeiros são compatíveis com um
verificador que aprova qualquer coisa.

```
ok    8 cenarios: 20 permutacoes, todas com o MESMO estado
ok    idempotente: repetir replica nao muda nada
ok    8/8 batem com o esperado derivado do SINCRONIZACAO.md
ok    a defeituosa e REPROVADA em 4 verificacao(oes)
      FALHA  c02: a ordem MUDOU o resultado
      FALHA  c06: a ordem MUDOU o resultado
```

`c02` e `c06` são exatamente os cenários com **empate de relógio de Lamport**
— onde a regra de desempate existe para decidir. A implementação defeituosa
tem uma única armadilha, a ausência desse desempate, e o efeito é o resultado
**mudar conforme qual réplica foi lida primeiro**.

## Dois defeitos achados derivando o esperado à mão

`esperado/` **não** vem da saída de nenhuma implementação. Gerar o esperado
rodando o programa mediria concordância do programa consigo mesmo: um defeito
entraria no esperado junto com a saída, e a suíte ficaria verde para sempre
sobre a resposta errada.

Isso não é hipótese — o exercício achou dois defeitos de uma vez:

**1. A regra da lápide estava implementada errada.** O `SINCRONIZACAO.md` diz
que `APAGAR` vence qualquer `ALTER` de relógio **menor ou igual**. O Java
comparava com a precedência completa — relógio *e* aparelho — e no cenário
`c03`, com os dois no relógio 4, `B002` vencia a lápide de `A001`. O programa
devolvia a edição; a regra manda devolver `APAGADO`.

**2. O gerador tinha um `seq` repetido.** O aparelho `C003` do `c06` tinha
dois eventos com `seq=1`, e a deduplicação por `(aparelho, seq)` descartava um
deles **em silêncio**. O cenário existia para exercitar associatividade com
três réplicas e exercitava menos do que o nome dizia. O gerador agora **recusa**
`seq` repetido, com a mensagem dizendo o que aconteceria.

Nenhum dos dois apareceria comparando o programa com ele mesmo.

## E uma promessa que eu escrevi e não dava para cumprir

A tabela de propriedades do `SINCRONIZACAO.md` tinha três linhas, e a do meio
prometia **associatividade**:

```
junta(junta(A,B),C) == junta(A,junta(B,C))
```

Essa expressão **não é bem-tipada** neste desenho. A junção recebe *logs* e
devolve um *estado*, e o estado não é um log — não tem `seq`, não tem `acao`,
e perdeu os eventos vencidos. `junta(A,B)` não pode entrar numa segunda
junção.

Escrevi a linha antes de existir implementação, e ela soava certa. Para uma
junção **n-ária** a pergunta correta é a independência de ordem, que cobre o
que a associatividade cobriria: se toda permutação dá o mesmo resultado,
nenhuma topologia de sincronização produz estado diferente.

> Uma propriedade que o documento promete e a suíte não verifica é um rótulo
> que nada confere — e esse é o defeito que este portfólio persegue em toda
> parte. A correção foi tirar a promessa, não fingir que o teste existia.

## Java, e por que ele é o começo

O plano dá a Java um papel específico: o **módulo legado**. É a realidade de
qualquer app Android com mais de cinco anos — a interface migrou para Kotlin e
Compose, e o núcleo de dados continua em Java porque funciona e ninguém quer
ser o responsável por reescrevê-lo.

[`java/Sincroniza.java`](java/Sincroniza.java) é esse núcleo: sem Android, sem
framework, compilável com um `javac` e nada mais — e com `-Xlint:all -Werror`,
porque um aviso num núcleo de dados é um defeito que ainda não aconteceu.

## Kotlin, e a divergência que só aparece comparando

[`kotlin/Sincroniza.kt`](kotlin/Sincroniza.kt) reimplementa o mesmo núcleo.
**Os 8 cenários saem iguais byte a byte** — essa é a forma deste portfólio
desde o [`p01-metal-vm`](https://github.com/Brunowdgaster/metal-vm), e num app
real a duplicação existe de verdade: o módulo legado em Java e o código novo
em Kotlin convivem, e *"os dois concordam?"* é a pergunta que ninguém faz até
perder dados.

Sondar as duas antes de escrever achou **uma divergência real**:

```
Java:   "abc".trim()  ->  "abc"        (3 chars)
Kotlin: "abc".trim()  ->  "abc"  (4 chars)
```

O `trim()` do Java remove todo caractere `≤ 0x20`, de controle inclusive. O do
Kotlin usa `Char.isWhitespace()`, que não considera `0x01` um espaço.

Com preenchimento de espaço comum os dois concordam. Bastaria **um byte de
controle** entrar num log — arquivo truncado, serialização malfeita, campo
copiado de outro sistema — para os dois portes devolverem estados diferentes,
**sem erro nenhum**.

A correção foi em três lugares, e nenhum deles é um comentário:

1. O `SINCRONIZACAO.md` passou a **fixar** que o preenchimento é qualquer byte
   `≤ 0x20`. Isso torna o `trim()` padrão do Kotlin *errado*, e não "uma
   interpretação diferente".
2. O porte escreve o predicado do Java à mão: `trim { it <= ' ' }`.
3. O cenário **`c08`** tem um byte `0x01` num campo, e a suíte compila uma
   variante com o `trim()` padrão que **tem de divergir**:

```
ok    o trim padrao do Kotlin diverge no c08, como a nota afirma
      < T0000008|carga|55|2|A001
      > T0000008|carga|55^A|2|A001
```

### A primeira versão dessa prova não provava nada

Gerei a variante defeituosa com um `sed` trocando `.trimJava()` por `.trim()`
— e ele renomeou também **a própria função auxiliar**, de modo que as chamadas
continuavam indo para a semântica do Java, só que com outro nome. A defeituosa
**concordou**, e a leitura natural teria sido *"a divergência não existe"*.

> Uma mutação que não muta é pior que nenhuma: ela devolve um verde que
> parece informação. Só olhar o arquivo gerado — em vez de confiar no `sed` —
> mostrou a função `private fun String.trim()` que eu mesmo tinha criado.

### E uma restrição que o apt impõe

O `kotlinc` do apt é **1.3-SNAPSHOT**, de 2019. Não é a versão que alguém
usaria hoje; está aqui porque é a que o apt dá sem cadastro, que é a regra
deste portfólio. A restrição é concreta: **`maxWithOrNull` não existe** (entrou
no 1.4) e o compilador para com `unresolved reference`. O porte é escrito em
Kotlin 1.3.

## Objective-C, e um compilador preso em 2006

[`objc/sincroniza.m`](objc/sincroniza.m) é o par do Java: o **iOS legado**, o
módulo que ninguém reescreve porque funciona. Também sai idêntico nos 8
cenários.

Não há Xcode nem Clang da Apple aqui, e não haverá — o portfólio só usa o que
é gratuito e sem cadastro. O que sobra é **GCC 15.2.0 + GNUstep 1.31.1**, e a
diferença para o Objective-C de hoje não é de versão, é **de era**. Medida,
recurso a recurso, com um programa mínimo por linha:

| recurso | aceita? | de onde vem |
|---|---|---|
| `@"literal"`, `@selector`, `@try` | **sim** | Objective-C clássico |
| `for (id x in colecao)` | **sim** | ObjC 2.0, 2006 |
| `propriedade.ponto` | **sim** | ObjC 2.0, 2006 |
| `@[]`, `@{}`, `@(42)` | **não** | literais do Clang, 2012 |
| `colecao[0]` | **não** | subscript do Clang, 2012 |
| `@autoreleasepool` | **não** | — |
| blocos `^{ }` | **não** | — |

A linha divisória é limpa: o GCC implementou as adições de **2006** e nunca os
literais nem os blocos que a Apple introduziu no Clang em **2012**. Quem
aprendeu Objective-C depois disso escreve quase tudo do lado "não".

Por isso o porte usa `NSAutoreleasePool` explícito, `arrayWithObjects:`
terminado em `nil` e `objectAtIndex:` no lugar de `[0]`. E até o `for (int i
= 0; ...)` falha — o modo C padrão desse driver é anterior ao C99.

> Ter **medido** a matriz antes de escrever evitou descobrir cada limite por
> tentativa e erro. A primeira sonda morreu em `@autoreleasepool`, e o próprio
> GCC sugeriu a saída: *"did you mean `NSAutoreleasePool`?"*.

Sem blocos, o comparador de precedência **tem** de ser um método do objeto —
não existe comparador anônimo para passar adiante, como o
`compareBy{}.thenBy{}` do Kotlin ou o `Comparator.comparingLong()` do Java.

E há um ganho acidental: `NSMutableDictionary` não tem ordem de inserção, e em
vez de fingir que tem, o porte itera sobre as **chaves ordenadas**. O
resultado deixa de depender de ordem nenhuma — que é exatamente a propriedade
que a suíte verifica sobre todas as permutações.

Faltam **Swift** (sem toolchain gratuito nesta máquina) e **Dart** (que já
conta no [`p04`](https://github.com/Brunowdgaster/realtime-board)).

## Rodar

```bash
sudo apt-get install -y default-jdk kotlin gobjc libgnustep-base-dev
./verifica.sh                 # pula o que faltar
P08_EXIGE=1 ./verifica.sh     # pular passa a FALHAR (é o que a CI usa)
```

## Estrutura

```
SINCRONIZACAO.md              a especificação: registro, regra, casos de borda
dados/gera.py                 o corpus, determinístico, com os 7 casos de borda
esperado/*.txt                a saída esperada, DERIVADA DO SPEC à mão
esperado/LEIA.md              por que ela não vem do programa
java/Sincroniza.java          o núcleo (o "módulo legado" do plano)
java/SincronizaDefeituosa.java  a mesma junção com UMA armadilha, de propósito
kotlin/Sincroniza.kt          o mesmo núcleo em Kotlin 1.3 — saída idêntica
kotlin/SincronizaDefeituosaTrim.kt  o porte com o `trim()` padrão, que DIVERGE
python/propriedades.py        as n! permutações e a idempotência
verifica.sh                   roda tudo; P08_EXIGE torna "pulado" em "falhou"
objc/sincroniza.m             o mesmo núcleo em Objective-C de 2006
```

## Licença

MIT — ver [LICENSE](LICENSE).
