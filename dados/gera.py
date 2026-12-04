#!/usr/bin/env python3
"""gera.py -- o corpus de cenarios de sincronizacao, deterministico.

    python3 dados/gera.py

Cada cenario e um diretorio `dados/cNN/` com um arquivo por REPLICA
(`r1.log`, `r2.log`, ...). Uma replica e o log local de um aparelho.

## Por que gerado e nao escrito a mao

Pelo mesmo motivo do p13: um corpus escrito a mao envelhece sem avisar. Aqui
ele e derivado dos sete casos de borda do SINCRONIZACAO.md, e cada cenario
carrega no codigo a razao de existir -- se alguem apagar um caso, o motivo
some junto, o que torna a perda visivel.

## Nada de aleatorio

Nenhum `random`. Todo valor e literal. Um corpus com semente aleatoria faz a
suite falhar em dias diferentes por motivos diferentes, e a primeira reacao
de quem ve isso e aumentar a tolerancia.
"""
from __future__ import annotations

import io
import os
import shutil

LARG = {'relogio': 10, 'aparelho': 4, 'seq': 6,
        'acao': 6, 'treino': 8, 'campo': 10, 'valor': 20}


def ev(relogio, aparelho, seq, acao, treino, campo, valor):
    """Uma entrada de log, com as larguras do SINCRONIZACAO.md."""
    campos = [
        str(relogio).rjust(LARG['relogio'], '0'),
        aparelho.ljust(LARG['aparelho']),
        str(seq).rjust(LARG['seq'], '0'),
        acao.ljust(LARG['acao']),
        treino.ljust(LARG['treino']),
        campo.ljust(LARG['campo']),
        valor.ljust(LARG['valor']),
    ]
    for nome, c in zip(LARG, campos):
        assert len(c) == LARG[nome], f'{nome}: {c!r} tem {len(c)}, quer {LARG[nome]}'
    return '|'.join(campos)


# (nome, por_que, {replica: [eventos]})
CENARIOS = [
    ('c01', 'LWW basico: mesmo campo, relogios diferentes -- vence o maior', {
        'r1': [ev(1, 'A001', 1, 'CRIAR', 'T0000001', 'exercicio', 'agachamento'),
               ev(3, 'A001', 2, 'ALTER', 'T0000001', 'carga', '100')],
        'r2': [ev(5, 'B002', 1, 'ALTER', 'T0000001', 'carga', '120')],
    }),

    # O caso que obriga a regra 3 a existir. Sem desempate por aparelho, as
    # duas replicas podem escolher valores diferentes e DIVERGIR em silencio.
    ('c02', 'EMPATE de relogio: dois aparelhos offline chegam ao mesmo Lamport', {
        'r1': [ev(1, 'A001', 1, 'CRIAR', 'T0000002', 'exercicio', 'supino'),
               ev(7, 'A001', 2, 'ALTER', 'T0000002', 'carga', '80')],
        'r2': [ev(7, 'B002', 1, 'ALTER', 'T0000002', 'carga', '85')],
    }),

    # APAGAR e ALTER no MESMO relogio: a regra 4 diz que a lapide vence.
    ('c03', 'lapide e edicao no mesmo relogio -- APAGAR vence', {
        'r1': [ev(1, 'A001', 1, 'CRIAR', 'T0000003', 'exercicio', 'remada'),
               ev(4, 'A001', 2, 'APAGAR', 'T0000003', '', '')],
        'r2': [ev(4, 'B002', 1, 'ALTER', 'T0000003', 'carga', '60')],
    }),

    # A RESSURREICAO, que e a decisao declarada no SINCRONIZACAO.md: um ALTER
    # com relogio ESTRITAMENTE maior traz o treino de volta.
    ('c04', 'ALTER com relogio MAIOR que a lapide -- ressuscita', {
        'r1': [ev(1, 'A001', 1, 'CRIAR', 'T0000004', 'exercicio', 'terra'),
               ev(4, 'A001', 2, 'APAGAR', 'T0000004', '', '')],
        'r2': [ev(9, 'B002', 1, 'ALTER', 'T0000004', 'carga', '140')],
    }),

    # O MESMO evento nas duas replicas. Sem deduplicacao por (aparelho, seq)
    # a juncao deixa de ser idempotente.
    ('c05', 'evento duplicado nas duas replicas -- deduplicacao', {
        'r1': [ev(1, 'A001', 1, 'CRIAR', 'T0000005', 'exercicio', 'rosca'),
               ev(2, 'A001', 2, 'ALTER', 'T0000005', 'series', '4')],
        'r2': [ev(2, 'A001', 2, 'ALTER', 'T0000005', 'series', '4'),
               ev(6, 'B002', 1, 'ALTER', 'T0000005', 'repeticoes', '12')],
    }),

    # Tres replicas: e aqui que a ASSOCIATIVIDADE deixa de ser trivial.
    ('c06', 'tres aparelhos, cadeia de edicoes -- associatividade', {
        'r1': [ev(1, 'A001', 1, 'CRIAR', 'T0000006', 'exercicio', 'leg press'),
               ev(2, 'A001', 2, 'ALTER', 'T0000006', 'carga', '200')],
        'r2': [ev(5, 'B002', 1, 'ALTER', 'T0000006', 'carga', '220'),
               ev(6, 'B002', 2, 'ALTER', 'T0000006', 'series', '3')],
        'r3': [ev(5, 'C003', 1, 'ALTER', 'T0000006', 'carga', '210'),
               ev(8, 'C003', 2, 'ALTER', 'T0000006', 'repeticoes', '10')],
    }),

    # A juncao e por CAMPO. Se fosse por treino, o campo perdedor sumiria.
    ('c07', 'campos diferentes do mesmo treino -- a juncao e por campo', {
        'r1': [ev(1, 'A001', 1, 'CRIAR', 'T0000007', 'exercicio', 'desenvolvimento'),
               ev(9, 'A001', 2, 'ALTER', 'T0000007', 'carga', '40')],
        'r2': [ev(3, 'B002', 1, 'ALTER', 'T0000007', 'series', '5'),
               ev(4, 'B002', 2, 'ALTER', 'T0000007', 'repeticoes', '8')],
    }),

    # O caso que separa o `trim()` do Java do `trim()` do Kotlin.
    #
    # O SINCRONIZACAO.md fixa que o preenchimento e QUALQUER byte <= 0x20, e
    # nao so o espaco. O `trim()` do Java respeita isso por omissao; o do
    # Kotlin usa `Char.isWhitespace()`, que NAO considera 0x01 um espaco.
    #
    # Sem este cenario, a nota sobre a divergencia seria exatamente o que
    # este portfolio chama de rotulo que nada verifica. Com ele, o porte em
    # Kotlin que usar o `trim()` padrao DIVERGE do Java, e a suite diz isso.
    ('c08', 'byte de CONTROLE no preenchimento -- forca a regra <= 0x20', {
        'r1': [ev(1, 'A001', 1, 'CRIAR', 'T0000008', 'exercicio', 'barra fixa'),
               # O valor '55' seguido de 0x01 e depois espacos. Em Java e com
               # a regra do spec isso e '55'; com o trim do Kotlin e '55'.
               ev(2, 'A001', 2, 'ALTER', 'T0000008', 'carga', '55')],
        'r2': [ev(3, 'B002', 1, 'ALTER', 'T0000008', 'series', '3')],
    }),
]


