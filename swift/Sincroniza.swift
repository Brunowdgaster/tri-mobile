// Sincroniza.swift -- o nucleo de sincronizacao, pela quarta vez.
//
//     swiftc -O -o build/sincroniza_swift swift/Sincroniza.swift
//     ./build/sincroniza_swift dados/c01/r1.log dados/c01/r2.log
//     ./build/sincroniza_swift --trim      # a divergencia, medida
//     ./build/sincroniza_swift --grafema   # por que o parse e por BYTES
//
// ## O papel do Swift neste projeto, e o que ele NAO e
//
// O plano diz "Swift/SwiftUI e o iOS moderno". SwiftUI nao esta aqui e nao
// vai estar: nao ha Xcode nesta maquina, nenhuma tela foi renderizada e
// nenhum IPA foi assinado. O README do projeto ja declara isso, e esta
// linha nao enfraquece a declaracao -- ela a repete onde o codigo mora.
//
// O que esta aqui e o nucleo de juncao, a unica parte verificavel sem
// aparelho, rodando no `swiftlang` 6.1 do apt do Ubuntu -- Swift em Linux,
// de graca, sem Apple nenhuma.
//
// ## Mas Swift traz uma coisa que as outras tres nao trazem
//
// O `SINCRONIZACAO.md` fixa que o preenchimento e **qualquer byte <= 0x20**, e
// diz que as linguagens discordam disso por omissao:
//
//     Java     trim() remove todo caractere <= 0x20, controles inclusos
//     Kotlin   trim() usa isWhitespace(), que NAO inclui 0x01
//
// O cenario `c08` existe para que essa divergencia seja verificada. Swift e o
// TERCEIRO dado dessa medicao, e o modo `--trim` o mede em vez de supor:
// `trimmingCharacters(in: .whitespaces)` e um conjunto de espacos UNICODE, e
// 0x01 nao e espaco em Unicode.
//
// Entao o `trim` de biblioteca do Swift esta **errado para este spec**, do
// mesmo modo que o do Kotlin. A implementacao abaixo monta o conjunto a mao.
// Nao por desconfianca generica: porque ha um cenario no corpus que mede.
//
// ## E uma armadilha que e so do Swift
//
// `String.Character` em Swift e um *extended grapheme cluster*, nao um byte e
// nem um code unit. Num formato de LARGURA FIXA EM BYTES, cortar por indice de
// caractere e simplesmente outro formato: `"e\u{301}"` (e + acento combinante)
// sao dois bytes de UTF-8... e UM Character.
//
// Java corta por code unit UTF-16, C por byte, e Swift por grapheme -- tres
// respostas diferentes para "o campo tem 10 de largura". Por isso este arquivo
// parseia por `UInt8`, e o modo `--grafema` mostra a diferenca com numero.
import Foundation

// ------------------------------------------------------------------ o evento

struct Evento {
    let relogio: Int64
    let aparelho: String
    let seq: Int64
    let acao: String
    let treino: String
    let campo: String
    let valor: String

    // Regras 2 e 3 do spec numa comparacao so: vence o maior relogio, e
    // empate resolve por aparelho lexicografico, maior vence.
    //
    // Sem a regra 3 a juncao deixaria de ser deterministica, e dois aparelhos
    // divergiriam EM SILENCIO -- que e o defeito que este projeto existe para
    // nao ter.
    func precede(_ outro: Evento) -> Bool {
        if relogio != outro.relogio { return relogio > outro.relogio }
        return aparelho > outro.aparelho
    }
}

// ------------------------------------------- o preenchimento, do spec e nao
//                                              da biblioteca
//
// "Qualquer byte <= 0x20". Montado a mao sobre BYTES, deliberadamente:
//
//   - `trimmingCharacters(in: .whitespaces)` usa o conjunto de espacos
//     UNICODE, que nao contem 0x01. O modo `--trim` mede isso.
//   - `trimmingCharacters(in: .controlCharacters)` cobriria 0x01 mas nao o
//     espaco 0x20, entao tambem nao serve.
//   - unir os dois conjuntos daria o resultado certo POR COINCIDENCIA de
//     como o Unicode classifica esses pontos, e passaria a depender de uma
//     tabela que nao e o spec.
//
// A regra do spec e uma desigualdade sobre bytes. Escrita como desigualdade
// sobre bytes, ela nao pode discordar de si mesma.
func apara(_ bytes: ArraySlice<UInt8>) -> String {
    var i = bytes.startIndex
    var j = bytes.endIndex
    while i < j && bytes[i] <= 0x20 { i += 1 }
    while j > i && bytes[j - 1] <= 0x20 { j -= 1 }
    return String(decoding: bytes[i..<j], as: UTF8.self)
}

