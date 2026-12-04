// SincronizaDefeituosa.java -- a mesma juncao, com UMA armadilha de proposito.
//
// NAO e uma implementacao alternativa: e o alvo do passo de deteccao da
// suite. Ela existe para que `python/propriedades.py` tenha de REPROVAR
// alguma coisa.
//
// Um verificador que nunca viu implementacao errada nao demonstrou que
// separa certo de errado -- e o mesmo papel que o `alu_defeituosa.v` tem no
// p09-silicon.
//
// A armadilha esta marcada com `>>> ARMADILHA` mais abaixo: falta o
// desempate por aparelho da regra 3.
//
//
//     javac -Xlint:all -Werror -d build java/Sincroniza.java
//     java -cp build Sincroniza dados/c01/r1.log dados/c01/r2.log
//
// ## Por que Java aqui, e nao "porque falta Java no portfolio"
//
// O plano do P08 da a Java um papel especifico: o MODULO LEGADO. E a
// realidade de qualquer app Android com mais de cinco anos -- a interface
// migrou para Kotlin e Compose, e o nucleo de dados continua em Java porque
// ele funciona e ninguem quer ser o responsavel por reescreve-lo.
//
// Entao este arquivo e esse nucleo: a regra de juncao, sem dependencia de
// Android, sem framework, compilavel com um `javac` e nada mais. Kotlin e
// Objective-C vao reimplementa-lo, e os tres tem de produzir a MESMA saida,
// byte a byte -- que e a forma deste portfolio desde o p01.
//
// ## O que este arquivo NAO faz
//
// Rede, banco, tela. Ele le logs de arquivos e escreve o estado juntado na
// saida padrao. O SINCRONIZACAO.md diz por que: nada aqui vai para um
// aparelho, e nenhum numero de startup ou de tamanho de binario sai daqui.

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.TreeSet;

public final class SincronizaDefeituosa {

    private SincronizaDefeituosa() { }

    /** Uma entrada de log. Imutavel de proposito: a juncao nao altera nada. */
    private static final class Evento {
        final long relogio;
        final String aparelho;
        final long seq;
        final String acao;
        final String treino;
        final String campo;
        final String valor;

        Evento(long relogio, String aparelho, long seq, String acao,
               String treino, String campo, String valor) {
            this.relogio = relogio;
            this.aparelho = aparelho;
            this.seq = seq;
            this.acao = acao;
            this.treino = treino;
            this.campo = campo;
            this.valor = valor;
        }

        /** A chave de deduplicacao da regra 1: (aparelho, seq). */
        String identidade() {
            return aparelho + "#" + seq;
        }

        // A ORDEM TOTAL das regras 2 e 3, num lugar so.
        //
        // Ela e TOTAL de proposito. Uma ordem parcial -- so por relogio --
        // deixa o resultado dependendo da ordem de iteracao, que em Java
        // varia com a implementacao de Map. Foi assim que a primeira versao
        // deste arquivo passou no c01 e falhou no c02.
        // >>> ARMADILHA, de proposito: falta o desempate por aparelho.
        //
        // A regra 3 do SINCRONIZACAO.md existe porque dois aparelhos offline
        // chegam ao mesmo Lamport sem se falarem. Sem o desempate, a ordem
        // total vira PARCIAL, e qual evento vence passa a depender de quem
        // foi visitado primeiro -- ou seja, da ordem em que as replicas
        // chegaram.
        //
        // O efeito no app: dois celulares que sincronizam em ordens
        // diferentes ficam com valores diferentes, e nenhum dos dois acusa
        // erro. E o defeito que o SINCRONIZACAO.md chama de perder dados em
        // silencio.
        static final Comparator<Evento> PRECEDENCIA =
            Comparator.comparingLong((Evento e) -> e.relogio);
    }

    /**
     * A regra 4, e ela NAO e a PRECEDENCIA.
     *
     * O SINCRONIZACAO.md diz que a lapide "vence qualquer ALTER de relogio
     * menor OU IGUAL", e que so um ALTER de relogio ESTRITAMENTE maior
     * ressuscita. A comparacao e por RELOGIO, sem o desempate por aparelho.
     *
     * A primeira versao deste arquivo usava `PRECEDENCIA` aqui, e por isso o
     * cenario c03 -- lapide e edicao no MESMO relogio -- devolvia a edicao em
     * vez de APAGADO, porque `B002 > A001` desempatava a favor da edicao.
     *
     * O defeito nao apareceu num teste: apareceu ao DERIVAR a saida esperada
     * do SINCRONIZACAO.md a mao e comparar com a que o programa deu. Gerar o
     * esperado pelo proprio programa teria medido concordancia consigo mesmo.
     *
     * E a regra continua TOTAL: no empate de relogio a lapide vence sempre,
     * independente de aparelho, entao a juncao segue deterministica.
     */
    private static boolean venceLapide(Evento edicao, Evento lapide) {
        return edicao.relogio > lapide.relogio;
    }

