#include <signal.h>
/* zemu: emulador de la Z80 CPU Rev 2.2 / ZEPHYRUS para probar ZOS.
 * Z80 (superzazu/z80, MIT), MMU de 4 ventanas (60h-63h, activacion bit 0 de 64h),
 * SIO A/B (80h-83h), CTC (40h-43h), SPI por software (68h/69h, CS en 64h) con
 * tarjetas SD (SDHC), I2C (64h/65h) con DS1307 (68h).
 *
 * zemu flash.bin [opciones]
 *   -s sd0.img    tarjeta 0          -S sd1.img   tarjeta 1
 *   -i guion      entrada de la SIO A: cada linea se manda cuando la salida
 *                 lleva quieta -q ms emulados (por omision 400)
 *   -b guion      igual para la SIO B (su salida va a siob.out)
 *   -c ciclos     limite (0 = sin limite)       -x paginas de RAM de expansion
 *   -r            tiempo real (interactivo)     -m MHz (7.3728)
 * Sin -i y con la entrada en una terminal: interactivo (Ctrl-] sale).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <unistd.h>
#include <fcntl.h>
#include <termios.h>
#include <time.h>
#include <sys/time.h>
#include <pty.h>
static unsigned long long d0; static int dpc, dpg;  /* DILOG=n: tramos con las interrupciones apagadas de mas de n ciclos y desbordes de la SIO */
static int ptyfd = -1; static unsigned long long ptynext; static int noflow = 0;  /* NOFLOW=1: la pty no mira RTS (picocom sin --flow h) */
#include "z80.h"

static uint8_t flash[512*1024];
static uint8_t *ram;            /* 512 KB + expansion */
static int nram_pages = 32;
static uint8_t pg[4];
static uint8_t latch64 = 0;     /* bit0 paginacion, bit1 SDA, bits 2-6 CS */
static int scl = 1;
static z80 cpu;
static double mhz = 7.3728;
static unsigned long long maxcyc = 0;

/* ------------------------------------------------------------- memoria */
static uint8_t *addr(uint16_t a, int *rom) {
  int w = a >> 14; unsigned p = (latch64 & 1) ? pg[w] : 0;
  *rom = 0;
  if (p < 0x20) { *rom = 1; return &flash[(p << 14) | (a & 0x3fff)]; }
  p -= 0x20;
  if ((int)p < nram_pages) return &ram[(p << 14) | (a & 0x3fff)];
  return NULL;
}
static uint8_t rd(void *u, uint16_t a) { int r; uint8_t *p = addr(a, &r); return p ? *p : 0xff; }
static void wr(void *u, uint16_t a, uint8_t v) { int r; uint8_t *p = addr(a, &r); if (p && !r) *p = v; }

/* ------------------------------------------------------------- SD */
typedef struct {
  FILE *f; long nblk;
  int bitn; uint8_t inb, outb;
  uint8_t cmd[6]; int cmdn; int werr, rerr; uint8_t r2;
  uint8_t resp[600]; int rn, rp;   /* cola de salida */
  int app, idle, wrstate, wrn; uint8_t wbuf[514]; uint32_t waddr;
  int ccs; int present; int cdoff; int dead; unsigned long long cdback;
} sd_t;
static sd_t sd[2];

