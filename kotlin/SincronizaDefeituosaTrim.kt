// SincronizaDefeituosaTrim.kt -- a mesma juncao com o trim PADRAO do Kotlin.
//
// NAO e uma implementacao alternativa: e o alvo de um passo de deteccao da
// suite, como o `SincronizaDefeituosa.java` e o `alu_defeituosa.v` do
// p09-silicon.
//
// A UNICA diferenca para o `Sincroniza.kt` e trocar `.trimJava()` por
// `.trim()`. O SINCRONIZACAO.md fixa que o preenchimento e qualquer byte
// <= 0x20; o `trim()` do Kotlin usa `Char.isWhitespace()` e nao remove 0x01.
//
// O cenario c08 tem um byte 0x01 num campo. Com o trim padrao, o valor sai
// como `55` em vez de `55`, e o Kotlin DIVERGE do Java -- sem erro
// nenhum, que e o ponto.
//
// Este arquivo existe para que a nota sobre a divergencia seja VERIFICADA e
// nao confiada.
//
//     kotlinc kotlin/Sincroniza.kt -include-runtime -d build/sincroniza.jar
//     java -jar build/sincroniza.jar dados/c01/r1.log dados/c01/r2.log
//
// ## O papel de Kotlin no plano
//
// Kotlin e o Android moderno. No plano deste projeto ele e a interface e a
// camada nova; aqui ele reimplementa o NUCLEO que o Java ja tem, e a
// exigencia e a de sempre neste portfolio: saida IDENTICA, byte a byte.
//
// Isso nao e redundancia. Num app real essa duplicacao existe de verdade --
// o modulo legado em Java e o codigo novo em Kotlin convivem, e a pergunta
// "os dois concordam?" e exatamente a que ninguem faz ate perder dados.
//
// ## A versao: Kotlin 1.3, e isso e uma restricao de verdade
//
// O `kotlinc` do apt e `1.3-SNAPSHOT`, de 2019. Nao e a versao que alguem
// usaria hoje, e esta aqui porque e a que o apt da -- o portfolio inteiro
// so usa o que e gratuito e sem cadastro.
//
// A restricao e concreta e foi medida por sonda: `maxWithOrNull` NAO EXISTE
// nesta versao (entrou no 1.4) e o compilador para com
// `unresolved reference`. A forma 1.3 e `maxWith`. O mesmo vale para
// `minOrNull`, `firstOrNull` sobre sequencias e boa parte do que um exemplo
// de 2024 mostraria.
//
// ## A DIVERGENCIA que a sonda achou: `trim()` NAO e o mesmo nas duas
//
// Esta e a unica diferenca real de semantica entre as duas linguagens neste
// programa, e ela e silenciosa:
//
//     Java:   "abc\u0001".trim()  ->  "abc"    (3 chars)
//     Kotlin: "abc\u0001".trim()  ->  "abc\u0001" (4 chars)
//
// `String.trim()` do Java remove todo caractere com codigo <= ' ' (0x20),
// o que inclui os de controle. O `trim()` do Kotlin usa
// `Char.isWhitespace()`, que NAO considera 0x01 um espaco.
//
// Para o corpus atual os dois concordam, porque o preenchimento e espaco
// comum. Mas "concordam nos dados que temos" e exatamente o tipo de garantia
// que este projeto se recusa a aceitar: bastaria um byte de controle entrar
// num log -- de um arquivo truncado, de uma serializacao mal-feita, de um
// campo copiado de outro sistema -- para os dois portes passarem a devolver
// estados diferentes, sem erro nenhum.
//
// Por isso aqui o trim e EXPLICITO com o predicado do Java, e nao o padrao:
//
//     .trim { it <= ' ' }
//
// E a suite tem um caso que prova a diferenca, em vez de confiar nesta nota.

import java.io.File

/** Uma entrada de log. `data class` pelo mesmo motivo do `final` no Java:
 *  a juncao nao altera nada. */
private data class Evento(
    val relogio: Long,
    val aparelho: String,
    val seq: Long,
    val acao: String,
    val treino: String,
    val campo: String,
    val valor: String
) {
    /** A chave de deduplicacao da regra 1: (aparelho, seq). */
    val identidade: String get() = "$aparelho#$seq"
}

