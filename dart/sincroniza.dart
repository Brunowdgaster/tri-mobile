// sincroniza.dart -- o nucleo de sincronizacao, pela quinta vez.
//
//     dart compile exe -o build/sincroniza_dart dart/sincroniza.dart
//     ./build/sincroniza_dart dados/c01/r1.log dados/c01/r2.log
//     ./build/sincroniza_dart --trim      # o QUARTO dado da divergencia
//     ./build/sincroniza_dart --contagem  # UTF-16, runes e bytes
//
// ## O papel do Dart no plano, e o que nao esta aqui
//
// O plano diz "Dart/Flutter e a terceira via, com medicao de tamanho de
// binario, tempo de startup e fidelidade de UI". Dessas quatro coisas, UMA
// esta aqui: o nucleo.
//
// Nao ha Flutter, nao ha widget, nao ha APK e nao ha tela -- e portanto nao ha
// "fidelidade de UI" nem "tempo de startup de app". Essa tabela depende de
// build real em aparelho real, o ROADMAP a marca como NAO CUMPRIDA, e este
// arquivo nao a cumpre. Dizer o contrario seria o tipo de afirmacao que este
// repositorio existe para nao fazer.
//
// ## O que o Dart acrescenta de verdade: o QUARTO dado do trim()
//
// O `SINCRONIZACAO.md` fixa que preenchimento e qualquer byte <= 0x20, e as
// quatro linguagens do nucleo respondem assim (medido, nao suposto):
//
//     Java    trim()                              remove 0x01   SIM
//     Kotlin  trim()                              remove 0x01   nao
//     Swift   trimmingCharacters(.whitespaces)    remove 0x01   nao
//     Dart    trim()                              remove 0x01   nao
//
// E isso diz uma coisa sobre o SPEC, nao sobre as linguagens: a regra
// normativa coincide exatamente com o `trim()` do JAVA, e TRES das quatro
// discordam dela por omissao.
//
// Nao e que tres linguagens estejam erradas: e que o spec foi escrito contra o
// comportamento de uma delas. Quem implementasse "usando a biblioteca" estaria
// errado em tres de quatro -- e por isso cada porte escreve a regra a mao.
//
// ## E o que o Dart NAO acrescenta, dito antes de alguem perguntar
//
// A string do Dart e sequencia de UTF-16, igual a do Java. Entao a armadilha
// de grafema que o Swift tem nao se repete aqui, e os dois cortariam um campo
// de largura fixa do mesmo jeito. O modo `--contagem` mede isso em vez de
// afirmar -- e o resultado e uma CONCORDANCIA, que vale menos como evidencia
// do que uma divergencia.
import 'dart:io';
import 'dart:convert';

// ------------------------------------------------------------------ o evento

class Evento {
  final int relogio;
  final String aparelho;
  final int seq;
  final String acao;
  final String treino;
  final String campo;
  final String valor;

  Evento(this.relogio, this.aparelho, this.seq, this.acao, this.treino,
      this.campo, this.valor);

  // Regras 2 e 3 do spec numa comparacao so: vence o maior relogio, e empate
  // resolve por aparelho lexicografico, maior vence.
  bool precede(Evento outro) {
    if (relogio != outro.relogio) return relogio > outro.relogio;
    return aparelho.compareTo(outro.aparelho) > 0;
  }
}

// ---------------------------------- o preenchimento, do spec e nao da `trim()`
//
// A regra e "byte <= 0x20". O `trim()` do Dart remove espaco UNICODE, que nao
// inclui 0x01 -- medido no modo --trim. Escrita como desigualdade sobre bytes,
// a regra nao pode discordar de si mesma.
String apara(List<int> bytes, int inicio, int fim) {
  var i = inicio, j = fim;
  while (i < j && bytes[i] <= 0x20) i++;
  while (j > i && bytes[j - 1] <= 0x20) j--;
  return utf8.decode(bytes.sublist(i, j), allowMalformed: true);
}

int inteiro(String s, String onde, int linha) {
  // `int.tryParse` devolve null em vez de lancar, e a null safety do Dart
  // OBRIGA a tratar -- o compilador recusa usar o valor sem conferir. Entre as
  // linguagens do nucleo, Dart e Swift sao as que impedem isso em tempo de
  // compilacao; Java e Kotlin (com plataforma) deixariam passar.
  final v = int.tryParse(s);
  if (v == null) {
    stderr.write('linha $linha: $onde nao e inteiro: $s\n');
    exit(65);
  }
  return v;
}

// ------------------------------------------------------------------- o parse