static void sd_q(sd_t *s, uint8_t b) { if (s->rn < (int)sizeof s->resp) s->resp[s->rn++] = b; }
static void sd_cmd(sd_t *s) {
  uint8_t c = s->cmd[0] & 0x3f; uint32_t arg = (s->cmd[1]<<24)|(s->cmd[2]<<16)|(s->cmd[3]<<8)|s->cmd[4];
  s->rn = s->rp = 0; sd_q(s, 0xff);
  if (s->app) { s->app = 0;
    if (c == 41) { s->idle = 0; s->ccs = (arg >> 30) & 1; sd_q(s, 0); return; }
  }
  switch (c) {
  case 0: s->idle = 1; sd_q(s, 1); break;
  case 8: sd_q(s, 1); sd_q(s, 0); sd_q(s, 0); sd_q(s, 1); sd_q(s, s->cmd[4]); break;
  case 55: s->app = 1; sd_q(s, s->idle); break;
  case 58: sd_q(s, s->idle); sd_q(s, s->ccs ? 0xc0 : 0x80); sd_q(s, 0xff); sd_q(s, 0x80); sd_q(s, 0); break;
  case 16: case 59: sd_q(s, s->idle); break;
  case 13: sd_q(s, 0); sd_q(s, s->r2); s->r2 = 0; break;
  case 17: {
    uint32_t blk = s->ccs ? arg : arg / 512; uint8_t b[512];
    if ((long)blk >= s->nblk) { sd_q(s, 0x40); break; }
    if (s->rerr > 0) { s->rerr--; sd_q(s, 0); sd_q(s, 0xff); sd_q(s, 0x04); break; }   /* token de error (ECC) */
    sd_q(s, 0); sd_q(s, 0xff); sd_q(s, 0xff); sd_q(s, 0xfe);
    fseek(s->f, (long)blk * 512, SEEK_SET); if (fread(b, 1, 512, s->f) != 512) memset(b, 0, 512);
    for (int i = 0; i < 512; i++) sd_q(s, b[i]);
    sd_q(s, 0x12); sd_q(s, 0x34); break; }
  case 24: {
    uint32_t blk = s->ccs ? arg : arg / 512;
    if ((long)blk >= s->nblk) { sd_q(s, 0x40); break; }
    s->waddr = blk; s->wrstate = 1; s->wrn = 0; sd_q(s, 0); break; }
  case 25: {                               /* varios bloques: FC datos ... FD */
    uint32_t blk = s->ccs ? arg : arg / 512;
    if ((long)blk >= s->nblk) { sd_q(s, 0x40); break; }
    s->waddr = blk; s->wrstate = 3; s->wrn = 0; sd_q(s, 0); break; }
  default: sd_q(s, 0x04); break;
  }
}
static void sd_byte(sd_t *s, uint8_t b) {   /* byte recibido; prepara el siguiente de salida */
  if (s->wrstate == 1) {                   /* esperando token FE */
    if (b == 0xfe) { s->wrstate = 2; s->wrn = 0; }
  } else if (s->wrstate == 2) {
    s->wbuf[s->wrn++] = b;
    if (s->wrn == 514) {
      if (s->werr > 0) { s->werr--; s->r2 = 0x04; } else {
      fseek(s->f, (long)s->waddr * 512, SEEK_SET); fwrite(s->wbuf, 1, 512, s->f); fflush(s->f); }
      s->wrstate = 0; s->rn = s->rp = 0; sd_q(s, 0xe5); sd_q(s, 0); sd_q(s, 0); sd_q(s, 0xff);
    }
  } else if (s->wrstate == 3) {            /* CMD25: FC = otro bloque, FD = fin */
    if (b == 0xfc) { s->wrstate = 4; s->wrn = 0; }
    else if (b == 0xfd) { s->wrstate = 0; s->rn = s->rp = 0; sd_q(s, 0xff); sd_q(s, 0); sd_q(s, 0); sd_q(s, 0xff); }
  } else if (s->wrstate == 4) {
    s->wbuf[s->wrn++] = b;
    if (s->wrn == 514) {
      if (s->werr > 0) { s->werr--; s->r2 = 0x04; } else if ((long)s->waddr < s->nblk) { fseek(s->f, (long)s->waddr * 512, SEEK_SET); fwrite(s->wbuf, 1, 512, s->f); fflush(s->f); }
      s->waddr++; s->wrstate = 3; s->rn = s->rp = 0; sd_q(s, 0xe5); sd_q(s, 0); sd_q(s, 0); sd_q(s, 0xff);
    }
  } else if (s->cmdn == 0 && (b & 0xc0) == 0x40) { s->cmd[0] = b; s->cmdn = 1; }
  else if (s->cmdn > 0) { s->cmd[s->cmdn++] = b; if (s->cmdn == 6) { s->cmdn = 0; sd_cmd(s); } }
  s->outb = (s->rp < s->rn) ? s->resp[s->rp++] : 0xff;
}
static int spi_cs(void) {          /* tarjeta seleccionada o -1 */
  if (latch64 & 0x04) return 0;
  if (latch64 & 0x08) return 1;
  return -1;
}
static int miso = 1;
static void spi_clock(int mosi) {  /* flanco de subida */
  int c = spi_cs(); if (c < 0 || !sd[c].f || !sd[c].present || sd[c].dead) { miso = 1; return; }
  sd_t *s = &sd[c];
  miso = (s->outb >> (7 - s->bitn)) & 1;
  s->inb = (s->inb << 1) | (mosi & 1);
  if (++s->bitn == 8) { s->bitn = 0; sd_byte(s, s->inb); }
}