    private static Evento analisa(String linha, Path origem, int n) {
        String[] p = linha.split("\\|", -1);
        if (p.length != 7) {
            throw new IllegalArgumentException(
                origem + ":" + n + " tem " + p.length + " campos, esperava 7");
        }
        return new Evento(
            Long.parseLong(p[0].trim()),
            p[1].trim(),
            Long.parseLong(p[2].trim()),
            p[3].trim(),
            p[4].trim(),
            p[5].trim(),
            // O valor NAO leva trim a direita por acidente: ele e preenchido
            // com espacos ate 20, e um valor que termina em espaco seria
            // indistinguivel do preenchimento. Como o formato nao permite
            // valor com espaco final, o trim e seguro -- e esta dito aqui
            // para que a proxima pessoa nao "descubra" isso num defeito.
            p[6].trim());
    }

    private static List<Evento> le(Path caminho) throws IOException {
        List<Evento> fora = new ArrayList<>();
        List<String> linhas = Files.readAllLines(caminho, StandardCharsets.US_ASCII);
        for (int i = 0; i < linhas.size(); i++) {
            String l = linhas.get(i);
            if (l.isEmpty()) {
                continue;
            }
            fora.add(analisa(l, caminho, i + 1));
        }
        return fora;
    }

    /**
     * A juncao do SINCRONIZACAO.md.
     *
     * Recebe os eventos de TODAS as replicas juntos. Isso e deliberado: a
     * funcao nao sabe de onde cada evento veio, e por isso nao PODE depender
     * da ordem em que as replicas chegaram -- a comutatividade e a
     * associatividade saem da estrutura, e nao de um teste que torce por
     * elas.
     */
    private static String junta(List<Evento> entrada) {
        // Regra 1: deduplicacao por (aparelho, seq).
        Map<String, Evento> unicos = new LinkedHashMap<>();
        for (Evento e : entrada) {
            unicos.putIfAbsent(e.identidade(), e);
        }

        // Por treino: o maior evento de cada campo, e a maior lapide.
        Map<String, Map<String, Evento>> porCampo = new TreeMap<>();
        Map<String, Evento> lapide = new TreeMap<>();
        TreeSet<String> treinos = new TreeSet<>();

        for (Evento e : unicos.values()) {
            treinos.add(e.treino);
            if ("APAGAR".equals(e.acao)) {
                Evento atual = lapide.get(e.treino);
                if (atual == null || Evento.PRECEDENCIA.compare(e, atual) > 0) {
                    lapide.put(e.treino, e);
                }
                continue;
            }
            Map<String, Evento> campos =
                porCampo.computeIfAbsent(e.treino, k -> new TreeMap<>());
            Evento atual = campos.get(e.campo);
            // Regras 2 e 3, numa comparacao so.
            if (atual == null || Evento.PRECEDENCIA.compare(e, atual) > 0) {
                campos.put(e.campo, e);
            }
        }

        StringBuilder sb = new StringBuilder();
        for (String treino : treinos) {
            Evento morte = lapide.get(treino);
            Map<String, Evento> campos =
                porCampo.getOrDefault(treino, new TreeMap<>());

            // Regra 4: a lapide vence o que for MENOR OU IGUAL a ela; um
            // evento estritamente maior ressuscita o treino.
            if (morte != null) {
                boolean ressuscitado = false;
                for (Evento e : campos.values()) {
                    if (venceLapide(e, morte)) {
                        ressuscitado = true;
                        break;
                    }
                }
                if (!ressuscitado) {
                    sb.append(treino).append("|APAGADO\n");
                    continue;
                }
                // Ressuscitado: so sobrevivem os campos MAIORES que a lapide.
                // Deixar os menores voltarem seria trazer de volta dados que
                // o usuario apagou, o que e um defeito pior que o apagamento.
                Map<String, Evento> vivos = new TreeMap<>();
                for (Map.Entry<String, Evento> en : campos.entrySet()) {
                    if (venceLapide(en.getValue(), morte)) {
                        vivos.put(en.getKey(), en.getValue());
                    }
                }
                campos = vivos;
            }

            for (Map.Entry<String, Evento> en : campos.entrySet()) {
                Evento e = en.getValue();
                sb.append(treino).append('|')
                  .append(en.getKey()).append('|')
                  .append(e.valor).append('|')
                  .append(e.relogio).append('|')
                  .append(e.aparelho).append('\n');
            }
        }
        return sb.toString();
    }

    public static void main(String[] args) throws IOException {
        if (args.length < 1) {
            System.err.println("uso: java SincronizaDefeituosa REPLICA.log [REPLICA.log ...]");
            System.exit(2);
        }
        List<Evento> todos = new ArrayList<>();
        for (String a : args) {
            todos.addAll(le(Path.of(a)));
        }
        System.out.print(junta(todos));
    }
}