List<Evento> leLog(String caminho) {
  final f = File(caminho);
  if (!f.existsSync()) {
    stderr.write('nao consegui ler $caminho\n');
    exit(66);
  }
  // Por BYTES. A string do Dart e UTF-16 e cortar por `codeUnits` daria o
  // mesmo que o Java aqui, mas o spec fala em bytes e e em bytes que se le.
  final bytes = f.readAsBytesSync();
  final eventos = <Evento>[];
  var inicio = 0;
  var nlinha = 0;

  void processa(int fim) {
    nlinha++;
    final campos = <List<int>>[];
    var a = inicio;
    for (var k = inicio; k < fim; k++) {
      if (bytes[k] == 0x7C) {
        campos.add([a, k]);
        a = k + 1;
      }
    }
    campos.add([a, fim]);
    if (campos.length == 1 && apara(bytes, campos[0][0], campos[0][1]).isEmpty) {
      return;
    }
    if (campos.length != 7) {
      stderr.write('$caminho:$nlinha tem ${campos.length} campos, esperava 7\n');
      exit(65);
    }
    final p = campos.map((c) => apara(bytes, c[0], c[1])).toList();
    eventos.add(Evento(
        inteiro(p[0], 'relogio', nlinha),
        p[1],
        inteiro(p[2], 'seq', nlinha),
        p[3],
        p[4],
        p[5],
        p[6]));
  }

  for (var k = 0; k < bytes.length; k++) {
    if (bytes[k] == 0x0A) {
      processa(k);
      inicio = k + 1;
    }
  }
  if (inicio < bytes.length) processa(bytes.length);
  return eventos;
}

// ------------------------------------------------------------------ a juncao

String junta(List<String> caminhos) {
  // Regra 1: uniao com deduplicacao por (aparelho, seq).
  final unicos = <String, Evento>{};
  for (final c in caminhos) {
    for (final e in leLog(c)) {
      final chave = '${e.aparelho}|${e.seq.toString().padLeft(6, '0')}';
      unicos.putIfAbsent(chave, () => e);
    }
  }

  final porTreino = <String, Map<String, Evento>>{};
  final lapides = <String, Evento>{};
  final treinos = <String>{};

  final chaves = unicos.keys.toList()..sort();
  for (final chave in chaves) {
    final e = unicos[chave]!;
    treinos.add(e.treino);

    if (e.acao == 'APAGAR') {
      final atual = lapides[e.treino];
      if (atual == null || e.precede(atual)) lapides[e.treino] = e;
      continue;
    }

    final campos = porTreino.putIfAbsent(e.treino, () => <String, Evento>{});
    final atual = campos[e.campo];
    if (atual == null || e.precede(atual)) campos[e.campo] = e;
  }

  // Regra 4: a lapide vence qualquer ALTER de relogio MENOR OU IGUAL, e so um
  // relogio ESTRITAMENTE maior ressuscita. Comparacao so por relogio, sem o
  // desempate por aparelho -- "ressuscitar" exige evidencia de ser mais NOVO,
  // e empate nao e mais novo.
  bool venceLapide(Evento edicao, Evento lapide) =>
      edicao.relogio > lapide.relogio;

  final saida = StringBuffer();
  final ordenados = treinos.toList()..sort();
  for (final treino in ordenados) {
    var campos = porTreino[treino] ?? <String, Evento>{};
    final morte = lapides[treino];
    if (morte != null) {
      final vivos = <String, Evento>{};
      campos.forEach((k, e) {
        if (venceLapide(e, morte)) vivos[k] = e;
      });
      if (vivos.isEmpty) {
        saida.write('$treino|APAGADO\n');
        continue;
      }
      campos = vivos;
    }
    final ks = campos.keys.toList()..sort();
    for (final campo in ks) {
      final e = campos[campo]!;
      saida.write('$treino|$campo|${e.valor}|${e.relogio}|${e.aparelho}\n');
    }
  }
  return saida.toString();
}

// ------------------------------- o QUARTO dado da divergencia de trim(), MEDIDO

