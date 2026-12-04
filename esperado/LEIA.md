# De onde vêm estes arquivos

**Da leitura do [`SINCRONIZACAO.md`](../SINCRONIZACAO.md), à mão.** Não da
saída de nenhuma implementação.

A distinção é a razão de este diretório existir. Gerar o esperado rodando o
programa mediria **concordância do programa consigo mesmo**: qualquer defeito
entraria no esperado junto com a saída, e a suíte ficaria verde para sempre
sobre a resposta errada.

E isso não é hipótese. Derivar o `c03` à mão foi o que achou que a
implementação em Java estava errada: o `SINCRONIZACAO.md` diz que a lápide
vence qualquer `ALTER` de relógio **menor ou igual**, e o Java comparava com a
precedência completa — relógio *e* aparelho — de modo que `B002` vencia a
lápide de `A001` no mesmo relógio. O programa devolvia a edição; a regra manda
devolver `APAGADO`.

O mesmo exercício achou um segundo defeito, no gerador: o aparelho `C003` do
`c06` tinha dois eventos com `seq=1`, e a deduplicação descartava um deles em
silêncio. O cenário existia para testar associatividade com três réplicas e
testava menos do que o nome dizia.

> Nenhum dos dois apareceria comparando o programa com ele mesmo.
