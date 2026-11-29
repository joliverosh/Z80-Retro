/* FSTORM - prueba de esfuerzo del sistema de archivos
 *
 *   FSTORM d: [p] [rondas] [/F]
 *
 * d:  la unidad de prueba     p: letra para los nombres (A), para correr varios a la vez
 * /F: tambien llena el disco entero (lento)
 *
 * 1. llena el directorio de archivos vacios, los cuenta con la busqueda y los borra
 * 2. (con /F) un archivo hasta que el disco se llena; lo relee entero
 * 3. rondas de crear, verificar y borrar archivos de tamanos al azar
 * 4. escritura directa (BDOS 34) en lugares al azar, relectura y verificacion
 * Cada registro lleva su numero, el archivo y un patron: cualquier mezcla se ve.
 */
#include "cpm.h"

static uint8_t drv, pfx = 'A', fail;
static uint8_t buf[128], rb[128];
static FCB f;
static uint16_t xs = 4321;
static uint16_t rnd16(void) { xs ^= xs << 7; xs ^= xs >> 9; xs ^= xs << 8; return xs; }

static void setname(FCB *g, char k, uint16_t n)
{
    char s[16];
    s[0] = '@' + drv; s[1] = ':'; s[2] = pfx; s[3] = k;
    s[4] = '0' + n / 1000 % 10; s[5] = '0' + n / 100 % 10; s[6] = '0' + n / 10 % 10; s[7] = '0' + n % 10;
    s[8] = '.'; s[9] = 'T'; s[10] = 'S'; s[11] = 'T'; s[12] = 0;
    mkfcb(g, s);
}
static void pat(uint16_t rec, uint8_t id, uint8_t *b)
{
    b[0] = rec; b[1] = rec >> 8; b[2] = pfx; b[3] = id;
    for (uint8_t k = 4; k < 128; k++) b[k] = rec * 7 + k + id;
}
static uint8_t same(uint8_t *a, uint8_t *b) { for (uint8_t k = 0; k < 128; k++) if (a[k] != b[k]) return 0; return 1; }
static void bad(const char *what, uint16_t a, uint16_t b) { pf("  FAIL %s (%u, %u)\n", what, a, b); fail = 1; }

/* cuantos casan con pfx k ????.TST */
static uint16_t count(char k)
{
    FCB g; uint16_t n = 0; uint8_t r;
    setname(&g, k, 0);
    for (uint8_t i = 2; i < 6; i++) g.f[i] = '?';
    bdos(26, 0x80);
    r = bdos(17, (uint16_t)&g);
    while (r != 0xFF) { n++; r = bdos(18, 0); }
    return n;
}
static void delall(char k)
{
    FCB g; setname(&g, k, 0);
    for (uint8_t i = 2; i < 6; i++) g.f[i] = '?';
    bdos(19, (uint16_t)&g);
}

static uint8_t mkfile(char k, uint16_t n, uint16_t recs)
{
    setname(&f, k, n);
    if (fmake(&f)) return 1;
    for (uint16_t r = 0; r < recs; r++) { pat(r, n, buf); if (fwrite(&f, buf)) { fclose(&f); return 2; } }
    fclose(&f);
    return 0;
}
static uint8_t check(char k, uint16_t n, uint16_t recs)
{
    uint16_t r = 0;
    setname(&f, k, n);
    if (fopen(&f)) { bad("open", n, recs); return 1; }
    while (!fread(&f, rb)) {
        pat(r, n, buf);
        if (!same(buf, rb)) { bad("data", n, r); fclose(&f); return 1; }
        r++;
    }
    fclose(&f);
    if (r != recs) { bad("length", n, r); return 1; }
    return 0;
}

static void t_dir(void)
{
    uint16_t n = 0, c;
    pstr("1 directory full\n");
    delall('D');
    while (n < 600 && !mkfile('D', n, 0)) n++;
    c = count('D');
    pf("  %u files made, %u found\n", n, c);
    if (c != n) bad("count", n, c);
    if (n < 100) bad("too few", n, 0);
    delall('D');
    c = count('D');
    if (c) bad("left after delete", c, 0);
}