func inteiro(_ s: String, _ onde: String, _ linha: Int) -> Int64 {
    // Swift nao converte inteiro implicitamente e ESTOURA COM TRAP por
    // padrao: `Int64(s)` devolve nil em vez de um numero errado, e a soma de
    // dois Int64 grandes aborta em vez de dar a volta. Entre promover (Ruby),
    // levantar (Crystal, C# checked) e dar a volta (C), Swift levanta.
    //
    // Aqui isso importa pouco -- o relogio tem 10 digitos. Mas o nil tem de
    // ser tratado, e tratar com mensagem e melhor que com `!`.
    guard let v = Int64(s) else {
        FileHandle.standardError.write(
            "linha \(linha): \(onde) nao e inteiro: \(s)\n".data(using: .utf8)!)
        exit(65)
    }
    return v
}

// ------------------------------------------------------------------- o parse
//
// Por BYTES, nao por Character. Ver o cabecalho e o modo `--grafema`.

func leLog(_ caminho: String) -> [Evento] {
    guard let dados = FileManager.default.contents(atPath: caminho) else {
        FileHandle.standardError.write(
            "nao consegui ler \(caminho)\n".data(using: .utf8)!)
        exit(66)
    }
    let bytes = [UInt8](dados)
    var eventos: [Evento] = []
    var inicio = 0
    var nlinha = 0

    func processa(_ fim: Int) {
        nlinha += 1
        var campos: [ArraySlice<UInt8>] = []
        var a = inicio
        for k in inicio..<fim where bytes[k] == 0x7C {   // '|'
            campos.append(bytes[a..<k]); a = k + 1
        }
        campos.append(bytes[a..<fim])
        // Linha vazia (ou so preenchimento) nao e registro nem erro.
        if campos.count == 1 && apara(campos[0]).isEmpty { return }
        guard campos.count == 7 else {
            FileHandle.standardError.write(
                "\(caminho):\(nlinha) tem \(campos.count) campos, esperava 7\n"
                    .data(using: .utf8)!)
            exit(65)
        }
        let p = campos.map { apara($0) }
        eventos.append(Evento(
            relogio: inteiro(p[0], "relogio", nlinha),
            aparelho: p[1],
            seq: inteiro(p[2], "seq", nlinha),
            acao: p[3], treino: p[4], campo: p[5], valor: p[6]))
    }

    for k in 0..<bytes.count where bytes[k] == 0x0A {
        processa(k); inicio = k + 1
    }
    if inicio < bytes.count { processa(bytes.count) }
    return eventos
}

// ------------------------------------------------------------------ a juncao

func junta(_ caminhos: [String]) -> String {
    // Regra 1: uniao com deduplicacao por (aparelho, seq). O mesmo evento
    // pode chegar por dois caminhos, e conta uma vez.
    var unicos: [String: Evento] = [:]
    for c in caminhos {
        for e in leLog(c) {
            // A chave usa o seq com zeros a esquerda para que a ordem de
            // iteracao abaixo seja a mesma das outras tres implementacoes.
            // Ela nao afeta o RESULTADO -- a precedencia e uma ordem total --
            // mas manter a ordem igual torna qualquer divergencia futura
            // legivel num diff, em vez de ruido de ordenacao.
            let chave = "\(e.aparelho)|\(String(format: "%06lld", e.seq))"
            if unicos[chave] == nil { unicos[chave] = e }
        }
    }

    var porTreino: [String: [String: Evento]] = [:]
    var lapides: [String: Evento] = [:]
    var treinos = Set<String>()

    for chave in unicos.keys.sorted() {
        let e = unicos[chave]!
        treinos.insert(e.treino)

        if e.acao == "APAGAR" {
            if let atual = lapides[e.treino] {
                if e.precede(atual) { lapides[e.treino] = e }
            } else {
                lapides[e.treino] = e
            }
            continue
        }

        if let atual = porTreino[e.treino]?[e.campo] {
            if e.precede(atual) { porTreino[e.treino]![e.campo] = e }
        } else {
            porTreino[e.treino, default: [:]][e.campo] = e
        }
    }

    // Regra 4: a lapide vence qualquer ALTER de relogio MENOR OU IGUAL, e um
    // ALTER de relogio ESTRITAMENTE maior ressuscita.
    //
    // A comparacao e so por relogio, sem o desempate por aparelho -- de
    // proposito, e isto segue o `venceLapide()` do objc/sincroniza.m: no
    // empate exato de relogio a lapide fica, porque "ressuscita" exige
    // evidencia de ser mais NOVO, e empate nao e mais novo.
    func venceLapide(_ edicao: Evento, _ lapide: Evento) -> Bool {
        return edicao.relogio > lapide.relogio
    }

    var saida = ""
    for treino in treinos.sorted() {
        var campos = porTreino[treino] ?? [:]
        if let morte = lapides[treino] {
            let vivos = campos.filter { venceLapide($0.value, morte) }
            if vivos.isEmpty {
                saida += "\(treino)|APAGADO\n"
                continue
            }
            campos = vivos
        }
        for campo in campos.keys.sorted() {
            let e = campos[campo]!
            saida += "\(treino)|\(campo)|\(e.valor)|\(e.relogio)|\(e.aparelho)\n"
        }
    }
    return saida
}

