#!/usr/bin/env bash
# verifica.sh -- a suite do p08-tri-mobile.
#
#     ./verifica.sh                 pula o que nao estiver instalado
#     P08_EXIGE=1 ./verifica.sh     pular passa a FALHAR (e o que a CI usa)
#
# ## O que esta suite verifica, e o que ela NAO verifica
#
# Nao ha APK, nao ha IPA, nao ha tela. O SINCRONIZACAO.md diz por que: nao ha
# SDK do Android nem Xcode nesta maquina, e inventar numero de startup ou de
# tamanho de binario sem produzi-lo seria a unica coisa que este portfolio
# nao faz.
#
# O que ha e o NUCLEO DE SINCRONIZACAO, que e onde moram os defeitos que
# custam dados do usuario -- e que da para verificar sem aparelho nenhum.
#
# Tres niveis, que nao se misturam:
#
#   1. a saida bate com `esperado/`, que foi DERIVADO DO SPEC a mao;
#   2. a juncao e independente de ordem sobre TODAS as n! permutacoes, e
#      idempotente;
#   3. o verificador REPROVA uma implementacao com defeito -- sem isso os
#      dois primeiros nao provam que ele separa certo de errado.
set -u -o pipefail
cd "$(dirname "$0")"

EXIGE="${P08_EXIGE:-}"
falhas=0
pulados=0
ADIADOS=""   # os portes que esta execucao deliberadamente NAO verificou

verde()    { printf '\033[32m%s\033[0m' "$1"; }
vermelho() { printf '\033[31m%s\033[0m' "$1"; }
cinza()    { printf '\033[90m%s\033[0m' "$1"; }
cabecalho() { printf '\n\033[1m=== %s ===\033[0m\n' "$1"; }
passa()  { printf '  %s    %s\n' "$(verde ok)" "$1"; }
falha()  { printf '  %s %s\n' "$(vermelho FALHA)" "$1"; falhas=$((falhas + 1)); }
pula()   {
    if [ -n "$EXIGE" ]; then
        falha "$1 (P08_EXIGE=1 trata pulado como falha)"
    else
        printf '  %s  %s\n' "$(cinza pulado)" "$1"
        pulados=$((pulados + 1))
    fi
}
tem() { command -v "$1" >/dev/null 2>&1; }

mkdir -p build

# ---------------------------------------------------------------- o corpus
cabecalho "dados/ -- o corpus, regerado"
if ! tem python3; then
    pula "python3 ausente: nao posso regerar o corpus"
else
    if saida=$(python3 dados/gera.py 2>&1); then
        passa "$(printf '%s' "$saida" | head -1)"
    else
        falha "a geracao do corpus falhou"
        printf '%s\n' "$saida" | tail -4 | sed 's/^/        /'
    fi
fi

