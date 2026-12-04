/*
 * sincroniza.m -- o mesmo nucleo do SINCRONIZACAO.md, em Objective-C.
 *
 *     gcc -o build/sincroniza objc/sincroniza.m \
 *         $(gnustep-config --objc-flags) $(gnustep-config --base-libs)
 *     ./build/sincroniza dados/c01/r1.log dados/c01/r2.log
 *
 * ## O papel de Objective-C no plano
 *
 * E o iOS legado, o par do Java aqui: o modulo que ninguem reescreve porque
 * funciona. A exigencia e a mesma dos outros dois -- saida IDENTICA, byte a
 * byte.
 *
 * ## O compilador: GCC + GNUstep, e isso FECHA metade da linguagem moderna
 *
 * Nao ha Xcode nem Clang da Apple nesta maquina, e nao havera: o portfolio so
 * usa o que e gratuito e sem cadastro. O que sobra e `gobjc` (GCC 15.2.0) com
 * o Foundation do GNUstep 1.31.1.
 *
 * A diferenca nao e de versao, e de ERA. Medida, recurso a recurso, com um
 * programa minimo por linha:
 *
 *     @"literal de string"              SIM
 *     @selector                         SIM
 *     @try / @catch                     SIM
 *     for (id x in colecao)             SIM   <- ObjC 2.0, de 2006
 *     propriedade.ponto                 SIM   <- ObjC 2.0, de 2006
 *     @[] literal de array              NAO   <- Clang, 2012
 *     @{} literal de dicionario         NAO   <- Clang, 2012
 *     @(42) boxing                      NAO   <- Clang, 2012
 *     colecao[0] subscript              NAO   <- Clang, 2012
 *     @autoreleasepool                  NAO
 *     blocos ^{ }                       NAO
 *
 * A linha divisoria e limpa: o GCC implementou as adicoes do Objective-C 2.0
 * de 2006 e nunca implementou os literais nem os blocos que a Apple
 * introduziu no Clang. Quem aprendeu Objective-C depois de 2012 escreve
 * quase tudo do lado "NAO".
 *
 * Por isso este arquivo usa `NSAutoreleasePool` explicito, `arrayWithObjects:`
 * terminado em `nil`, e `objectAtIndex:` no lugar de `[0]`. Nao e nostalgia:
 * e o que o compilador aceita, e ter MEDIDO isso evitou descobrir cada
 * limite por tentativa e erro.
 *
 * ## O trim, outra vez
 *
 * O SINCRONIZACAO.md fixa que o preenchimento e qualquer byte <= 0x20. O
 * Foundation nao tem um `trim` com essa semantica pronta, entao o conjunto e
 * montado a mao: `NSMakeRange(0, 0x21)` cobre 0x00..0x20 inclusive.
 *
 * E a mesma regra que o `trim()` padrao do Kotlin viola -- ver o c08.
 */

#import <Foundation/Foundation.h>
#include <stdio.h>

/* ------------------------------------------------------------------ Evento */

@interface Evento : NSObject
{
@public
    long long  relogio;
    NSString  *aparelho;
    long long  seq;
    NSString  *acao;
    NSString  *treino;
    NSString  *campo;
    NSString  *valor;
}
- (NSString *)identidade;
- (NSComparisonResult)precedencia:(Evento *)outro;
@end

@implementation Evento

/* A chave de deduplicacao da regra 1. */
- (NSString *)identidade
{
    return [NSString stringWithFormat:@"%@#%lld", aparelho, seq];
}

/*
 * A ORDEM TOTAL das regras 2 e 3: relogio, e o aparelho so para desempatar.
 *
 * E o equivalente do `comparingLong().thenComparing()` do Java e do
 * `compareBy{}.thenBy{}` do Kotlin. Sem blocos, isto TEM de ser um metodo --
 * nao ha comparador anonimo para passar adiante.
 */
- (NSComparisonResult)precedencia:(Evento *)outro
{
    if (relogio < outro->relogio) return NSOrderedAscending;
    if (relogio > outro->relogio) return NSOrderedDescending;
    return [aparelho compare:outro->aparelho];
}

@end

/* ------------------------------------------------------------------ apoio */

/* O conjunto de preenchimento do spec: todo byte <= 0x20. */
static NSCharacterSet *conjuntoPreenchimento(void)
{
    static NSMutableCharacterSet *cs = nil;
    if (cs == nil) {
        cs = [[NSMutableCharacterSet alloc] init];
        [cs addCharactersInRange:NSMakeRange(0, 0x21)];  /* 0x00..0x20 */
    }
    return cs;
}

static NSString *apara(NSString *s)
{
    return [s stringByTrimmingCharactersInSet:conjuntoPreenchimento()];
}

/*
 * A regra 4, e ela NAO e a precedencia.
 *
 * A lapide vence qualquer ALTER de relogio MENOR OU IGUAL -- comparacao por
 * relogio apenas, sem o desempate por aparelho. A mesma decisao que o
 * `venceLapide` do Java e do Kotlin, e pelo mesmo motivo: foi derivando o
 * esperado do spec a mao que o erro apareceu.
 */
static BOOL venceLapide(Evento *edicao, Evento *lapide)
{
    return edicao->relogio > lapide->relogio;
}

