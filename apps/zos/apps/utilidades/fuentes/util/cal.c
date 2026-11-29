/* CAL - calendario
   CAL              el mes de hoy (con el reloj de ZOS, MP/M o CP/M 3)
   CAL anno         el anno entero      CAL mes anno    un mes
   Hoy sale resaltado en la pantalla.   (C) OLIVEROS 2026 */
#include "u.h"
static const char *const mname[12] = { "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December" };
static uint16_t ty; static uint8_t tm, td;   /* hoy (0: no se sabe) */
static uint8_t hl;                            /* resaltar */

static uint8_t leap(uint16_t y) { return (y % 4 == 0 && y % 100 != 0) || y % 400 == 0; }
static uint8_t mdays(uint8_t m, uint16_t y) { static const uint8_t d[12] = { 31,28,31,30,31,30,31,31,30,31,30,31 }; return m == 2 && leap(y) ? 29 : d[m - 1]; }
/* 0 = domingo (Sakamoto) */
static uint8_t dow(uint16_t y, uint8_t m, uint8_t d)
{
    static const uint8_t t[12] = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 };
    if (m < 3) y--;
    return (y + y / 4 - y / 100 + y / 400 + t[m - 1] + d) % 7;
}

static void ystr(char *p, uint16_t y)          /* el anno sin ceros a la izquierda */
{
    char b[6], *q = b + 5;
    *q = 0;
    do { *--q = '0' + y % 10; y /= 10; } while (y);
    strcpy(p, q);
}
/* una fila (0-7) de un mes: 20 columnas en lb (sin el 0 final) */
static char lb[3][24];
static uint8_t hlpos[3];                      /* columna de hoy + 1 en esta fila */
static void row(uint8_t k, uint8_t m, uint16_t y, uint8_t r, uint8_t title_year)
{
    char *b = lb[k];
    uint8_t i;
    memset(b, ' ', 20); b[20] = 0;
    hlpos[k] = 0;
    if (r == 0) {
        char t[24]; uint8_t n;
        strcpy(t, mname[m - 1]);
        if (title_year) { char *p = t + strlen(t); *p++ = ' '; ystr(p, y); }
        n = strlen(t);
        memcpy(b + (20 - n) / 2, t, n);
        return;
    }
    if (r == 1) { memcpy(b, "Su Mo Tu We Th Fr Sa", 20); return; }
    {
        int8_t d = (r - 2) * 7 - dow(y, m, 1) + 1;
        for (i = 0; i < 7; i++, d++) {
            if (d >= 1 && d <= (int8_t)mdays(m, y)) {
                if (d >= 10) b[i * 3] = '0' + d / 10;
                b[i * 3 + 1] = '0' + d % 10;
                if (hl && y == ty && m == tm && d == td) hlpos[k] = i * 3 + 1;
            }
        }
    }
}
static void put(uint8_t k, uint8_t trim)
{
    char *b = lb[k];
    uint8_t n = 20, i;
    if (trim) while (n && b[n - 1] == ' ') n--;
    for (i = 0; i < n; i++) {
        if (hlpos[k] && i == hlpos[k] - 1) pstr("\x1b[7m");
        putch(b[i]);
        if (hlpos[k] && i == hlpos[k]) pstr("\x1b[0m");
    }
}
static void month(uint8_t m, uint16_t y)
{
    uint8_t r;
    for (r = 0; r < 8; r++) { row(0, m, y, r, 1); put(0, 1); u_nl(); }
}
static void year(uint16_t y)
{
    uint8_t q, r, k;
    char t[8];
    ystr(t, y);
    for (k = 0; k < 32 - strlen(t) / 2; k++) putch(' ');
    pstr(t); u_nl(); u_nl();
    for (q = 0; q < 4; q++) {
        for (r = 0; r < 8; r++) {
            for (k = 0; k < 3; k++) row(k, q * 3 + k + 1, y, r, 0);
            for (k = 0; k < 3; k++) { put(k, k == 2); if (k < 2) pstr("  "); }
            u_nl();
        }
    }
}

#ifdef __SDCC
static void today(void)
{
    static uint8_t b[128];
    if (iszos()) {
        bdos(26, (uint16_t)b);
        if (bdos(0xD7, 0) == 0xFFFF) return;
        td = bcd(b[4] & 0x3F); tm = bcd(b[5] & 0x1F); ty = 2000 + bcd(b[6]);
    } else if (ismpm()) {
        TOD t; uint16_t y; uint8_t m, d;
        gettod(&t);
        ymd(t.day, &y, &m, &d); ty = y; tm = m; td = d;
    } else if ((bdos(12, 0) & 0xFF) >= 0x30) {
        TOD t; uint16_t y; uint8_t m, d;
        bdos(105, (uint16_t)&t);
        ymd(t.day, &y, &m, &d); ty = y; tm = m; td = d;
    }
}
#else
#include <time.h>
static void today(void) { time_t n = time(0); struct tm *t = localtime(&n); ty = t->tm_year + 1900; tm = t->tm_mon + 1; td = t->tm_mday; }
#endif

void umain(void)
{
    today();
#ifdef __SDCC
    hl = !(zredir() & 1);
#endif
    if (tm && (tm < 1 || tm > 12)) tm = 0;
    if (uargc == 0) {
        if (!tm) { pstr("No clock here: CAL month year, or CAL year\n"); return; }
        month(tm, ty);
    } else if (uargc == 1) {
        uint16_t y = atou(uargv[0]);
        if (y < 1 || y > 9999) { pstr("Usage: CAL [[month] year]   (year 1-9999)\n"); return; }
        year(y);
    } else {
        uint16_t m = atou(uargv[0]), y = atou(uargv[1]);
        if (m < 1 || m > 12 || y < 1 || y > 9999) { pstr("Usage: CAL [[month] year]   (year 1-9999)\n"); return; }
        month(m, y);
    }
}