int mediTrim() {
  var ruins = 0;
  // Um valor com 0x01 de preenchimento -- o caso do c08.
  final cru = [0x01, 0x76, 0x61, 0x6C, 0x6F, 0x72, 0x01]; // \x01 valor \x01
  final texto = utf8.decode(cru);

  final porSpec = apara(cru, 0, cru.length);
  final porBiblioteca = texto.trim();

  stderr.write('o valor cru tem 7 bytes: 0x01 \'valor\' 0x01\n\n');
  stderr.write('  pelo spec (byte <= 0x20)  "$porSpec" -- '
      '${utf8.encode(porSpec).length} bytes\n');
  stderr.write('  por String.trim()         "$porBiblioteca" -- '
      '${utf8.encode(porBiblioteca).length} bytes\n\n');

  if (porSpec != 'valor') {
    stderr.write('  FALHA  a implementacao do spec nao removeu o 0x01\n');
    ruins++;
  } else {
    stderr.write('  ok     a implementacao do spec removeu o 0x01\n');
  }

  // O `trim()` do Dart TEM de discordar. Se um dia concordar, as tabelas do
  // README e do SINCRONIZACAO.md deixam de valer, e isto tem de falhar em vez
  // de ficar verde porque ninguem conferiu.
  if (porBiblioteca == 'valor') {
    stderr.write('  FALHA  String.trim() REMOVEU o 0x01\n');
    stderr.write('         o README afirma que ele nao remove, e isso mudou\n');
    ruins++;
  } else {
    stderr.write('  ok     String.trim() NAO removeu o 0x01\n');
    stderr.write('         -- 0x01 nao e espaco Unicode, e o trim do Dart e Unicode\n');
  }

  stderr.write('\n  Com isso o placar das quatro fica 1 a 3:\n\n');
  stderr.write('    Java    trim()                            remove  SIM\n');
  stderr.write('    Kotlin  trim()                            remove  nao\n');
  stderr.write('    Swift   trimmingCharacters(.whitespaces)  remove  nao\n');
  stderr.write('    Dart    trim()                            remove  nao\n');
  stderr.write('\n  E isso diz algo sobre o SPEC, nao sobre as linguagens: a\n');
  stderr.write('  regra normativa coincide com o trim() do JAVA, e tres das\n');
  stderr.write('  quatro discordam dela por omissao. Quem implementasse "usando\n');
  stderr.write('  a biblioteca" estaria errado em tres de quatro -- e e por isso\n');
  stderr.write('  que cada porte escreve a regra a mao.\n');
  return ruins;
}

// ------------------- as contagens: onde o Dart CONCORDA com o Java, e por que
//
// Isto existe para ser honesto sobre o que o Dart NAO acrescenta. A string do
// Dart e UTF-16, igual a do Java, entao a armadilha de grapheme cluster que o
// Swift tem nao se repete. Concordancia vale menos que divergencia como
// evidencia, e vale menos ainda quando vem de graca -- entao e melhor que
// esteja medida e rotulada do que insinuada.

int mediContagem() {
  var ruins = 0;
  final s = 'e\u0301'; // "e" + acento combinante U+0301

  stderr.write('a string "e" + U+0301 (acento combinante):\n\n');
  stderr.write('  s.length (code units UTF-16)  ${s.length}\n');
  stderr.write('  s.runes.length (escalares)    ${s.runes.length}\n');
  stderr.write('  s.codeUnits.length            ${s.codeUnits.length}\n');
  stderr.write('  utf8.encode(s).length         ${utf8.encode(s).length}\n\n');

  if (s.length == 2 && s.runes.length == 2 && utf8.encode(s).length == 3) {
    stderr.write('  ok     2, 2, 2, 3 -- e o 2 do UTF-16 e o MESMO do Java\n');
  } else {
    stderr.write('  FALHA  os numeros nao sao os publicados\n');
    ruins++;
  }

  stderr.write('\n  O Swift da 1 na pergunta equivalente (s.count), porque la\n');
  stderr.write('  `Character` e grapheme cluster. O Dart da 2, igual ao Java.\n');
  stderr.write('\n  Entao a armadilha de grafema NAO se repete aqui, e dizer\n');
  stderr.write('  isso e mais util que nao dizer: e uma concordancia que vem\n');
  stderr.write('  DE GRACA, e concordancia de graca nao e evidencia de nada.\n');
  stderr.write('\n  O parse continua por bytes de qualquer forma, porque o spec\n');
  stderr.write('  fala em bytes -- nao porque o Dart obrigue.\n');
  return ruins;
}

// -------------------------------------------------------------------- main

void main(List<String> args) {
  if (args.isNotEmpty && args[0] == '--trim') {
    exit(mediTrim() > 0 ? 1 : 0);
  }
  if (args.isNotEmpty && args[0] == '--contagem') {
    exit(mediContagem() > 0 ? 1 : 0);
  }
  if (args.isEmpty) {
    stderr.write(
        'uso: sincroniza REPLICA.log [REPLICA.log ...] | --trim | --contagem\n');
    exit(2);
  }
  stdout.write(junta(args));
}