static Evento *analisa(NSString *linha, NSString *origem, int n)
{
    NSArray *p = [linha componentsSeparatedByString:@"|"];
    if ([p count] != 7) {
        fprintf(stderr, "%s:%d tem %lu campos, esperava 7\n",
                [origem UTF8String], n, (unsigned long)[p count]);
        exit(1);
    }
    Evento *e = [[Evento alloc] init];
    e->relogio  = [apara([p objectAtIndex:0]) longLongValue];
    e->aparelho = [apara([p objectAtIndex:1]) retain];
    e->seq      = [apara([p objectAtIndex:2]) longLongValue];
    e->acao     = [apara([p objectAtIndex:3]) retain];
    e->treino   = [apara([p objectAtIndex:4]) retain];
    e->campo    = [apara([p objectAtIndex:5]) retain];
    e->valor    = [apara([p objectAtIndex:6]) retain];
    return e;
}

static void leArquivo(NSString *caminho, NSMutableArray *destino)
{
    NSError  *erro = nil;
    NSString *txt  = [NSString stringWithContentsOfFile:caminho
                                               encoding:NSUTF8StringEncoding
                                                  error:&erro];
    if (txt == nil) {
        fprintf(stderr, "nao consegui ler %s\n", [caminho UTF8String]);
        exit(1);
    }
    NSArray *linhas = [txt componentsSeparatedByString:@"\n"];
    int n = 0;
    for (NSString *linha in linhas) {
        n++;
        if ([linha length] == 0) continue;
        [destino addObject:analisa(linha, caminho, n)];
    }
}

/* ------------------------------------------------------------------ juncao */

static NSString *junta(NSArray *entrada)
{
    /*
     * Regra 1: deduplicacao por (aparelho, seq).
     *
     * O Java e o Kotlin usam um mapa de ordem de insercao. Aqui o
     * NSMutableDictionary nao tem ordem, e em vez de fingir que tem, a
     * iteracao e feita sobre as chaves ORDENADAS -- o resultado deixa de
     * depender de ordem nenhuma, que e exatamente a propriedade que o
     * propriedades.py verifica sobre todas as permutacoes.
     */
    NSMutableDictionary *unicos = [NSMutableDictionary dictionary];
    for (Evento *e in entrada) {
        NSString *id_ = [e identidade];
        if ([unicos objectForKey:id_] == nil) {
            [unicos setObject:e forKey:id_];
        }
    }

    NSMutableDictionary *porTreino = [NSMutableDictionary dictionary]; /* treino -> {campo -> Evento} */
    NSMutableDictionary *lapides   = [NSMutableDictionary dictionary]; /* treino -> Evento */
    NSMutableSet        *treinos   = [NSMutableSet set];

    NSArray *idsOrdenados = [[unicos allKeys] sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *id_ in idsOrdenados) {
        Evento *e = [unicos objectForKey:id_];
        [treinos addObject:e->treino];

        if ([e->acao isEqualToString:@"APAGAR"]) {
            Evento *atual = [lapides objectForKey:e->treino];
            if (atual == nil || [e precedencia:atual] == NSOrderedDescending) {
                [lapides setObject:e forKey:e->treino];
            }
            continue;
        }

        NSMutableDictionary *campos = [porTreino objectForKey:e->treino];
        if (campos == nil) {
            campos = [NSMutableDictionary dictionary];
            [porTreino setObject:campos forKey:e->treino];
        }
        /* Regras 2 e 3, numa comparacao so. */
        Evento *atual = [campos objectForKey:e->campo];
        if (atual == nil || [e precedencia:atual] == NSOrderedDescending) {
            [campos setObject:e forKey:e->campo];
        }
    }

    NSMutableString *saida = [NSMutableString string];
    NSArray *treinosOrdenados = [[treinos allObjects] sortedArrayUsingSelector:@selector(compare:)];

    for (NSString *treino in treinosOrdenados) {
        Evento *morte = [lapides objectForKey:treino];
        NSMutableDictionary *campos = [porTreino objectForKey:treino];
        if (campos == nil) campos = [NSMutableDictionary dictionary];

        if (morte != nil) {
            BOOL ressuscitado = NO;
            for (NSString *k in [campos allKeys]) {
                if (venceLapide([campos objectForKey:k], morte)) { ressuscitado = YES; break; }
            }
            if (!ressuscitado) {
                [saida appendFormat:@"%@|APAGADO\n", treino];
                continue;
            }
            /* Ressuscitado: so sobrevivem os campos MAIORES que a lapide. */
            NSMutableDictionary *vivos = [NSMutableDictionary dictionary];
            for (NSString *k in [campos allKeys]) {
                Evento *e = [campos objectForKey:k];
                if (venceLapide(e, morte)) [vivos setObject:e forKey:k];
            }
            campos = vivos;
        }

        NSArray *camposOrdenados = [[campos allKeys] sortedArrayUsingSelector:@selector(compare:)];
        for (NSString *campo in camposOrdenados) {
            Evento *e = [campos objectForKey:campo];
            [saida appendFormat:@"%@|%@|%@|%lld|%@\n",
                                treino, campo, e->valor, e->relogio, e->aparelho];
        }
    }
    return saida;
}

/* -------------------------------------------------------------------- main */

int main(int argc, const char *argv[])
{
    /* Sem `@autoreleasepool`: este compilador nao o conhece. Ver o cabecalho. */
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    if (argc < 2) {
        fprintf(stderr, "uso: sincroniza REPLICA.log [REPLICA.log ...]\n");
        [pool release];
        return 2;
    }

    NSMutableArray *eventos = [NSMutableArray array];
    /* `int i` fora do `for`: o modo C padrao deste driver e anterior ao
     * C99, e `for (int i = ...)` e erro. Mais um limite medido em vez de
     * suposto -- ver a matriz no cabecalho. */
    int i;
    for (i = 1; i < argc; i++) {
        leArquivo([NSString stringWithUTF8String:argv[i]], eventos);
    }

    fputs([junta(eventos) UTF8String], stdout);

    [pool release];
    return 0;
}
