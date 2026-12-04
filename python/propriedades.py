#!/usr/bin/env python3
"""propriedades.py -- as propriedades da juncao, sobre TODAS as permutacoes.

    python3 python/propriedades.py java -cp build Sincroniza

O comando recebido e invocado com os arquivos de replica como argumentos
finais. Qualquer implementacao serve -- Java hoje, Kotlin e Objective-C
depois -- e por isso o comando e argumento e nao constante.

## O que e testado, e o que NAO e

Comparar a saida contra `esperado/` mostra que a implementacao da a resposta
certa nos sete cenarios. Nao mostra que ela e INDEPENDENTE DE ORDEM, que e a
propriedade que o usuario percebe: dois aparelhos que sincronizam em ordens
diferentes tem de chegar ao mesmo estado.

| propriedade          | como e testada                                  |
|----------------------|-------------------------------------------------|
| independencia de ordem | TODAS as n! permutacoes das replicas, nao uma amostra |
| idempotencia         | cada replica repetida, e todas repetidas        |

### Por que NAO ha um teste de associatividade

O SINCRONIZACAO.md prometia testar `junta(junta(A,B),C) == junta(A,junta(B,C))`
e isso NAO E TESTAVEL aqui -- nem e bem-tipado.

A juncao recebe LOGS e devolve um ESTADO. O estado nao e um log: ele nao tem
`seq`, nao tem `acao`, e perdeu os eventos vencidos. Entao `junta(A,B)` nao
pode ser passado a uma segunda juncao, e a expressao nao significa nada.

Para uma juncao N-ARIA a pergunta certa e a independencia de ordem, e ela
cobre o que a associatividade cobriria: se toda permutacao da o mesmo
resultado, nenhuma topologia de sincronizacao produz um estado diferente.

A linha errada estava no SINCRONIZACAO.md, escrita por mim antes de haver
implementacao. Foi corrigida la, e o motivo ficou aqui.
"""
from __future__ import annotations

import io
import itertools
import os
import subprocess
import sys


def roda(cmd: list[str], arquivos: list[str]) -> str:
    r = subprocess.run(cmd + arquivos, capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(
            f'{" ".join(cmd)} falhou ({r.returncode}) em '
            f'{[os.path.basename(a) for a in arquivos]}:\n{r.stderr[:400]}')
    return r.stdout


def main(argv: list[str]) -> int:
    if not argv:
        print('uso: propriedades.py COMANDO [ARG ...]', file=sys.stderr)
        return 2
    cmd = argv

    cenarios = sorted(d for d in os.listdir('dados')
                      if d.startswith('c') and os.path.isdir(os.path.join('dados', d)))
    if not cenarios:
        print('nenhum cenario em dados/ -- rode python3 dados/gera.py',
              file=sys.stderr)
        return 1

    falhas = 0
    total_perm = 0

    for c in cenarios:
        d = os.path.join('dados', c)
        replicas = sorted(os.path.join(d, f) for f in os.listdir(d)
                          if f.endswith('.log'))

        # 1. INDEPENDENCIA DE ORDEM, sobre todas as n! permutacoes.
        base = roda(cmd, replicas)
        n_perm = 0
        for p in itertools.permutations(replicas):
            n_perm += 1
            saida = roda(cmd, list(p))
            if saida != base:
                print(f'  FALHA  {c}: a ordem MUDOU o resultado')
                print(f'         ordem {[os.path.basename(x) for x in p]}')
                for a, b in zip(base.splitlines(), saida.splitlines()):
                    if a != b:
                        print(f'         esperado {a!r}')
                        print(f'         obtido   {b!r}')
                        break
                falhas += 1
                break
        total_perm += n_perm

        # 2. IDEMPOTENCIA: repetir replicas nao pode mudar nada.
        #
        # Duas formas, porque elas falham por motivos diferentes: repetir UMA
        # pega deduplicacao quebrada; repetir TODAS pega um acumulador que
        # soma em vez de escolher.
        for i in range(len(replicas)):
            dobrada = replicas[:i + 1] + [replicas[i]] + replicas[i + 1:]
            if roda(cmd, dobrada) != base:
                print(f'  FALHA  {c}: repetir {os.path.basename(replicas[i])} '
                      f'mudou o resultado')
                falhas += 1
                break
        if roda(cmd, replicas + replicas) != base:
            print(f'  FALHA  {c}: repetir TODAS as replicas mudou o resultado')
            falhas += 1

        # 3. A resposta certa, contra o esperado DERIVADO DO SPEC.
        esp = os.path.join('esperado', c + '.txt')
        if not os.path.exists(esp):
            print(f'  FALHA  {c}: nao ha esperado/{c}.txt')
            falhas += 1
            continue
        with io.open(esp, encoding='ascii', newline='') as fh:
            texto = fh.read()
        if texto != base:
            print(f'  FALHA  {c}: diverge do esperado derivado do spec')
            for a, b in zip(texto.splitlines(), base.splitlines()):
                if a != b:
                    print(f'         esperado {a!r}')
                    print(f'         obtido   {b!r}')
                    break
            falhas += 1

    if falhas == 0:
        print(f'  ok     {len(cenarios)} cenarios: {total_perm} permutacoes, '
              f'todas com o MESMO estado')
        print(f'  ok     idempotente: repetir replica nao muda nada')
        print(f'  ok     {len(cenarios)}/{len(cenarios)} batem com o esperado '
              f'derivado do SINCRONIZACAO.md')
    return 1 if falhas else 0


if __name__ == '__main__':
    raise SystemExit(main(sys.argv[1:]))