static void t_full(void)
{
    uint16_t r = 0;
    pstr("2 disk full\n");
    setname(&f, 'B', 0);
    if (fmake(&f)) { bad("make", 0, 0); return; }
    for (;;) { pat(r, 99, buf); if (fwrite(&f, buf)) break; r++; if ((r & 2047) == 0) pf("  %u KB\r", r / 8); }
    fclose(&f);
    pf("  full after %u records (%u KB)\n", r, r / 8);
    if (fsize(&f) != r) bad("size", fsize(&f), r);
    {   uint16_t q = 0;
        setname(&f, 'B', 0);
        if (fopen(&f)) { bad("reopen", 0, 0); return; }
        while (!fread(&f, rb)) { pat(q, 99, buf); if (!same(buf, rb)) { bad("data", q, 0); break; } q++; }
        fclose(&f);
        if (q != r) bad("read back", q, r);
    }
    setname(&f, 'B', 0); fdelete(&f);
}

static uint8_t sz[8];
static void t_churn(uint8_t rounds)
{
    pf("3 churn, %u rounds\n", rounds);
    delall('C');
    for (uint8_t i = 0; i < 8; i++) sz[i] = 0xFF;
    for (uint8_t r = 0; r < rounds && !fail; r++) {
        for (uint8_t i = 0; i < 8; i++)
            if (sz[i] == 0xFF || (rnd16() & 3) == 0) {
                sz[i] = rnd16() % 65;
                if (mkfile('C', i, sz[i])) { bad("make", i, sz[i]); return; }
            }
        for (uint8_t i = 0; i < 8; i++) if (sz[i] != 0xFF && check('C', i, sz[i])) return;
        for (uint8_t i = 0; i < 8; i++)
            if ((rnd16() & 1) && sz[i] != 0xFF) { setname(&f, 'C', i); if (fdelete(&f)) bad("delete", i, 0); sz[i] = 0xFF; }
        { uint16_t live = 0; for (uint8_t i = 0; i < 8; i++) if (sz[i] != 0xFF) live++;
          uint16_t c = count('C'); if (c != live) bad("count", c, live); }
        pf("  %u\r", r + 1);
    }
    delall('C');
    if (count('C')) bad("left", count('C'), 0);
    pstr("\n");
}

static uint8_t sh[300];
static void t_random(void)
{
    pstr("4 random access\n");
    for (uint16_t i = 0; i < 300; i++) sh[i] = 0;
    setname(&f, 'R', 0);
    if (fmake(&f)) { bad("make", 0, 0); return; }
    for (uint16_t i = 0; i < 800; i++) {
        uint16_t rec = rnd16() % 300;
        uint8_t v = (rnd16() % 250) + 1;
        pat(rec, v, buf);
        if (rwrite(&f, rec, buf)) { bad("write", rec, i); return; }
        sh[rec] = v;
        if ((i & 7) == 0) {   /* releer uno ya escrito */
            uint16_t q = rnd16() % 300;
            if (sh[q]) { if (rread(&f, q, rb)) bad("read", q, i); else { pat(q, sh[q], buf); if (!same(buf, rb)) bad("data", q, i); } }
        }
    }
    fclose(&f);
    setname(&f, 'R', 0);
    if (fopen(&f)) { bad("reopen", 0, 0); return; }
    {   uint16_t ok = 0;
        for (uint16_t q = 0; q < 300; q++) if (sh[q]) {
            if (rread(&f, q, rb)) { bad("read2", q, 0); break; }
            pat(q, sh[q], buf); if (!same(buf, rb)) { bad("data2", q, 0); break; }
            ok++;
        }
        pf("  %u records checked\n", ok);
    }
    fclose(&f);
    setname(&f, 'R', 0); fdelete(&f);
}

void main(void)
{
    char *a = args(), *w;
    uint8_t rounds = 20, full = 0, k = 0;
    w = nextarg(&a);
    if (!w || w[1] != ':' || w[0] < 'A' || w[0] > 'P') { pstr("Usage: FSTORM d: [letter] [rounds] [/F]\n"); return; }
    drv = w[0] - 'A' + 1;
    while ((w = nextarg(&a))) {
        if (w[0] == '/') { if (w[1] == 'F' || w[1] == 'f') full = 1; continue; }
        if (w[0] >= 'A' && w[0] <= 'Z') { pfx = w[0]; continue; }
        uint8_t v = 0; while (*w >= '0' && *w <= '9') v = v * 10 + *w++ - '0';
        rounds = v;
    }
    xs = 4321 + pfx;
    pf("FSTORM %c: prefix %c\n", '@' + drv, pfx);
    t_dir();
    if (!fail && full) t_full();
    if (!fail) t_churn(rounds);
    if (!fail) t_random();
    pstr(fail ? "FSTORM FAIL\n" : "FSTORM OK\n");
}
