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

# ------------------------------------- a prova de que o verificador detecta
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
for alvo in kotlin objc; do
    if [ -n "$(ls -A "$alvo" 2>/dev/null)" ]; then
        printf '  %s  %s/ tem conteudo: pode entrar na comparacao\n' "$(cinza nota)" "$alvo"
    else
        printf '  %s  %s/ vazio -- ver o ROADMAP\n' "$(cinza declarado)" "$alvo"
    fi
done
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
fi