/* ------------------------------------------------------------- I2C DS1307 */
static uint8_t rtc[64];
static int i2c_fresh, i2c_on, i2c_bit, i2c_rd, i2c_phase, i2c_ptr, i2c_nack; static uint8_t i2c_sh;
static int sda_out = 1, sda_prev = 1, scl_prev = 1;
static uint8_t bcd(int v) { return ((v / 10) << 4) | (v % 10); }
static int rtc_set = 0; static time_t rtc_base;
static void rtc_now(void) {
  if (rtc_set) return;
  static time_t t0 = 0; if (!t0) t0 = time(NULL);
  time_t t = t0 + (time_t)(cpu.cyc / (mhz * 1e6)); struct tm *m = gmtime(&t);
  rtc[0] = bcd(m->tm_sec); rtc[1] = bcd(m->tm_min); rtc[2] = bcd(m->tm_hour);
  rtc[3] = m->tm_wday + 1; rtc[4] = bcd(m->tm_mday); rtc[5] = bcd(m->tm_mon + 1); rtc[6] = bcd(m->tm_year % 100);
}
/* fases: 0 direccion, 1 puntero, 2 datos */
static void i2c_update(int nscl, int nsda) {
  if (getenv("I2CDBG")) fprintf(stderr, "[i2c scl=%d sda=%d on=%d bit=%d ph=%d out=%d]\n", nscl, nsda, i2c_on, i2c_bit, i2c_phase, sda_out);
  if (scl_prev && nscl && sda_prev && !nsda) {            /* START */
    i2c_on = 1; i2c_fresh = 1; i2c_bit = 0; i2c_rd = 0; i2c_phase = 0; i2c_sh = 0; sda_out = 1; rtc_now();
  } else if (scl_prev && nscl && !sda_prev && nsda) {     /* STOP */
    i2c_on = 0; sda_out = 1;
  } else if (i2c_on && !scl_prev && nscl) {               /* subida */
    if (i2c_bit < 8) { if (!i2c_rd) i2c_sh = (i2c_sh << 1) | nsda; }
    else if (i2c_rd) i2c_nack = nsda;
  } else if (i2c_on && scl_prev && !nscl && i2c_fresh) { i2c_fresh = 0;
  } else if (i2c_on && scl_prev && !nscl) {               /* bajada */
    if (i2c_bit < 8) {
      i2c_bit++;
      if (i2c_rd) { if (i2c_bit < 8) sda_out = (rtc[i2c_ptr] >> (7 - i2c_bit)) & 1; else sda_out = 1; }
      else if (i2c_bit == 8) {
        if (i2c_phase == 0) {
          if ((i2c_sh >> 1) != 0x68) { i2c_on = 0; sda_out = 1; goto done; }
          i2c_rd = i2c_sh & 1; i2c_phase = i2c_rd ? 2 : 1;
        } else if (i2c_phase == 1) { i2c_ptr = i2c_sh & 63; i2c_phase = 2; }
        else { rtc[i2c_ptr] = i2c_sh; if (i2c_ptr < 7) rtc_set = 1; i2c_ptr = (i2c_ptr + 1) & 63; }
        sda_out = 0;                                       /* ACK */
      }
    } else {                                               /* fin del bit de ACK */
      i2c_bit = 0; i2c_sh = 0;
      if (i2c_rd) {
        if (i2c_phase == 2 && sda_out == 0) { sda_out = (rtc[i2c_ptr] >> 7) & 1; i2c_phase = 3; }  /* despues de la direccion */
        else if (i2c_nack) { i2c_on = 0; sda_out = 1; }
        else { i2c_ptr = (i2c_ptr + 1) & 63; sda_out = (rtc[i2c_ptr] >> 7) & 1; }
      } else sda_out = 1;
    }
  }
done:
  scl_prev = nscl; sda_prev = nsda;
}

/* ------------------------------------------------------------- SIO */
typedef struct {
  uint8_t wr[8]; int ptr;
  uint8_t rx[3]; int rxn; int txbusy; unsigned long long txdone;
  int txip, rxip;   /* interrupciones pendientes */
  FILE *out; FILE *script; unsigned long long idle_since; char line[512]; int lp, ll;
  int interactive;
} sio_t;
static sio_t sio[2];  /* 0 = A, 1 = B */
static unsigned long long last_out[2];
static unsigned long long k0, kmax, ksum; static long kn;   /* KLAT=1: ciclos de cada tecla de la SIO A a lo primero que sale */
static char recent[2][256]; static int recn[2]; static char waitfor[2][128];
static unsigned long long quiet = 0; static int endq = 3; static int tracesys = 0;
static int ius_sio = 0, ius_ctc = -1;

static long overruns[2], rxoff[2]; static volatile int stopreq; static unsigned long long lat_since, lat_max; static int lat_pc, lat_pc0, lat_pg, lat_pg0;
static void on_term(int s) { (void)s; stopreq = 1; }
static void sio_rx(sio_t *s, uint8_t c) { if (s == &sio[0] && !k0) k0 = cpu.cyc; if (!(s->wr[3] & 1)) { rxoff[s - sio]++; return; } if (s->rxn < 3) s->rx[s->rxn++] = c; else { overruns[s - sio]++; if (getenv("DILOG")) fprintf(stderr, "[ovr ch%d PC=%04X pg0=%02X iff=%d di_desde=%04X hace %llu]\n", (int)(s - sio), cpu.pc, pg[0], cpu.iff1, dpc, cpu.iff1 ? 0ULL : cpu.cyc - d0); } }
static uint8_t sio_vec(void) {
  /* prioridad: A rx, A tx, B rx, B tx */
  uint8_t base = sio[1].wr[2]; int sav = sio[1].wr[1] & 4; int code;
  if (sio[0].rxip) code = 6; else if (sio[0].txip) code = 4; else if (sio[1].rxip) code = 2; else code = 0;
  return sav ? ((base & 0xf1) | (code << 1)) : base;
}
static void sio_eval(sio_t *s) {
  s->rxip = (s->rxn > 0) && (s->wr[1] & 0x18);
}

/* ------------------------------------------------------------- CTC */
typedef struct { uint8_t ctl, tc; int waittc; long long cnt; int ip; } ctc_t;
static ctc_t ctc[4]; static uint8_t ctcvec;

