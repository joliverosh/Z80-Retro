/* zcov4.c - parte de ZCALC que se carga de ZCALC.OVL: la ayuda y la pantalla de presentacion
   (C) OLIVEROS 2026 */
/* mk: --max-allocs-per-node 200000 */
#include "zcalc.h"

static void help(void)
{
    pstr(CLS SHOW
        "ZCALC " VERSION "                                                   (C) OLIVEROS 2026\n\n"
        " Arrows (^E ^X ^S ^D) move  PgUp/PgDn (^R ^C)  Home: A1  > go to  ! recalc\n"
        " ^L redraw  ^U undo  ^F find  ^T sum the numbers above  ; other window\n"
        " A digit . + - ( @ = starts a number or formula; the rest is a label (\" forces\n"
        " it). Enter or an arrow stores; ESC cancels; arrows after an operator point.\n"
        "\n"
        " Formulas: + - * / ^ & (joins texts) = <> < > <= >=  A1 $A$1 A1:B5 names \"text\"\n"
        "  @SUM @AVG @MIN @MAX @COUNT @LOOKUP @ABS @INT @ROUND @SQRT @MOD @IF @AND @OR\n"
        "  @NOT @PI @NA @ERROR @ISNA @ISERROR @SIN @COS @TAN @ATAN @LN @LOG @EXP\n"
        "  @PMT(rate,n,pv) @PV(rate,n,pmt) @FV(rate,n,pmt) @NPV(rate,..) @IRR(guess,..)\n"
        "  @DATE(y,m,d) @TODAY @NOW @YEAR @MONTH @DAY @LEFT(s,n) @RIGHT @MID(s,i,n) @LEN\n"
        "  @UPPER @LOWER @PROPER @TRIM @VALUE @STRING(x,d) @FIND(s,t) @REPEAT(s,n)\n"
        "  @CHAR @CODE @EXACT @ISSTR @ISNUM\n"
        "\n"
        " /A about  /B blank  /C clear  /D delete row/col  /E edit  /F format, width\n"
        " /G global  /I insert  /K copy  /V paste  /L lock  /M move  /N names  /O sort\n"
        " /P print  /R replicate  /S load, save, CSV, 1-2-3 .WKS, quit  /T titles\n"
        " /U tools (sum, fill, goal seek, audit)  /W windows  /X bar chart  /- repeat a label  /Q quit\n"
        " Numbers have 9 decimal digits (money adds up exactly).  "
"Any key: more.");
    getk();
    pstr(CLS "More functions\n\n"
        " @SUMIF(range,test[,sum range])  @COUNTIF(range,test)  @AVGIF(range,test[,range])\n"
        "    test: a value, or text like \">100\" \"<>0\" \"Cali\" \"C*\" (* any text, ? a letter)\n"
        " @XLOOKUP(x,look in,return[,if none])\n"
        " @VLOOKUP(x,range,column[,0: exact])  @HLOOKUP(x,range,row[,0])  from 1\n"
        " @INDEX(range,row[,column])  @CHOOSE(n,v1,v2,..)  @IFERROR(x,other)\n"
        " @SUMPRODUCT(range,range,..)  @STD(list)  @STDS(list) of a sample\n"
        " @EDATE(date,months)  @EOMONTH(date,months)  @WEEKDAY(date) 1: Sunday\n"
        " @HOUR(time)  @MINUTE(time)\n"
        " @RATE(fv,pv,n)  @TERM(pmt,rate,fv)  @SLN(cost,salvage,life)\n"
        "\n"
        " /US or ^T  writes the @SUM of the numbers above, or to the left\n"
        " /UF  fills a range: numbers, months, days, or text ending in a number\n"
        " /UG  finds the value of a cell that gives a formula the result you want\n"
        " /UA  lists the cells a formula uses, the formulas that use a cell, and\n"
        "      the formulas in a circular reference (CIRC at the top)\n\n"
        "Press any key.");
    getk();
    pstr(HIDE CLS);
    dirty = 1;
}
/* /A: acerca de ZCALC */
static void about(void)
{
    pstr(CLS INV
        ESC "[9;20H  ZCALC " VERSION "                             "
        ESC "[10;20H  Spreadsheet for CP/M 2.2, CP/M 3      "
        ESC "[11;20H  and MP/M II on the Z80-Retro          "
        ESC "[13;20H  (C) OLIVEROS 2026                     "
        ESC "[15;20H  ");
    pu(hfree, 5);
    pstr(" bytes free for cells           " NORM ESC "[18;20HPress any key.");
    getk();
    pstr(CLS);
    dirty = 1;
}

void ovl_entry(uint8_t op)
{
    if (op == 1) help(); else about();
}