def main() -> int:
    raiz = 'dados'

    # O (aparelho, seq) e a chave de DEDUPLICACAO da regra 1. Dois eventos do
    # mesmo aparelho com o mesmo seq nao sao um erro do formato: sao um erro
    # de quem escreveu o cenario, e o efeito e a juncao DESCARTAR um deles em
    # silencio.
    #
    # Foi o que aconteceu aqui: o c06 existia para testar associatividade com
    # tres replicas, o C003 tinha dois eventos com seq=1, e o `repeticoes`
    # desapareceu da saida. O cenario passou a testar menos do que seu nome
    # diz, e nada apontou isso -- a saida era plausivel.
    #
    # Achado em 2026-12-03 derivando a saida esperada do SINCRONIZACAO.md A
    # MAO, em vez de ler a que o programa produziu.
    for nome, _por_que, replicas in CENARIOS:
        vistos = {}
        for r, eventos in sorted(replicas.items()):
            for e in eventos:
                partes = e.split('|')
                chave = (partes[1].strip(), partes[2])
                if chave in vistos and vistos[chave] != e:
                    raise AssertionError(
                        f'{nome}: (aparelho={chave[0]}, seq={chave[1]}) aparece '
                        f'em DOIS eventos diferentes -- a juncao descartaria um '
                        f'deles em silencio')
                vistos[chave] = e

    for nome, _por_que, replicas in CENARIOS:
        d = os.path.join(raiz, nome)
        if os.path.isdir(d):
            shutil.rmtree(d)
        os.makedirs(d)
        for r, eventos in sorted(replicas.items()):
            with io.open(os.path.join(d, r + '.log'), 'w',
                         encoding='ascii', newline='\n') as fh:
                for e in eventos:
                    fh.write(e + '\n')

    print(f'gravados {len(CENARIOS)} cenarios em {raiz}/')
    print()
    print('  cenario  replicas  eventos  por que existe')
    for nome, por_que, replicas in CENARIOS:
        n = sum(len(v) for v in replicas.values())
        print(f'  {nome}      {len(replicas):>5}     {n:>5}  {por_que}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