// A ORDEM TOTAL das regras 2 e 3.
//
// `compareBy{}.thenBy{}` existe no 1.3 e foi confirmado por sonda que ele
// escolhe `B002` sobre `A001` no empate de relogio -- o mesmo que o
// `Comparator.comparingLong().thenComparing()` do Java.
private val PRECEDENCIA: Comparator<Evento> =
    compareBy<Evento> { it.relogio }.thenBy { it.aparelho }

/**
 * A regra 4, e ela NAO e a PRECEDENCIA.
 *
 * O SINCRONIZACAO.md diz que a lapide vence qualquer ALTER de relogio MENOR
 * OU IGUAL. A comparacao e por relogio, sem o desempate por aparelho -- a
 * mesma decisao do `venceLapide` no Java, e pelo mesmo motivo.
 */
private fun venceLapide(edicao: Evento, lapide: Evento): Boolean =
    edicao.relogio > lapide.relogio


private fun analisa(linha: String, origem: String, n: Int): Evento {
    // O `split` do Kotlin ja mantem os campos vazios finais -- medido por
    // sonda: 8 campos. No Java isso exige o `-1` explicito, e sem ele o
    // evento APAGAR, que termina em dois campos vazios, perderia campos.
    val p = linha.split("|")
    require(p.size == 7) { "$origem:$n tem ${p.size} campos, esperava 7" }
    return Evento(
        p[0].trim().toLong(),
        p[1].trim(),
        p[2].trim().toLong(),
        p[3].trim(),
        p[4].trim(),
        p[5].trim(),
        p[6].trim()
    )
}

private fun le(caminho: String): List<Evento> =
    File(caminho).readLines()
        .withIndex()
        .filter { it.value.isNotEmpty() }
        .map { analisa(it.value, caminho, it.index + 1) }

/**
 * A juncao do SINCRONIZACAO.md.
 *
 * Recebe os eventos de TODAS as replicas juntos, como no Java: a funcao nao
 * sabe de onde cada evento veio, e por isso nao PODE depender da ordem em
 * que as replicas chegaram.
 */
private fun junta(entrada: List<Evento>): String {
    // Regra 1: deduplicacao por (aparelho, seq). `LinkedHashMap` para que a
    // ordem de insercao seja a mesma do Java -- ela nao deveria importar, e
    // e justamente por isso que manter as duas iguais torna uma divergencia
    // visivel se algum dia importar.
    val unicos = LinkedHashMap<String, Evento>()
    for (e in entrada) {
        if (!unicos.containsKey(e.identidade)) unicos[e.identidade] = e
    }

    val porCampo = sortedMapOf<String, java.util.TreeMap<String, Evento>>()
    val lapide = sortedMapOf<String, Evento>()
    val treinos = sortedSetOf<String>()

    for (e in unicos.values) {
        treinos.add(e.treino)
        if (e.acao == "APAGAR") {
            val atual = lapide[e.treino]
            if (atual == null || PRECEDENCIA.compare(e, atual) > 0) {
                lapide[e.treino] = e
            }
            continue
        }
        val campos = porCampo.getOrPut(e.treino) { java.util.TreeMap() }
        val atual = campos[e.campo]
        // Regras 2 e 3, numa comparacao so.
        if (atual == null || PRECEDENCIA.compare(e, atual) > 0) {
            campos[e.campo] = e
        }
    }

    val sb = StringBuilder()
    for (treino in treinos) {
        val morte = lapide[treino]
        var campos: java.util.SortedMap<String, Evento> =
            porCampo[treino] ?: java.util.TreeMap()

        if (morte != null) {
            val ressuscitado = campos.values.any { venceLapide(it, morte) }
            if (!ressuscitado) {
                sb.append(treino).append("|APAGADO\n")
                continue
            }
            // Ressuscitado: so sobrevivem os campos MAIORES que a lapide.
            val vivos = java.util.TreeMap<String, Evento>()
            for ((k, v) in campos) {
                if (venceLapide(v, morte)) vivos[k] = v
            }
            campos = vivos
        }

        for ((campo, e) in campos) {
            sb.append(treino).append('|')
                .append(campo).append('|')
                .append(e.valor).append('|')
                .append(e.relogio).append('|')
                .append(e.aparelho).append('\n')
        }
    }
    return sb.toString()
}

fun main(args: Array<String>) {
    if (args.isEmpty()) {
        System.err.println("uso: sincroniza REPLICA.log [REPLICA.log ...]")
        kotlin.system.exitProcess(2)
    }
    print(junta(args.flatMap { le(it) }))
}