/* ------------------------------------------------------------- puertos */
static int z80test_fe = -1;
static uint8_t pin(z80 *z, uint8_t p) {
  /* Z80TEST=1: el puerto FEh devuelve BFh como el teclado del Spectrum, para
     que corran las pruebas de IN de z80test (Patrik Rak) */
  if (z80test_fe < 0) z80test_fe = getenv("Z80TEST") != NULL;
  if (z80test_fe && p == 0xFE) return 0xBF;
  switch (p) {
  case 0x40: case 0x41: case 0x42: case 0x43: { ctc_t *c = &ctc[p & 3]; long long pre = (c->ctl & 0x20) ? 256 : 16; return c->tc ? (uint8_t)((c->cnt / pre) & 0xff) : 0; }
  case 0x64: case 0x65: {
    uint8_t v = 0;
    v |= miso & 1;
    int sda = ((latch64 & 2) ? 1 : 0) && sda_out;
    v |= sda << 1;
    for (int q = 0; q < 2; q++) if (sd[q].cdback && cpu.cyc >= sd[q].cdback) { sd[q].cdoff = 0; sd[q].cdback = 0; }
    if (sd[0].f && sd[0].present && !sd[0].cdoff) v |= 0x08; if (sd[1].f && sd[1].present && !sd[1].cdoff) v |= 0x10;
    return v; }
  case 0x80: case 0x81: { sio_t *s = &sio[p == 0x81 ? 0 : 1]; uint8_t c = 0;
    if (s->rxn) { c = s->rx[0]; memmove(s->rx, s->rx + 1, 2); s->rxn--; if (tracesys) fprintf(stderr, "<rx %02X>", c); }
    sio_eval(s); return c; }
  case 0x82: case 0x83: { sio_t *s = &sio[p == 0x83 ? 0 : 1]; int r = s->ptr; s->ptr = 0;
    if (r == 0) return (s->rxn ? 1 : 0) | (s->txbusy ? 0 : 4) | 0x20 | 0x08;
    if (r == 1) return 1;
    if (r == 2) return sio_vec();
    return 0; }
  }
  return 0xff;
}
static void pout(z80 *z, uint8_t p, uint8_t v) {
  switch (p) {
  case 0x60: case 0x61: case 0x62: case 0x63: pg[p & 3] = v; break;
  case 0x64: case 0x65: {
    latch64 = v; int nscl = p & 1; int nsda = (v >> 1) & 1;
    scl = nscl; i2c_update(nscl, nsda); break; }
  case 0x68: break;                         /* SCLK bajo, MOSI = D0 */
  case 0x69: spi_clock(v & 1); break;       /* SCLK alto */
  case 0x6a: case 0x6b: break;
  case 0x40: case 0x41: case 0x42: case 0x43: { ctc_t *c = &ctc[p & 3];
    if (c->waittc) { c->tc = v; c->waittc = 0; c->ctl &= ~2; c->cnt = (long long)((c->ctl & 0x20) ? 256 : 16) * (v ? v : 256); break; }
    if (v & 1) { c->ctl = v; if (v & 4) c->waittc = 1; if (v & 2) { c->tc = 0; c->cnt = 0; } }
    else if ((p & 3) == 0) ctcvec = v & 0xf8;
    break; }
  case 0x80: case 0x81: { sio_t *s = &sio[p == 0x81 ? 0 : 1];
    if (!(s->wr[5] & 8)) { static int w = 0; if (!w++) fprintf(stderr, "[zemu: SIO %c sin transmisor (WR5=%02X)]", 'A' + (int)(s - sio), s->wr[5]); }
    if (s == &sio[1] && ptyfd >= 0) { if (write(ptyfd, &v, 1) < 0) {} } else if (s->out) { fputc(v, s->out); fflush(s->out); }
    { int ch = s - sio; if (recn[ch] < 255) recent[ch][recn[ch]++] = v; else { memmove(recent[ch], recent[ch]+1, 254); recent[ch][254] = v; } recent[ch][recn[ch]] = 0; }
    last_out[s - sio] = cpu.cyc; if (s == &sio[0] && k0) { unsigned long long l = cpu.cyc - k0; k0 = 0; ksum += l; kn++; if (l > kmax) kmax = l; } if (tracesys) fprintf(stderr, "{tx%d %02X pc=%04X}", (int)(s-sio), v, cpu.pc);
    s->txbusy = 1; s->txip = 0; s->txdone = cpu.cyc + (unsigned long long)(10.0 * mhz * 1e6 / 115200.0);
    break; }
  case 0x82: case 0x83: { sio_t *s = &sio[p == 0x83 ? 0 : 1];
    if (s->ptr == 0) { s->ptr = v & 7; int cmd = (v >> 3) & 7;
      if (cmd == 5) s->txip = 0;              /* reset tx int pending */
      if (cmd == 3) { memset(s->wr, 0, sizeof s->wr); s->rxn = 0; s->txip = 0; }
      if (cmd == 7) { if (s == &sio[0]) ius_sio = 0; }  /* return from int (canal A) */
    } else { if (getenv("PTYDBG") && s == &sio[1] && s->ptr == 5) fprintf(stderr, "[WR5B=%02X pc=%04X]", v, cpu.pc); s->wr[s->ptr] = v; s->ptr = 0; }
    sio_eval(s); break; }
  }
}