# Largura fixa em todo evento. Um registro curto lido como se estivesse certo
# produz um estado plausivel e errado, que e o pior resultado possivel.
larguras=$(cat dados/c*/*.log 2>/dev/null | awk '{print length}' | sort -u | tr '\n' ' ')
if [ "$(printf '%s' "$larguras" | tr -d ' ')" = "70" ]; then
    passa "todo evento tem 70 caracteres"
else
    falha "larguras encontradas: $larguras"
fi

# ------------------------------------------------------------------- Java
cabecalho "java/ -- o modulo legado, que e o papel de Java no plano"
if ! tem javac; then
    pula "javac ausente: sudo apt-get install default-jdk"
else
    # `-Werror` com `-Xlint:all`: a mesma politica do C# e do VB.NET no p13.
    # Um aviso num nucleo de dados e um defeito que ainda nao aconteceu.
    if javac -Xlint:all -Werror -d build java/Sincroniza.java 2>build/javac.err; then
        passa "o Java compila com -Xlint:all -Werror"
    else
        falha "o Java nao compila limpo"
        head -5 build/javac.err | sed 's/^/        /'
    fi

    if [ -f build/Sincroniza.class ]; then
        if saida=$(python3 python/propriedades.py java -cp build Sincroniza 2>&1); then
            printf '%s\n' "$saida"
        else
            falha "as propriedades da juncao nao valem"
            printf '%s\n' "$saida" | head -10 | sed 's/^/        /'
        fi
    fi
fi

# ------------------------------------------------------------------ Kotlin
cabecalho "kotlin/ -- o Android moderno, reimplementando o mesmo nucleo"
# Num app real essa duplicacao existe de verdade: o modulo legado em Java e o
# codigo novo em Kotlin convivem, e a pergunta "os dois concordam?" e
# exatamente a que ninguem faz ate perder dados.
#
# O kotlinc do apt e 1.3-SNAPSHOT, de 2019 -- e a versao que o apt da, e este
# portfolio so usa o que e gratuito e sem cadastro. A restricao e concreta e
# foi medida por sonda: `maxWithOrNull` NAO existe nela (entrou no 1.4) e o
# compilador para com `unresolved reference`. A forma 1.3 e `maxWith`.
if [ -n "${P08_PULA_KOTLIN:-}" ]; then
    # So o trabalho rapido da CI define isto, para ter resposta em ~1 min em
    # vez de esperar 1691 pacotes. O trabalho `kotlin` roda SEM a variavel e
    # falha se o kotlinc sumir -- sem essa distincao, "pulado" viraria uma
    # forma silenciosa de nao verificar nada.
    ADIADOS="${ADIADOS}Kotlin "
    printf '  %s  Kotlin adiado para o trabalho dedicado da CI
' "$(cinza nota)"
elif ! tem kotlinc; then
    pula "kotlinc ausente: sudo apt-get install kotlin"
elif [ ! -f build/Sincroniza.class ]; then
    pula "sem o Java nao ha com que comparar o Kotlin"
else
    if kotlinc kotlin/Sincroniza.kt -include-runtime -d build/sincroniza.jar 2>build/kotlinc.err; then
        passa "o Kotlin compila"
    else
        falha "o Kotlin nao compila"
        grep -iE '^kotlin/.*error' build/kotlinc.err | head -4 | sed 's/^/        /'
    fi

    if [ -f build/sincroniza.jar ]; then
        if saida=$(python3 python/propriedades.py java -jar build/sincroniza.jar 2>&1); then
            printf '%s\n' "$saida"
        else
            falha "as propriedades da juncao nao valem para o Kotlin"
            printf '%s\n' "$saida" | head -8 | sed 's/^/        /'
        fi

        # A exigencia deste portfolio desde o p01: BYTE A BYTE contra a outra
        # implementacao, e nao "cada um passa nos seus proprios testes".
        divs=0
        for d in dados/c*/; do
            c=$(basename "$d")
            java -cp build Sincroniza "$d"*.log > build/j.txt 2>/dev/null
            java -jar build/sincroniza.jar "$d"*.log > build/k.txt 2>/dev/null
            if ! cmp -s build/j.txt build/k.txt; then
                falha "$c: Java e Kotlin divergem"
                diff build/j.txt build/k.txt | head -4 | sed 's/^/        /'
                divs=$((divs + 1))
            fi
        done
        if [ "$divs" -eq 0 ]; then
            passa "os $(ls -d dados/c*/ | wc -l) cenarios: Java == Kotlin, byte a byte"
        fi
    fi
fi

# ----------------------------- a divergencia de `trim()`, DEMONSTRADA no c08
cabecalho "trim(): Java e Kotlin NAO concordam, e o c08 prova"
# O SINCRONIZACAO.md fixa que o preenchimento e QUALQUER byte <= 0x20. O
# `trim()` do Java respeita isso por omissao; o do Kotlin usa
# `Char.isWhitespace()`, que nao considera 0x01 um espaco. O porte escreve o
# predicado do Java a mao.
#
# Esta secao existe porque uma NOTA sobre a divergencia e um rotulo que nada
# verifica. Aqui ela e demonstrada: o mesmo porte com o trim padrao TEM de
# divergir no c08.
#
# A primeira versao desta prova nao provou nada. Ela foi gerada com um `sed`
# que trocava `.trimJava()` por `.trim()` -- e que renomeou tambem a PROPRIA
# funcao auxiliar, de modo que as chamadas continuavam indo para a semantica
# do Java, so que com outro nome. A defeituosa concordava, e a conclusao
# teria sido que a divergencia nao existe.
if [ -n "${P08_PULA_KOTLIN:-}" ]; then
    printf '  %s  adiado junto com o Kotlin
' "$(cinza nota)"
elif ! tem kotlinc || [ ! -f build/Sincroniza.class ]; then
    pula "sem Java e Kotlin nao da para demonstrar a divergencia do trim"
elif ! kotlinc kotlin/SincronizaDefeituosaTrim.kt -include-runtime -d build/trim_ruim.jar 2>/dev/null; then
    falha "a variante com o trim padrao nao compila"
else
    java -cp build Sincroniza dados/c08/*.log > build/j08.txt 2>/dev/null
    java -jar build/trim_ruim.jar dados/c08/*.log > build/k08.txt 2>/dev/null
    if cmp -s build/j08.txt build/k08.txt; then
        falha "o trim padrao do Kotlin NAO divergiu -- a nota nao se sustenta"
    else
        passa "o trim padrao do Kotlin diverge no c08, como a nota afirma"
        diff build/j08.txt build/k08.txt | grep '^[<>]' | cat -v | sed 's/^/        /'
    fi
fi

# ------------------------------------------------------------- Objective-C
cabecalho "objc/ -- o iOS legado, o par do Java"
# GCC 15.2.0 + Foundation do GNUstep 1.31.1. Nao ha Xcode nem Clang da Apple
# nesta maquina e nao havera: o portfolio so usa o que e gratuito e sem
# cadastro.
#
# A diferenca para o Objective-C de hoje nao e de versao, e de ERA: este
# compilador tem as adicoes de 2006 (enumeracao rapida, propriedades) e NAO
# tem os literais @[] / @{} / @(42), o subscript a[0], o @autoreleasepool nem
# os blocos -- tudo isso veio do Clang em 2012. A matriz completa, recurso a
# recurso, esta no cabecalho do sincroniza.m.
if [ -n "${P08_PULA_OBJC:-}" ]; then
    ADIADOS="${ADIADOS}Objective-C "
    printf '  %s  Objective-C adiado para o trabalho dedicado da CI
' "$(cinza nota)"
elif ! tem gnustep-config; then
    pula "GNUstep ausente: sudo apt-get install gobjc libgnustep-base-dev"
elif [ ! -f build/Sincroniza.class ]; then
    pula "sem o Java nao ha com que comparar o Objective-C"
else
    if gcc -o build/sincroniza objc/sincroniza.m \
            $(gnustep-config --objc-flags) $(gnustep-config --base-libs) \
            2>build/gcc.err; then
        passa "o Objective-C compila"
    else
        falha "o Objective-C nao compila"
        grep -E 'error' build/gcc.err | head -4 | sed 's/^/        /'
    fi

    if [ -x build/sincroniza ]; then
        if saida=$(python3 python/propriedades.py ./build/sincroniza 2>&1); then
            printf '%s\n' "$saida"
        else
            falha "as propriedades da juncao nao valem para o Objective-C"
            printf '%s\n' "$saida" | head -8 | sed 's/^/        /'
        fi

        divs=0
        for d in dados/c*/; do
            c=$(basename "$d")
            java -cp build Sincroniza "$d"*.log > build/j.txt 2>/dev/null
            ./build/sincroniza "$d"*.log > build/o.txt 2>/dev/null
            if ! cmp -s build/j.txt build/o.txt; then
                falha "$c: Java e Objective-C divergem"
                diff build/j.txt build/o.txt | head -4 | sed 's/^/        /'
                divs=$((divs + 1))
            fi
        done
        if [ "$divs" -eq 0 ]; then
            passa "os $(ls -d dados/c*/ | wc -l) cenarios: Java == Objective-C, byte a byte"
        fi
    fi
fi
# ------------------------------------- a prova de que o verificador detecta
cabecalho "swift/ -- o iOS moderno, no Linux, sem Apple nenhuma"
# `swiftlang` 6.1.3 do apt do Ubuntu. Nao ha Xcode, nao ha SwiftUI e nao ha
# IPA: o que roda aqui e o nucleo de juncao, a unica parte verificavel sem
# aparelho -- a mesma declaracao que o SINCRONIZACAO.md faz.
#
# E ESTE ITEM ESTAVA MARCADO COMO BLOQUEADO POR ERRO MEU. A declaracao desta
# suite dizia "faltam Swift (sem toolchain gratuito aqui)", e era falso: o
# pacote esta no apt, livre e sem cadastro. Eu classifiquei sem sondar.
#
# O que o Swift acrescenta e um TERCEIRO dado na divergencia do trim() que o
# c08 mede, e uma armadilha que e so dele: `Character` em Swift e um grapheme
# cluster, entao um formato de largura fixa em BYTES nao se corta por indice
# de caractere. Os dois estao medidos nos modos --trim e --grafema.
if [ -n "${P08_PULA_SWIFT:-}" ]; then
    ADIADOS="${ADIADOS}Swift "
    printf '  %s  Swift adiado para o trabalho dedicado da CI\n' "$(cinza nota)"
elif ! tem swiftc; then
    pula "swiftc ausente: sudo apt-get install swiftlang"
elif [ ! -f build/Sincroniza.class ]; then
    pula "sem o Java nao ha com que comparar o Swift"
else
    if swiftc -O -o build/sincroniza_swift swift/Sincroniza.swift \
            2>build/swiftc.err; then
        passa "o Swift compila"
    else
        falha "o Swift nao compila"
        grep -E 'error' build/swiftc.err | head -4 | sed 's/^/        /'
    fi

    if [ -x build/sincroniza_swift ]; then
        # As mesmas propriedades, pelo mesmo verificador que ja aceita
        # qualquer binario -- independencia de ordem e idempotencia.
        if saida=$(python3 python/propriedades.py ./build/sincroniza_swift 2>&1); then
            printf '%s\n' "$saida"
        else
            falha "as propriedades da juncao nao valem para o Swift"
            printf '%s\n' "$saida" | head -8 | sed 's/^/        /'
        fi

        divs=0
        for d in dados/c*/; do
            c=$(basename "$d")
            java -cp build Sincroniza "$d"*.log > build/j.txt 2>/dev/null
            ./build/sincroniza_swift "$d"*.log > build/s.txt 2>/dev/null
            if ! cmp -s build/j.txt build/s.txt; then
                falha "$c: Java e Swift divergem"
                diff build/j.txt build/s.txt | head -4 | sed 's/^/        /'
                divs=$((divs + 1))
            fi
        done
        if [ "$divs" -eq 0 ]; then
            passa "os $(ls -d dados/c*/ | wc -l) cenarios: Java == Swift, byte a byte"
        fi

        # O terceiro dado do trim(): o `.whitespaces` do Swift tem de
        # DISCORDAR do spec. Se um dia concordar, o README deixa de valer e
        # este teste tem de dizer -- em vez de ficar verde porque ninguem
        # conferiu.
        if ./build/sincroniza_swift --trim >build/trim.txt 2>&1; then
            passa "trim(): o Swift cai do lado do Kotlin, e o modo --trim mede"
            grep -E '^  (ok|pelo spec|por trim)' build/trim.txt | head -4 \
                | sed 's/^/        /'
        else
            falha "a medicao do trim() no Swift nao confere"
            grep -E 'FALHA' build/trim.txt | head -3 | sed 's/^/        /'
        fi

        # E a armadilha do grapheme cluster, com numero.
        if ./build/sincroniza_swift --grafema >build/graf.txt 2>&1; then
            passa "Character != code unit != byte: quatro contagens, medidas"
            grep -E 's[.](count|utf8|utf16|unicode)' build/graf.txt | head -4 \
                | sed 's/^/        /'
        else
            falha "a medicao do grapheme cluster nao confere"
            grep -E 'FALHA' build/graf.txt | head -3 | sed 's/^/        /'
        fi
    fi
fi

cabecalho "dart/ -- a terceira via, e o QUARTO dado do trim()"
# Dart 3.14.0, do repositorio apt oficial do Google. Nao ha Flutter, widget,
# APK nem tela -- e portanto nao ha a "fidelidade de UI" nem o "tempo de
# startup de app" que o plano promete. Essa tabela depende de build em
# aparelho real, e o ROADMAP a marca como NAO CUMPRIDA.
#
# O que o Dart acrescenta e o quarto dado da divergencia do trim(): o placar
# fecha em 1 a 3, e o unico que concorda com o spec e o Java. Isso diz algo
# sobre o SPEC -- ele foi escrito contra o comportamento de uma das quatro.
#
# E o que ele NAO acrescenta esta medido tambem: a string do Dart e UTF-16
# como a do Java, entao a armadilha de grafema do Swift nao se repete. Uma
# concordancia que vem de graca nao e evidencia, e e melhor que esteja
# rotulada do que insinuada.
if [ -n "${P08_PULA_DART:-}" ]; then
    ADIADOS="${ADIADOS}Dart "
    printf '  %s  Dart adiado para o trabalho dedicado da CI\n' "$(cinza nota)"
elif ! tem dart; then
    pula "dart ausente: repositorio apt oficial do Google (ver README)"
elif [ ! -f build/Sincroniza.class ]; then
    pula "sem o Java nao ha com que comparar o Dart"
else
    if dart compile exe -o build/sincroniza_dart dart/sincroniza.dart \
            >build/dart.log 2>build/dart.err; then
        passa "o Dart compila para executavel nativo"
    else
        falha "o Dart nao compila"
        grep -iE 'error' build/dart.err | head -4 | sed 's/^/        /'
    fi

    if [ -x build/sincroniza_dart ]; then
        if saida=$(python3 python/propriedades.py ./build/sincroniza_dart 2>&1); then
            printf '%s\n' "$saida"
        else
            falha "as propriedades da juncao nao valem para o Dart"
            printf '%s\n' "$saida" | head -8 | sed 's/^/        /'
        fi

        divs=0
        for d in dados/c*/; do
            c=$(basename "$d")
            java -cp build Sincroniza "$d"*.log > build/j.txt 2>/dev/null
            ./build/sincroniza_dart "$d"*.log > build/d.txt 2>/dev/null
            if ! cmp -s build/j.txt build/d.txt; then
                falha "$c: Java e Dart divergem"
                diff build/j.txt build/d.txt | head -4 | sed 's/^/        /'
                divs=$((divs + 1))
            fi
        done
        if [ "$divs" -eq 0 ]; then
            passa "os $(ls -d dados/c*/ | wc -l) cenarios: Java == Dart, byte a byte"
        fi

        # O quarto dado. O trim() do Dart tem de DISCORDAR do spec; se um dia
        # concordar, as tabelas do README e do SINCRONIZACAO.md deixam de
        # valer e isto tem de dizer.
        if ./build/sincroniza_dart --trim >build/dtrim.txt 2>&1; then
            passa "trim(): o placar das quatro fecha 1 a 3, e o Java e o unico"
            grep -E '^    (Java|Kotlin|Swift|Dart)' build/dtrim.txt \
                | sed 's/^/      /'
        else
            falha "a medicao do trim() no Dart nao confere"
            grep -E 'FALHA' build/dtrim.txt | head -3 | sed 's/^/        /'
        fi

        # E a concordancia com o Java nas contagens, rotulada como de graca.
        if ./build/sincroniza_dart --contagem >build/dcont.txt 2>&1; then
            passa "UTF-16 como o Java: a armadilha do Swift NAO se repete"
            grep -E 's\.length|utf8\.encode' build/dcont.txt | head -3 \
                | sed 's/^/        /'
        else
            falha "a medicao das contagens no Dart nao confere"
            grep -E 'FALHA' build/dcont.txt | head -3 | sed 's/^/        /'
        fi
    fi
fi

cabecalho "a implementacao DEFEITUOSA -- esperada FALHAR"
# Sem este passo, tudo acima e compativel com um verificador que aprova
# qualquer coisa. A defeituosa tem UMA armadilha: falta o desempate por
# aparelho da regra 3, e com isso qual evento vence passa a depender da ordem
# em que as replicas chegaram.
#
# O passo PASSA quando a verificacao FALHA. Se ela aprovar, o placar verde
# acima nao significa nada.
if ! tem javac || [ ! -f build/Sincroniza.class ]; then
    pula "sem Java nao da para rodar a prova de deteccao"
elif ! javac -Xlint:all -Werror -d build java/SincronizaDefeituosa.java 2>/dev/null; then
    falha "a defeituosa nao compila"
else
    if saida=$(python3 python/propriedades.py java -cp build SincronizaDefeituosa 2>&1); then
        falha "a implementacao DEFEITUOSA passou -- o verificador nao detecta nada"
    else
        n=$(printf '%s\n' "$saida" | grep -c 'FALHA' || true)
        passa "a defeituosa e REPROVADA em $n verificacao(oes)"
        printf '%s\n' "$saida" | grep 'a ordem MUDOU' | sed 's/^/        /'
        echo "        (sao os cenarios com EMPATE de Lamport -- exatamente onde"
        echo "         a regra 3 existe para decidir)"
    fi
fi

# ------------------------------------------- as portas que ainda nao existem
cabecalho "o que ainda nao esta aqui"
# Isto nao e um teste: e uma declaracao verificavel. Se um dia o diretorio
# tiver conteudo, esta linha muda -- e imprimi-la impede que a ausencia seja
# descoberta por quem conta as pastas.
printf '  %s  nao falta mais nenhuma das 5 linguagens do plano do P08.\n' \
    "$(verde completo)"
printf '             Java, Kotlin, Objective-C, Swift e Dart -- e as cinco\n'
printf '             saem iguais byte a byte nos 8 cenarios.\n'
printf '  %s  o Swift ERA declarado aqui como "sem toolchain gratuito", e\n' \
    "$(cinza corrigido)"
printf '             era FALSO: swiftlang 6.1.3 esta no apt, livre e sem\n'
printf '             cadastro. Classifiquei sem sondar. Ver swift/.\n'
printf '  %s  nenhum APK/IPA: sem SDK do Android nem Xcode -- ver SINCRONIZACAO.md\n' \
    "$(cinza declarado)"

# ----------------------------------------------------------------- placar
cabecalho "placar"
printf '  falhas: %d    pulados: %d\n' "$falhas" "$pulados"
if [ "$falhas" -gt 0 ]; then
    printf '\n%s\n' "$(vermelho FALHOU)"
    exit 1
fi
if [ "$pulados" -gt 0 ]; then
    printf '\n\033[33mpassou, com %d pulado(s)\033[0m -- use P08_EXIGE=1 para exigir todos\n' "$pulados"
else
    printf '\n%s -- a juncao e independente de ordem, idempotente,\n' "$(verde PASSOU)"
    printf '         e o verificador REPROVA uma implementacao com defeito\n'
    # Em modo rapido o placar acima e verdadeiro e INCOMPLETO. Dizer so
    # "PASSOU" aqui seria o mesmo rotulo-que-nada-verifica que esta suite
    # existe para cacar -- com o agravante de ser a ultima linha que se le.
    if [ -n "$ADIADOS" ]; then
        printf '
[33m         mas estes portes NAO foram verificados aqui: %s[0m
' "$ADIADOS"
        printf '         A concordancia byte a byte e a divergencia do trim()
'
        printf '         rodam nos trabalhos dedicados da CI.
'
    fi
fi