// ----------------------------------------- a divergencia de trim(), MEDIDA
//
// O `c08` do corpus existe porque Java e Kotlin discordam sobre o que e
// preenchimento. Este modo acrescenta o terceiro dado -- Swift -- medindo em
// vez de afirmar.

func mediTrim() -> Int32 {
    let w = { (s: String) in FileHandle.standardError.write(s.data(using: .utf8)!) }
    var ruins: Int32 = 0

    // Um valor com 0x01 de preenchimento, que e o caso do c08.
    let cru: [UInt8] = [0x01, 0x76, 0x61, 0x6C, 0x6F, 0x72, 0x01]  // \x01 valor \x01
    let texto = String(decoding: cru, as: UTF8.self)

    let porSpec = apara(cru[cru.startIndex..<cru.endIndex])
    let porBiblioteca = texto.trimmingCharacters(in: .whitespaces)

    w("o valor cru tem 7 bytes: 0x01 'valor' 0x01\n\n")
    w("  pelo spec (byte <= 0x20)          \"\(porSpec)\" -- \(porSpec.utf8.count) bytes\n")
    w("  por trimmingCharacters(.whitespaces) \"\(porBiblioteca)\" -- "
      + "\(porBiblioteca.utf8.count) bytes\n\n")

    if porSpec != "valor" {
        w("  FALHA  a implementacao do spec nao removeu o 0x01\n")
        ruins += 1
    } else {
        w("  ok     a implementacao do spec removeu o 0x01\n")
    }

    // E ESTA e a medicao que importa: a biblioteca do Swift tem de DISCORDAR.
    // Se um dia ela concordar, o texto do README deixa de valer e este teste
    // tem de dizer -- em vez de continuar verde porque ninguem conferiu.
    if porBiblioteca == "valor" {
        w("  FALHA  trimmingCharacters(.whitespaces) REMOVEU o 0x01\n")
        w("         o README afirma que ele nao remove, e isso mudou\n")
        ruins += 1
    } else {
        w("  ok     trimmingCharacters(.whitespaces) NAO removeu o 0x01\n")
        w("         -- 0x01 nao e espaco em Unicode, e o conjunto e Unicode\n")
    }

    w("\n  Entao Swift cai do lado do Kotlin: o trim de biblioteca esta\n")
    w("  ERRADO para este spec. Por isso o apara() e uma desigualdade sobre\n")
    w("  bytes, escrita a mao -- ela nao pode discordar de si mesma.\n")
    return ruins
}

// --------------------------------------- por que o parse e por BYTES, MEDIDO

func mediGrafema() -> Int32 {
    let w = { (s: String) in FileHandle.standardError.write(s.data(using: .utf8)!) }
    var ruins: Int32 = 0

    // "e" + acento combinante U+0301: dois escalares, tres bytes de UTF-8,
    // e UM Character em Swift.
    let s = "e\u{301}"

    w("a string \"e\" + U+0301 (acento combinante):\n\n")
    w("  s.count (Characters, graphemes)  \(s.count)\n")
    w("  s.unicodeScalars.count           \(s.unicodeScalars.count)\n")
    w("  s.utf16.count                    \(s.utf16.count)\n")
    w("  s.utf8.count                     \(s.utf8.count)\n\n")

    if s.count == 1 && s.utf8.count == 3 && s.utf16.count == 2 {
        w("  ok     quatro perguntas, quatro numeros: 1, 2, 2, 3\n")
    } else {
        w("  FALHA  os numeros nao sao os publicados\n")
        ruins += 1
    }

    w("\n  Num formato de LARGURA FIXA EM BYTES isso decide o parse. \"o campo\n")
    w("  tem 10 de largura\" vira tres respostas diferentes: Java corta por\n")
    w("  code unit UTF-16, C por byte, e Swift por grapheme -- e cortar por\n")
    w("  grapheme nao e o mesmo formato.\n")
    w("\n  Por isso o leLog() deste arquivo trabalha em [UInt8] e nunca indexa\n")
    w("  String por Character. Nao e preferencia: e o unico dos quatro tipos\n")
    w("  de contagem que casa com o spec.\n")
    return ruins
}

// -------------------------------------------------------------------- main

let args = Array(CommandLine.arguments.dropFirst())

if args.first == "--trim" {
    exit(mediTrim() > 0 ? 1 : 0)
}
if args.first == "--grafema" {
    exit(mediGrafema() > 0 ? 1 : 0)
}
if args.isEmpty {
    FileHandle.standardError.write(
        "uso: sincroniza REPLICA.log [REPLICA.log ...] | --trim | --grafema\n"
            .data(using: .utf8)!)
    exit(2)
}
print(junta(args), terminator: "")