/* ------------------------------------------------------------- entrada */
static struct termios oldt; static int raw = 0;
static void restore(void) { if (raw) tcsetattr(0, TCSANOW, &oldt); }
static unsigned long long waituntil[2];
static int script_feed(sio_t *s, int ch) {
  if (!s->script) return 0;
  if (cpu.cyc < waituntil[ch]) return 1;
  if (s->lp < s->ll) { if (s->rxn == 0 && !(s->wr[5] & 2) == 0) {} if (s->rxn < 1) { sio_rx(s, s->line[s->lp++]); sio_eval(s); } return 1; }
  if (waitfor[ch][0]) {
    for (int k = 0; k < recn[ch]; k++) if (recent[ch][k] == 0) recent[ch][k] = ' ';
    if (!strstr(recent[ch], waitfor[ch])) return 1;
    waitfor[ch][0] = 0; recn[ch] = 0; recent[ch][0] = 0;
  } else if (cpu.cyc - last_out[ch] < quiet || cpu.cyc - s->idle_since < quiet) {
    /* "~~texto" despues de una linea: espera el texto enseguida, sin esperar
       a que la salida se calme (para mandar una tecla mientras un programa escribe) */
    long pos = ftell(s->script); int c1 = fgetc(s->script), c2 = fgetc(s->script);
    fseek(s->script, pos, SEEK_SET);
    if (c1 != '~' || c2 != '~') return 1;
  }
  if (!fgets(s->line, sizeof s->line, s->script)) { fclose(s->script); s->script = NULL; return 0; }
  if (s->line[0] == '!') { int n = s->line[strlen(s->line)-2] - '0'; if (n < 0 || n > 1) n = 0;
    if (!strncmp(s->line, "!wait", 5)) waituntil[ch] = cpu.cyc + (unsigned long long)(atof(s->line + 5) * mhz * 1000);  /* !wait ms */
    else if (!strncmp(s->line, "!eject", 6)) sd[n].present = 0;
    /* !cdoff n / !cdon n: solo el contacto de deteccion (la tarjeta sigue respondiendo);
       !dead n / !alive n: la tarjeta deja de responder y vuelve sin iniciar (el contacto sigue) */
    else if (!strncmp(s->line, "!cdoff", 6)) sd[n].cdoff = 1;
    else if (!strncmp(s->line, "!cdon", 5)) sd[n].cdoff = 0;
    else if (!strncmp(s->line, "!blip", 5)) { /* !blip n ms: el contacto se abre ms milisegundos */
      int bn = s->line[6] - '0'; if (bn < 0 || bn > 1) bn = 0;
      sd[bn].cdoff = 1; sd[bn].cdback = cpu.cyc + (unsigned long long)(atof(s->line + 8) * mhz * 1000); }
    /* !werr n k / !rerr n k: los k bloques siguientes no se graban (la tarjeta los acepta y
       lo dice solo en la CMD13) / no se leen (token de error) */
    else if (!strncmp(s->line, "!werr", 5) || !strncmp(s->line, "!rerr", 5)) { int bn = s->line[6] - '0'; if (bn < 0 || bn > 1) bn = 0;
      if (s->line[1] == 'w') sd[bn].werr = atoi(s->line + 8); else sd[bn].rerr = atoi(s->line + 8); }
    else if (!strncmp(s->line, "!dead", 5)) sd[n].dead = 1;
    if (!strncmp(s->line, "!alive", 6)) { sd[n].dead = 0; sd[n].idle = 1; sd[n].ccs = 0; sd[n].cmdn = 0; sd[n].wrstate = 0; sd[n].bitn = 0; }
    if (!strncmp(s->line, "!insert", 7)) { sd[n].present = 1; sd[n].idle = 1; sd[n].ccs = 0; sd[n].cmdn = 0; sd[n].wrstate = 0; sd[n].bitn = 0; }
    s->ll = s->lp = 0; return 1; }
  if (s->line[0] == '~') { int L = strlen(s->line); if (L && s->line[L-1] == '\n') s->line[--L] = 0; strncpy(waitfor[ch], s->line + (s->line[1] == '~' ? 2 : 1), 127); s->ll = s->lp = 0; return 1; }
  recn[ch] = 0; recent[ch][0] = 0;
  s->ll = strlen(s->line); if (s->ll && s->line[s->ll-1] == '\n') s->line[s->ll-1] = '\r';
  /* \e -> ESC, \xHH */
  char t[512]; int j = 0;
  for (int i = 0; i < s->ll; i++) {
    if (s->line[i] == '\\' && i + 1 < s->ll) {
      if (s->line[i+1] == 'e') { t[j++] = 27; i++; continue; }
      if (s->line[i+1] == 'n') { s->ll = j; goto done; }   /* \n al final: sin CR */
      if (s->line[i+1] == 'x' && i + 3 < s->ll) { char h[3] = {s->line[i+2], s->line[i+3], 0}; t[j++] = strtol(h, 0, 16); i += 3; continue; }
    }
    t[j++] = s->line[i];
  }
done:
  memcpy(s->line, t, j); s->ll = j; s->lp = 0; s->idle_since = cpu.cyc;
  return 1;
}

static void dumpall(void);
static unsigned prof[65536], profua[65536]; static unsigned profu, profi; static int doprof;
static int kstk, ksmin[12];   /* KSTK=1: lo menos que quedo libre en la pila del nucleo de cada proceso */
static long long now_us(void) { struct timeval tv; gettimeofday(&tv, 0); return tv.tv_sec * 1000000LL + tv.tv_usec; }

int main(int argc, char **argv) {
  const char *fl = NULL, *sd0 = NULL, *sd1 = NULL, *scA = NULL, *scB = NULL; int rt = 0, xpg = 0; double qms = 400;
  for (int i = 1; i < argc; i++) {
    if (argv[i][0] != '-') { fl = argv[i]; continue; }
    char o = argv[i][1]; const char *a = (i + 1 < argc) ? argv[i+1] : "";
    switch (o) {
    case 's': sd0 = a; i++; break; case 'S': sd1 = a; i++; break;
    case 'i': scA = a; i++; break; case 'b': scB = a; i++; break;
    case 'c': maxcyc = strtoull(a, 0, 0); i++; break;
    case 'x': xpg = atoi(a); i++; break;
    case 'q': qms = atof(a); i++; break;
    case 'm': mhz = atof(a); i++; break;
    case 'E': endq = atoi(a); i++; break;
    case 'r': rt = 1; break;
    case 'P': { int sl; char nm[64]; if (openpty(&ptyfd, &sl, nm, NULL, NULL) == 0) { struct termios t; tcgetattr(sl, &t); cfmakeraw(&t); tcsetattr(sl, TCSANOW, &t); tcgetattr(ptyfd, &t); cfmakeraw(&t); tcsetattr(ptyfd, TCSANOW, &t); fcntl(ptyfd, F_SETFL, O_NONBLOCK); FILE *pf = fopen(a, "w"); fprintf(pf, "%s\n", nm); fclose(pf); } i++; break; }
    }
  }
  if (!fl) { fprintf(stderr, "uso: zemu flash.bin [-s sd0.img] [-i guion] [-c ciclos] [-r]\n"); return 1; }
  FILE *f = fopen(fl, "rb"); if (!f) { perror(fl); return 1; }
  memset(flash, 0xff, sizeof flash); fread(flash, 1, sizeof flash, f); fclose(f);
  nram_pages = 32 + xpg; ram = calloc(nram_pages, 16384);
  for (int i = 0; i < nram_pages * 16384; i++) ram[i] = rand();
  const char *sdn[2] = {sd0, sd1};
  for (int i = 0; i < 2; i++) if (sdn[i]) { sd[i].f = fopen(sdn[i], "r+b"); if (!sd[i].f) { perror(sdn[i]); return 1; }
    fseek(sd[i].f, 0, SEEK_END); sd[i].nblk = ftell(sd[i].f) / 512; sd[i].outb = 0xff; sd[i].present = 1; }
  memset(rtc + 8, 0, 56);
  quiet = (unsigned long long)(qms * 1000.0 * mhz);
  sio[0].out = stdout; sio[1].out = fopen("siob.out", "w");
  if (scA) sio[0].script = fopen(scA, "r");
  if (scB) sio[1].script = fopen(scB, "r");
  int inter = !scA && isatty(0);
  if (inter) { tcgetattr(0, &oldt); struct termios t = oldt; cfmakeraw(&t); tcsetattr(0, TCSANOW, &t); raw = 1; atexit(restore);
    fcntl(0, F_SETFL, O_NONBLOCK); rt = 1; }

  noflow = getenv("NOFLOW") != NULL; signal(SIGTERM, on_term); tracesys = getenv("TRACESYS") != NULL; doprof = getenv("PROF") != NULL; kstk = getenv("KSTK") != NULL; for (int i = 0; i < 12; i++) ksmin[i] = 256;
  z80_init(&cpu); cpu.read_byte = rd; cpu.write_byte = wr; cpu.port_in = pin; cpu.port_out = pout;
  long long t0 = now_us(); unsigned long long lastpoll = 0;
  unsigned long long prev = 0;
  for (;;) {
    { /* DILOG */ static long dth = -1; static int was = 1;
      if (dth < 0) { const char *e = getenv("DILOG"); dth = e ? atol(e) : 0; }
      if (dth) { if (was && !cpu.iff1) { d0 = cpu.cyc; dpc = cpu.pc; dpg = pg[0]; }
        if (!was && cpu.iff1 && (long)(cpu.cyc - d0) > dth) fprintf(stderr, "[di %llu PC=%04X pg0=%02X -> PC=%04X pg0=%02X]\n", cpu.cyc - d0, dpc, dpg, cpu.pc, pg[0]);
        was = cpu.iff1; } }
    if (sio[1].rxip && !lat_since) { lat_since = cpu.cyc; lat_pc0 = cpu.pc; lat_pg0 = pg[0]; }
    /* interrupciones: SIO antes que CTC (cadena) */
    if (cpu.iff1 && !cpu.iff_delay && !cpu.int_pending && cpu.interrupt_mode == 2) {
      int sreq = sio[0].rxip || sio[0].txip || sio[1].rxip || sio[1].txip;
      if (sreq && !ius_sio) { if (lat_since) { unsigned long long l = cpu.cyc - lat_since; if (l > lat_max) { lat_max = l; lat_pc = lat_pc0; lat_pg = lat_pg0; } { static long th = -1; if (th < 0) { const char *e = getenv("LATLOG"); th = e ? atol(e) : 0; } if (th && (long)l > th) fprintf(stderr, "[lat %llu PC=%04X pg0=%02X -> PC=%04X pg0=%02X]\n", l, lat_pc0, lat_pg0, cpu.pc, pg[0]); } lat_since = 0; } z80_gen_int(&cpu, sio_vec()); ius_sio = 1; }
      else if (!ius_sio && ius_ctc < 0) {
        for (int i = 0; i < 4; i++) if (ctc[i].ip) { ctc[i].ip = 0; ius_ctc = i; z80_gen_int(&cpu, ctcvec | (i << 1)); break; }
      }
    }
    /* RETI */
    uint16_t pc = cpu.pc;
    if (tracesys && (latch64&1) && pg[0] >= 0x20) { if (pc == 0xFC06) { int de = cpu.d<<8|cpu.e; if (cpu.c == 49) fprintf(stderr, "[bdos 49 off=%02X op=%02X val=%02X%02X]", rd(0,de), rd(0,de+1), rd(0,de+3), rd(0,de+2)); else if (cpu.c == 50) fprintf(stderr, "[bdos 50 fn=%d a=%02X bc=%02X%02X de=%02X%02X hl=%02X%02X]", rd(0,de), rd(0,de+1), rd(0,de+3), rd(0,de+2), rd(0,de+5), rd(0,de+4), rd(0,de+7), rd(0,de+6)); else fprintf(stderr, "[bdos %d e=%02X de=%04X]", cpu.c, cpu.e, de); } else if (pc >= 0xFF00 && pc < 0xFF63 && pc % 3 == 0) fprintf(stderr, "[bios %d c=%02X bc=%04X hl=%04X sp=%04X ret=%04X]", (pc - 0xFF00) / 3, cpu.c, cpu.b<<8|cpu.c, cpu.h<<8|cpu.l, cpu.sp, rd(0,cpu.sp)|rd(0,cpu.sp+1)<<8); }
    if (tracesys && pc == 0xFC2C && getenv("TRACERET")) fprintf(stderr, "[ret %04X]", cpu.h<<8|cpu.l);
    { static int bpg = -2, bpc; if (bpg == -2) { const char *b = getenv("BRK"); bpg = -1; if (b) sscanf(b, "%x:%x", &bpg, &bpc); }
      if (bpg >= 0 && pc == bpc && (pg[0] == bpg || bpg == 0xFF)) { fprintf(stderr, "[brk %02X:%04X a=%02X bc=%04X de=%04X hl=%04X ix=%04X iy=%04X]\n", pg[0], pc, cpu.a, cpu.b<<8|cpu.c, cpu.d<<8|cpu.e, cpu.h<<8|cpu.l, cpu.ix, cpu.iy);
        fprintf(stderr, "[sp %04X:", cpu.sp); for (int k = 0; k < 16; k++) fprintf(stderr, " %02X", rd(0, (cpu.sp + k) & 0xFFFF)); fprintf(stderr, "]\n");
        const char *m = getenv("BRKM"); if (m) { unsigned ma = strtoul(m, 0, 16); fprintf(stderr, "[mem %04X:", ma); for (int k = 0; k < 32; k++) fprintf(stderr, " %02X", rd(0, (ma + k) & 0xFFFF)); fprintf(stderr, "]\n"); } } }
    int isreti = rd(0, pc) == 0xed && rd(0, pc + 1) == 0x4d;
    z80_step(&cpu);
    if (kstk && pg[1] == 0x20 && cpu.sp > 0x4000 && cpu.sp <= 0x4C00) { int k = (cpu.sp - 0x4001) >> 8, l = cpu.sp - 0x4000 - k * 256; if (l < ksmin[k]) ksmin[k] = l; }
    if (isreti) { if (ius_sio) ius_sio = 0; else ius_ctc = -1; }
    unsigned long long d = cpu.cyc - prev; prev = cpu.cyc;
    if (doprof) { if ((latch64&1) && pg[0] == 0 && pc < 0x4000) prof[pc] += d; else if (pc >= 0xFC00) prof[pc] += d; else { profu += d; profua[pc] += d; } }
    /* CTC */
    for (int i = 0; i < 4; i++) { ctc_t *c = &ctc[i];
      if (!c->tc || (c->ctl & 0x40) || (c->ctl & 2)) continue;
      c->cnt -= d;
      if (c->cnt <= 0) { c->cnt += (long long)((c->ctl & 0x20) ? 256 : 16) * c->tc; if (c->ctl & 0x80) c->ip = 1; }
    }
    /* SIO tx */
    for (int i = 0; i < 2; i++) { sio_t *s = &sio[i];
      if (s->txbusy && cpu.cyc >= s->txdone) { s->txbusy = 0; if (s->wr[1] & 2) s->txip = 1; } }
    { static int dbg=0; if (ptyfd>=0 && getenv("PTYDBG") && ++dbg % 2000000 == 0) fprintf(stderr, "[pty rxn=%d wr5=%02X]", sio[1].rxn, sio[1].wr[5]); }
    if (ptyfd >= 0 && cpu.cyc >= ptynext && (noflow || (sio[1].rxn < 3 && (sio[1].wr[5] & 2)))) {
      unsigned char c; if (read(ptyfd, &c, 1) == 1) { sio_rx(&sio[1], c); sio_eval(&sio[1]); { static double bd = 0; if (!bd) { const char *e = getenv("PTYBAUD"); bd = e ? atof(e) : 115200.0; } ptynext = cpu.cyc + (unsigned long long)(10.0 * mhz * 1e6 / bd); } }
      else ptynext = cpu.cyc + 2000;
    }
    /* entrada: un caracter cada ~1 ms emulado como mucho */
    if (cpu.cyc - lastpoll > (unsigned long long)(mhz * 1000)) {
      lastpoll = cpu.cyc;
      { static double de = -1; if (de < 0) { const char *e = getenv("DUMPEVERY"); de = e ? atof(e) : 0; }
        static unsigned long long nd = 0; if (de > 0 && cpu.cyc >= nd) { nd = cpu.cyc + (unsigned long long)(de * mhz * 1e6); dumpall(); } }
      for (int i = 0; i < 2; i++) if (sio[i].script) script_feed(&sio[i], i);
      if (inter && sio[0].rxn < 3) { unsigned char c; if (read(0, &c, 1) == 1) { if (c == 0x1d) break; sio_rx(&sio[0], c); sio_eval(&sio[0]); } }
      if (rt) { long long want = (long long)(cpu.cyc / mhz); long long el = now_us() - t0; if (want > el) usleep(want - el); }
      if (scA && !sio[0].script && cpu.cyc - last_out[0] > quiet * endq) break;
    }
    if (maxcyc && cpu.cyc >= maxcyc) break;
    if (stopreq) break;
  }
  dumpall();
  if (doprof) { FILE *pf = fopen("prof.out", "w"); fprintf(pf, "user %u\n", profu); for (int i = 0; i < 65536; i++) if (prof[i]) fprintf(pf, "%04X %u\n", i, prof[i]); for (int i = 0; i < 65536; i++) if (profua[i]) fprintf(pf, "u%04X %u\n", i, profua[i]); fclose(pf);
    pf = fopen("profu.out", "w"); for (int i = 0; i < 65536; i++) if (profua[i]) fprintf(pf, "%04X %u\n", i, profua[i]); fclose(pf); }
  fprintf(stderr, "\n[zemu] %.2f s emulados, PC=%04X pg0=%02X\n", cpu.cyc / (mhz * 1e6), cpu.pc, pg[0]);
  if (kstk) { fprintf(stderr, "[zemu] pila del nucleo, bytes libres:"); for (int i = 0; i < 12; i++) fprintf(stderr, " %d", ksmin[i]); fprintf(stderr, "\n"); }
  if (kn && getenv("KLAT")) fprintf(stderr, "[zemu] tecla -> eco: %.1f ms en promedio, %.1f ms maximo (%ld)\n", ksum / (mhz * 1000.0) / kn, kmax / (mhz * 1000.0), kn);
  if (lat_max) fprintf(stderr, "[zemu] SIO B: espera maxima %llu ciclos, empezo en PC=%04X pg0=%02X\n", lat_max, lat_pc, lat_pg);
  if (overruns[0] || overruns[1]) fprintf(stderr, "[zemu] SIO desbordes: A %ld, B %ld\n", overruns[0], overruns[1]);
  return 0;
}
static void dumpall(void) {
  if (getenv("DUMP")) {
    for (int i = 0; i < 12; i++) { uint8_t *e = &ram[0x0C00 + i*64]; if (!e[0]) continue;
      fprintf(stderr, "proc %d: st=%d pid=%d ppid=%d sp=%04X map=%02X %02X %02X %02X chan=%04X tty=%d flags=%02X\n", i, e[0], e[1], e[2], e[3]|e[4]<<8, e[5],e[6],e[7],e[8], e[10]|e[11]<<8, e[12], e[22]); }
    { const char *dm = getenv("DUMPMEM"); if (dm) { unsigned pgn, off, len; if (sscanf(dm, "%x:%x:%x", &pgn, &off, &len) == 3) { fprintf(stderr, "mem %02X:%04X:", pgn, off);
      for (unsigned k = 0; k < len; k++) fprintf(stderr, "%02X", ram[((pgn - 0x20) << 14) + off + k]); fprintf(stderr, "\n"); } } }
    uint8_t *v = &ram[0x1800]; fprintf(stderr, "CURP=%04X KW2=%02X TICKS=%d PC=%04X t=%.1f\n", v[0]|v[1]<<8, v[2], v[3]|v[4]<<8, cpu.pc, cpu.cyc/(mhz*1e6));
  }
}
