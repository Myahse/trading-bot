//+------------------------------------------------------------------+
//|                                                 TradeBotView.mqh |
//|  What TradeBot draws on the chart: zones, trendlines, order      |
//|  blocks, the setup (entry, stop, target), the panel and alerts.  |
//|  Shared by the EA (TradeBot.mq5) and the display-only indicator  |
//|  (TradeBotView.mq5). Include it after TradeBotCore.mqh and after |
//|  these are declared: the Display/Alerts inputs (InpDraw,         |
//|  InpPanel, InpFullDetail, InpAlertPopup, InpAlertPush) and the   |
//|  setup state (armed, armedSig, armedBarsLeft, lastNote).         |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| Drawing and panel                                                |
//+------------------------------------------------------------------+
void Rect(string name, datetime t1, double p1, datetime t2, double p2, color clr, bool fill, int width)
  {
   ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FILL, fill);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
  }

void Segment(string name, datetime t1, double p1, datetime t2, double p2, color clr, int width, ENUM_LINE_STYLE style, bool ray)
  {
   ObjectCreate(0, name, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, ray);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
  }

void Text(string name, datetime t, double p, string txt, color clr, ENUM_ANCHOR_POINT anchor, int size = 7, string font = "Arial")
  {
   ObjectCreate(0, name, OBJ_TEXT, 0, t, p);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetString(0, name, OBJPROP_FONT, font);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
  }

void Draw(const Signal &s, bool haveSignal)
  {
   ObjectsDeleteAll(0, PFX);
   if(!InpDraw || N < 2) return;
   int t = N - 1;
   int sec = PeriodSeconds(PERIOD_CURRENT);
   datetime left = R[MathMax(0, N - 200)].time, right = R[t].time + 12 * sec;
   color up = C'42,157,143', dn = C'231,111,81', ink = C'38,70,83', htf = C'109,89,122';

   // the setup on the chart: a new one, or one still waiting for its confirmation until filled/cancelled
   Signal shown = s;
   bool show = haveSignal;
   if(armed) { shown = armedSig; show = true; }

   // zones: every one the bot could trade from, with its plan (scalp), or only the best one (swing).
   // With a setup on, the zone it came off is drawn strong and the others faded.
   ZPlan plans[];
   PlanZones(plans);
   int best = BestPlan(plans);
   datetime planLabelAt = R[t].time + 2 * sec;
   for(int i = 0; i < ArraySize(plans); i++)
     {
      ZPlan p = plans[i];
      if(C.zoneBest ? i != best : !PlanShown(plans, i, R[t].close, A[t])) continue;
      if(show && !InpFullDetail) continue;                 // clean view: a live setup shows only its own zone
      if(show && ((p.lo == shown.zoneLo && p.hi == shown.zoneHi) || (p.lo == shown.htfLo && p.hi == shown.htfHi))) continue;
      string nm = PFX + "pz" + IntegerToString(i);
      color clr = (p.side == 1) ? up : dn;
      Rect(nm, left, p.lo, right, p.hi, show ? (p.side == 1 ? C'230,243,241' : C'252,238,233') : (p.side == 1 ? C'190,226,221' : C'248,208,196'), true, 1);
      if(!show) Rect(nm + "b", left, p.lo, right, p.hi, clr, false, (p.htf || p.backed) ? 2 : 1);
      Text(nm + "T", planLabelAt, (p.lo + p.hi) / 2, StringFormat("%s  TP %s  R:R %.1f", PlanLabel(p), PS(p.target), p.rr), clr, ANCHOR_LEFT, 8);
      if(C.zoneBest && !show)                       // the one plan: its stop and target too
        {
         Segment(nm + "sl", R[t].time, p.stop, right, p.stop, dn, 1, STYLE_DASH, false);
         Segment(nm + "tp", R[t].time, p.target, right, p.target, up, 1, STYLE_DASH, false);
         Text(nm + "slT", right, p.stop, "SL " + PS(p.stop), dn, ANCHOR_LEFT);
         Text(nm + "tpT", right, p.target, "TP " + PS(p.target), up, ANCHOR_LEFT);
        }
     }
   datetime zoneLabelAt = R[MathMax(0, t - 60)].time;      // zone labels sit just left of the recent candles
   if(show && shown.zoneHi > 0)
     {
      color side = (shown.side == 1) ? up : dn;
      Rect(PFX + "ez", left, shown.zoneLo, right, shown.zoneHi, (shown.side == 1) ? C'150,205,198' : C'240,170,150', true, 1);
      Rect(PFX + "ezb", left, shown.zoneLo, right, shown.zoneHi, side, false, 2);
      Text(PFX + "ezT", zoneLabelAt, shown.zoneHi, "ENTRY ZONE " + PS(shown.zoneLo) + "-" + PS(shown.zoneHi), side, ANCHOR_LEFT_LOWER, 8, "Arial Bold");
     }
   if(show && shown.htfHi > 0)
     {
      Rect(PFX + "ehz", left, shown.htfLo, right, shown.htfHi, htf, false, 3);
      Text(PFX + "ehzT", zoneLabelAt, shown.htfLo, "ENTRY ZONE (HTF) " + PS(shown.htfLo) + "-" + PS(shown.htfHi), htf, ANCHOR_LEFT_UPPER, 8, "Arial Bold");
     }

   for(int k = 0; k < 2; k++)                               // trendlines: entry chart, then HTF (on the chart's candles too)
     {
      int cnt = (k == 0) ? ArraySize(L) : ArraySize(LH);
      for(int i = 0; i < cnt; i++)
        {
         Line ln;
         if(k == 0) ln = L[i]; else ln = LH[i];
         string nm = PFX + (k == 0 ? "l" : "lh") + IntegerToString(i);
         color clr = (k == 0) ? ink : htf;
         int width = (k == 0) ? 2 : 3;
         bool breakout = show && shown.setup == "breakout" && ln.broken == t && ln.kind == -shown.side;
         if(ln.broken < 0)
           { Segment(nm, R[ln.i1].time, ln.p1, R[ln.i2].time, ln.p2, clr, width, STYLE_SOLID, true); continue; }
         double at = LineAt(ln, ln.broken);
         Segment(nm, R[ln.i1].time, ln.p1, R[ln.broken].time, at, clr, breakout ? width + 2 : width, STYLE_SOLID, false);
         Segment(nm + "x", R[ln.broken].time, at, right, LineAt(ln, t + 12), clr, 1, STYLE_DOT, false);
         // the break: where a candle closed through the line, green when price broke up, red when down
         bool up = ln.kind == -1;
         color bc = up ? C'42,157,143' : C'231,111,81';
         string mk = nm + "brk";
         ObjectCreate(0, mk, OBJ_ARROW, 0, R[ln.broken].time, at);
         ObjectSetInteger(0, mk, OBJPROP_ARROWCODE, 159);  // dot
         ObjectSetInteger(0, mk, OBJPROP_COLOR, bc);
         ObjectSetInteger(0, mk, OBJPROP_WIDTH, 4);
         ObjectSetInteger(0, mk, OBJPROP_ANCHOR, ANCHOR_CENTER);
         ObjectSetInteger(0, mk, OBJPROP_SELECTABLE, false);
         Text(mk + "T", R[ln.broken].time, at, (breakout ? "TRENDLINE BREAK " : "BREAK ") + (up ? "\x25B2" : "\x25BC"), bc,
              up ? ANCHOR_RIGHT_UPPER : ANCHOR_RIGHT_LOWER, breakout ? 9 : 8, "Arial Bold");
        }
     }

   // chart patterns: their swings joined, the neckline dashed, the name; the candlestick pattern under/over its candle
   for(int i = 0; i < ArraySize(PAT) && InpFullDetail; i++)
     {
      CPattern pt = PAT[i];
      if(pt.pi[0] < N - 200) continue;
      color pc = (pt.side == 1) ? up : dn;
      string nm = PFX + "pat" + IntegerToString(i);
      for(int q = 0; q + 1 < pt.np; q++)
         Segment(nm + "s" + IntegerToString(q), R[pt.pi[q]].time, pt.pp[q], R[pt.pi[q + 1]].time, pt.pp[q + 1], pc, 1, STYLE_SOLID, false);
      int end = (pt.broken >= 0) ? pt.broken : t;
      Segment(nm + "n", R[pt.n1].time, PatNeck(pt, pt.n1), R[end].time, PatNeck(pt, end), pc, 2, STYLE_DASH, false);
      double ext = pt.pp[0];
      for(int q = 1; q < pt.np; q++) ext = (pt.side == 1) ? MathMin(ext, pt.pp[q]) : MathMax(ext, pt.pp[q]);
      string name = pt.kind;
      StringToUpper(name);
      Text(nm + "T", R[pt.pi[pt.np / 2]].time, ext, name + (pt.broken >= 0 ? " - neckline broken" : ""), pc,
           pt.side == 1 ? ANCHOR_UPPER : ANCHOR_LOWER, 8, "Arial Bold");
     }
   for(int i = 0; i < ArraySize(FB); i++)                  // fake breaks: where price came back through the level
     {
      if(FB[i].back < N - 200) continue;
      if(!InpFullDetail && i != FakeWarning((NH > 0) ? biasH : biasE)) continue;   // clean view: only the warning
      bool dup = false;                                    // a line and a zone at the same price: one fake break
      for(int j = 0; j < i; j++)
         if(FB[j].back == FB[i].back && FB[j].side == FB[i].side && MathAbs(FB[j].level - FB[i].level) < 0.25 * A[t]) dup = true;
      if(dup) continue;
      color fc = C'230,140,20';
      string nm = PFX + "fake" + IntegerToString(i);
      Segment(nm + "l", R[FB[i].broke].time, FB[i].level, R[FB[i].back].time, FB[i].level, fc, 2, STYLE_SOLID, false);
      ObjectCreate(0, nm, OBJ_ARROW, 0, R[FB[i].back].time, FB[i].level);
      ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, 251);   // a cross: the break failed
      ObjectSetInteger(0, nm, OBJPROP_COLOR, fc);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, 3);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_CENTER);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      Text(nm + "T", R[FB[i].back].time, FB[i].level, "FAKE BREAK " + (FB[i].side == 1 ? "\x25B2" : "\x25BC"), fc,
           FB[i].side == 1 ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER, 9, "Arial Bold");
     }

   if(candleSide != 0 && InpFullDetail)
      Text(PFX + "candle", R[t].time, candleSide == 1 ? R[t].low : R[t].high, candleName, candleSide == 1 ? up : dn,
           candleSide == 1 ? ANCHOR_UPPER : ANCHOR_LOWER, 8);

   for(int kind = -1; kind <= 1; kind += 2)                   // nearest active order block on each side
     {
      int bestI = -1;
      double bestD = 0;
      for(int i = 0; i < ArraySize(OB); i++)
        {
         if(OB[i].kind != kind || !OBActive(OB[i], t)) continue;
         double d = MathAbs((OB[i].lo + OB[i].hi) / 2 - R[t].close);
         if(bestI < 0 || d < bestD) { bestI = i; bestD = d; }
        }
      if(bestI >= 0)
        {
         Rect(PFX + "ob" + IntegerToString(kind + 1), R[OB[bestI].index].time, OB[bestI].lo, right, OB[bestI].hi,
              kind == 1 ? up : dn, false, 1);
         Text(PFX + "ob" + IntegerToString(kind + 1) + "T", R[OB[bestI].index].time, kind == 1 ? OB[bestI].lo : OB[bestI].hi,
              kind == 1 ? "BULL OB" : "BEAR OB", kind == 1 ? up : dn, kind == 1 ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER, 8);
        }
     }

   double lastH = 0, lastL = 0;                            // swing labels HH / HL / LH / LL
   bool haveH = false, haveL = false;
   for(int i = 0; i < NP && InpFullDetail; i++)
     {
      bool isHigh = P[i].kind == 1;
      string tag = "";
      if(isHigh) { if(haveH) tag = P[i].price > lastH ? "HH" : "LH"; lastH = P[i].price; haveH = true; }
      else      { if(haveL) tag = P[i].price > lastL ? "HL" : "LL"; lastL = P[i].price; haveL = true; }
      if(tag != "" && P[i].index >= N - 200)
         Text(PFX + "s" + IntegerToString(i), R[P[i].index].time, P[i].price, tag, clrGray, isHigh ? ANCHOR_LOWER : ANCHOR_UPPER);
     }

   if(show)
     {
      Signal s2 = shown;
      double entry = (s2.trigger > 0) ? s2.trigger : s2.entry;
      Segment(PFX + "entry", R[t].time, entry, right, entry, ink, 2, STYLE_DASH, false);
      Segment(PFX + "sl", R[t].time, s2.stop, right, s2.stop, dn, 2, STYLE_SOLID, false);
      Segment(PFX + "tp", R[t].time, s2.target, right, s2.target, up, 2, STYLE_SOLID, false);
      string verb = (s2.side == 1) ? "BUY" : "SELL";
      string order = (s2.trigger > 0 ? verb + (C.sniperPct > 0 ? " LIMIT " : " STOP ") : verb + " ") + PS(entry);
      Text(PFX + "entryT", right, entry, "ENTER HERE: " + order, ink, ANCHOR_LEFT, 9, "Arial Bold");
      // an arrow on the next candle, pointing at the order level from the side price comes from
      string arrow = PFX + "enter";
      ObjectCreate(0, arrow, OBJ_ARROW, 0, R[t].time + sec, entry);
      ObjectSetInteger(0, arrow, OBJPROP_ARROWCODE, s2.side == 1 ? 233 : 234);   // Wingdings up / down arrow
      ObjectSetInteger(0, arrow, OBJPROP_ANCHOR, s2.side == 1 ? ANCHOR_TOP : ANCHOR_BOTTOM);
      ObjectSetInteger(0, arrow, OBJPROP_COLOR, ink);
      ObjectSetInteger(0, arrow, OBJPROP_WIDTH, 4);
      ObjectSetInteger(0, arrow, OBJPROP_SELECTABLE, false);
      Text(PFX + "slT", right, s2.stop, "SL " + PS(s2.stop), dn, ANCHOR_LEFT);
      Text(PFX + "tpT", right, s2.target, StringFormat("TP %s  R:R %.1f", PS(s2.target), s2.rr), up, ANCHOR_LEFT);
     }
   ChartRedraw(0);
  }

// Panel rows are collected first, then measured with the chart's own font metrics and drawn, so the
// box fits its text whatever the fonts and screen scaling.
string   pnHead[], pnText[];
color    pnColor[];
bool     pnBold[];

void PanelRow(string head, string text, color clr, bool bold = false)
  {
   int k = ArraySize(pnHead);
   ArrayResize(pnHead, k + 1); ArrayResize(pnText, k + 1); ArrayResize(pnColor, k + 1); ArrayResize(pnBold, k + 1);
   pnHead[k] = head; pnText[k] = text; pnColor[k] = clr; pnBold[k] = bold;
  }

int TextWidth(string text, bool bold, int &height)
  {
   TextSetFont(bold ? "Arial Bold" : "Arial", bold ? -100 : -80);
   uint w = 0, h = 0;
   TextGetSize(text, w, h);
   height = (int)h;
   return (int)w;
  }

// Splits text into lines no wider than maxPx (and at most 60 characters: MT5 shows 63 per label).
int WrapPx(string text, int maxPx, bool bold, string &out[])
  {
   ArrayResize(out, 0);
   string words[];
   int nw = StringSplit(text, ' ', words), n = 0, h;
   string line = "";
   for(int i = 0; i < nw; i++)
     {
      if(words[i] == "") continue;
      string next = line == "" ? words[i] : line + " " + words[i];
      if(line != "" && (TextWidth(next, bold, h) > maxPx || StringLen(next) > 60))
        { ArrayResize(out, n + 1); out[n++] = line; next = words[i]; }
      line = next;
     }
   if(line != "") { ArrayResize(out, n + 1); out[n++] = line; }
   return n;
  }

void PanelLabel(string name, int x, int y, string text, color clr, bool bold)
  {
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, bold ? 10 : 8);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
  }

void PanelDraw()
  {
   int pad = 10, gap = 12, textMax = 400, h = 0;
   int headW = 0;
   for(int r = 0; r < ArraySize(pnHead); r++)
      if(pnHead[r] != "") headW = MathMax(headW, TextWidth(pnHead[r], false, h) + 4);
   int widest = 0, y;
   // first pass: measure
   int total = 0;
   for(int r = 0; r < ArraySize(pnHead); r++)
     {
      string ls[];
      int n = WrapPx(pnText[r], pnHead[r] == "" ? textMax + headW + gap : textMax, pnBold[r], ls);
      int lh = 0;
      for(int i = 0; i < n; i++) widest = MathMax(widest, TextWidth(ls[i], pnBold[r], lh) + (pnHead[r] == "" ? 0 : headW + gap));
      total += n * (lh + 3) + 4;
     }
   string bg = PFX + "pnbg";                      // the white box first, so the text sits on top
   ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 6);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 12);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, widest + 2 * pad + 4);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, total + 2 * pad);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, clrWhite);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, C'200,200,200');
   ObjectSetInteger(0, bg, OBJPROP_BACK, false);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   y = 12 + pad;
   for(int r = 0; r < ArraySize(pnHead); r++)
     {
      string ls[];
      int n = WrapPx(pnText[r], pnHead[r] == "" ? textMax + headW + gap : textMax, pnBold[r], ls), lh = 0;
      TextWidth("Ag", pnBold[r], lh);
      if(pnHead[r] != "") PanelLabel(PFX + "pnh" + IntegerToString(r), 6 + pad, y, pnHead[r], clrDimGray, false);
      for(int i = 0; i < n; i++)
        {
         PanelLabel(PFX + "pn" + IntegerToString(r) + "_" + IntegerToString(i), 6 + pad + (pnHead[r] == "" ? 0 : headW + gap), y,
                    ls[i], pnColor[r], pnBold[r]);
         y += lh + 3;
        }
      y += 4;
     }
  }

// The most recent trendline break still in its retest window, in words ("" if none).
string LastBreak(int t, int dir, string tfE, string tfH)
  {
   int when = -1;
   Line last;
   last.i1 = 0; last.p1 = 0; last.i2 = 1; last.p2 = 0; last.kind = 0; last.broken = -1;
   last.touches = 0; last.lastTouch = -1; last.htf = false;
   for(int k = 0; k < 2; k++)
     {
      int cnt = (k == 0) ? ArraySize(L) : ArraySize(LH);
      for(int i = 0; i < cnt; i++)
        {
         Line ln;
         if(k == 0) ln = L[i]; else ln = LH[i];
         if(ln.broken < 0 || ln.broken <= when) continue;
         when = ln.broken; last = ln;
        }
     }
   if(when < 0) return "";
   bool up = last.kind == -1;                     // a falling line broken upward, or a rising one downward
   bool isHtf = last.htf;
   int ago = t - when;
   string text = StringFormat("%s %s trendline broken %s at %s %s", up ? "falling" : "rising", isHtf ? tfH : tfE, up ? "up" : "down",
                              PS(LineAt(last, when)), ago == 0 ? "on this candle" : StringFormat("%d candle%s ago", ago, ago == 1 ? "" : "s"));
   for(int i = 0; i < ArraySize(FB); i++)
      if(FB[i].broke == when && FB[i].side == (up ? -1 : 1))
         return text + " - it came back: fake break, not a breakout";
   if(dir == (up ? 1 : -1))
      text += StringFormat(": %s on the breakout or the retest of %s", up ? "buy" : "sell", PS(LineAt(last, t)));
   else if(dir != 0)
      text += ": against the " + tfH + " trend, no trade";
   return text;
  }

// How the entry is placed: a stop (or limit) order at the trigger, or straight in at the price.
string OrderWord(const Signal &g) { return g.trigger > 0 ? (C.sniperPct > 0 ? " LIMIT " : " STOP ") : " now at "; }

// Alerts: a pop-up with sound and a push to the phone, once per event.
datetime lastAlertBar = 0;
int      lastDirection = 99;

void Notify(string msg)
  {
   if(MQLInfoInteger(MQL_TESTER)) return;
   string full = StringFormat("TradeBot %s %s: %s", _Symbol, StringSubstr(EnumToString(Period()), 7), msg);
   if(InpAlertPopup) Alert(full);
   if(InpAlertPush && TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED)) SendNotification(full);
  }

void CheckAlerts(const Signal &s, bool haveSignal)
  {
   int t = N - 1;
   if(R[t].time == lastAlertBar) return;
   lastAlertBar = R[t].time;
   string tfE = StringSubstr(EnumToString(Period()), 7), tfH = StringSubstr(EnumToString(C.htf), 7);
   for(int k = 0; k < 2; k++)
     {
      int cnt = (k == 0) ? ArraySize(L) : ArraySize(LH);
      for(int i = 0; i < cnt; i++)
        {
         Line ln;
         if(k == 0) ln = L[i]; else ln = LH[i];
         if(ln.broken != t) continue;
         bool up = ln.kind == -1;
         Notify(StringFormat("BREAK %s - %s %s trendline broken %s at %s", up ? "UP" : "DOWN", up ? "falling" : "rising",
                             ln.htf ? tfH : tfE, up ? "up" : "down", PS(LineAt(ln, t))));
        }
     }
   for(int i = 0; i < ArraySize(FB); i++)
      if(FB[i].back == t)
         Notify(StringFormat("FAKE BREAK - %s at %s: price came back, the %s are trapped", FakeLabel(FB[i]), PS(FB[i].level),
                             FB[i].side == 1 ? "sellers" : "buyers"));
   if(lastDirection != 99 && direction != lastDirection)
      Notify(StringFormat("TREND CHANGE - %s trend is now %s", NH > 0 ? tfH : tfE, BiasName(direction)));
   lastDirection = direction;
   if(haveSignal)
      Notify(StringFormat("ENTER HERE - %s%s%s, SL %s, TP %s, R:R %.1f (%s)", s.side == 1 ? "BUY" : "SELL", OrderWord(s),
                          PS(s.trigger > 0 ? s.trigger : s.entry), PS(s.stop), PS(s.target), s.rr, s.setup));
  }

// The analysis panel, top left on a white box: trend, where price is, the setup, the zones and
// the two scenarios. Green is for buying, red for selling.
// A fresh fake break that goes against the trade direction (the buyers trapped in an uptrend, or the
// sellers in a downtrend): the only one worth a warning. -1 if none.
int FakeWarning(int dir)
  {
   int t = N - 1;
   for(int i = 0; i < ArraySize(FB); i++)
      if(t - FB[i].back < 2 * FAKE_BARS && (dir == 0 || FB[i].side == -dir)) return i;
   return -1;
  }

// The panel: only what is needed to trade - the direction, the plan, a live setup, a warning and
// anything blocking trading. "Show full analysis" gives every row (PanelFull).
void Panel(const Signal &s, bool haveSignal, string status)
  {
   if(InpFullDetail) { PanelFull(s, haveSignal, status); return; }
   Comment("");
   if(!InpPanel) return;
   int t = N - 1;
   color up = C'42,157,143', dn = C'231,111,81', ink = C'38,70,83', warn = C'230,140,20';
   string tfH = StringSubstr(EnumToString(NH > 0 ? C.htf : Period()), 7);
   ArrayResize(pnHead, 0); ArrayResize(pnText, 0); ArrayResize(pnColor, 0); ArrayResize(pnBold, 0);
   PanelRow("", "TradeBot  " + _Symbol + (C.zoneBest ? "  Swing" : "  Scalp"), ink, true);

   int dir = (NH > 0) ? biasH : biasE;
   PanelRow("TREND", dir == 1 ? tfH + " up - buys only" : (dir == -1 ? tfH + " down - sells only" : "no trend - no trade"),
            dir == 1 ? up : (dir == -1 ? dn : ink));

   if(haveSignal || armed)
     {
      Signal g = armed ? armedSig : s;
      PanelRow("ENTER", StringFormat("%s%s%s,  SL %s,  TP %s,  R:R %.1f%s", g.side == 1 ? "BUY" : "SELL", OrderWord(g),
                                     PS(g.trigger > 0 ? g.trigger : g.entry), PS(g.stop), PS(g.target), g.rr,
                                     armed ? StringFormat("  (%d candles left)", armedBarsLeft) : ""), g.side == 1 ? up : dn, true);
     }
   else
     {
      ZPlan plans[];
      PlanZones(plans);
      int best = BestPlan(plans);
      if(dir != 0 && best >= 0)
        {
         ZPlan b = plans[best];
         PanelRow("PLAN", StringFormat("%s at %s-%s after a rejection candle.  SL %s,  TP %s  (R:R %.1f)", b.side == 1 ? "Buy" : "Sell",
                                       PS(b.lo), PS(b.hi), PS(b.stop), PS(b.target), b.rr), b.side == 1 ? up : dn);
        }
      else
         PanelRow("PLAN", dir == 0 ? "no trade - wait for a trend" : "no trade now - wait for a zone", ink);
     }

   if(FakeWarning(dir) >= 0)
     {
      FBreak f = FB[FakeWarning(dir)];
      PanelRow("WARNING", StringFormat("%s at %s: the %s got trapped - careful with %s", FakeLabel(f), PS(f.level),
                                       f.side == 1 ? "sellers" : "buyers", f.side == 1 ? "sells" : "buys"), warn);
     }

   if(status != "trading" && status != "preview" && status != "waiting for confirmation")
      PanelRow("STATUS", status, ink);
   else if(lastNote != "" && StringFind(lastNote, "skipped") >= 0)
      PanelRow("STATUS", lastNote, ink);
   PanelDraw();
   ChartRedraw(0);
  }

void PanelFull(const Signal &s, bool haveSignal, string status)
  {
   Comment("");
   if(!InpPanel) return;
   int t = N - 1;
   color up = C'42,157,143', dn = C'231,111,81', ink = C'38,70,83';
   string tfE = StringSubstr(EnumToString(Period()), 7), tfH = StringSubstr(EnumToString(C.htf), 7);
   ArrayResize(pnHead, 0); ArrayResize(pnText, 0); ArrayResize(pnColor, 0); ArrayResize(pnBold, 0);
   PanelRow("", "TradeBot  " + _Symbol + " " + tfE + (C.zoneBest ? "  (Swing)" : "  (Scalp)"), ink, true);

   int dir = (NH > 0) ? biasH : biasE;
   string trend = (NH > 0 ? tfH + " " + BiasName(biasH) : "") + (NH > 0 ? ",  " : "") + tfE + " " + BiasName(biasE);
   PanelRow("TREND", trend + (dir == 1 ? "  -  buys only" : (dir == -1 ? "  -  sells only" : "  -  no direction")),
            dir == 1 ? up : (dir == -1 ? dn : ink));

   string loc = "";
   if(ArraySize(ZR) > 0) loc += StringFormat("resistance %s-%s (%.1f ATR above)", PS(ZR[0].lo), PS(ZR[0].hi), (ZR[0].lo - R[t].close) / A[t]);
   if(ArraySize(ZS) > 0)
     {
      double below = (R[t].close - ZS[0].hi) / A[t];
      loc += (loc == "" ? "" : ",  ") + (below <= 0.05 ? StringFormat("inside support %s-%s", PS(ZS[0].lo), PS(ZS[0].hi))
                                                       : StringFormat("support %s-%s (%.1f ATR below)", PS(ZS[0].lo), PS(ZS[0].hi), below));
     }
   PanelRow("PRICE", PS(R[t].close) + "  -  " + (loc == "" ? "no zone nearby" : loc), ink);

   int obs = 0;
   for(int i = 0; i < ArraySize(OB); i++) if(OBActive(OB[i], t)) obs++;
   PanelRow("LEVELS", StringFormat("%d trendlines on %s, %d on %s,  %d order blocks", ArraySize(L), tfE, ArraySize(LH), tfH, obs), ink);

   string pats = "";
   for(int i = 0; i < ArraySize(PAT); i++)
      pats += (pats == "" ? "" : ",  ") + PAT[i].kind + (PAT[i].broken >= 0 ? " (neckline broken)" : " (neckline " + PS(PatNeck(PAT[i], t)) + ")");
   if(Triangle()) pats += (pats == "" ? "" : ",  ") + "triangle";
   if(candleName != "") pats += (pats == "" ? "" : ",  ") + candleName + " candle";
   if(pats != "") PanelRow("PATTERNS", pats + (C.patterns ? "" : "  -  shown only"), ink);

   if(ArraySize(FB) > 0 && t - FB[0].back < 2 * FAKE_BARS)
     {
      int ago = t - FB[0].back;
      PanelRow("FAKE BREAK", StringFormat("%s at %s %s: the %s were trapped, do not chase it", FakeLabel(FB[0]), PS(FB[0].level),
                                          ago == 0 ? "on this candle" : StringFormat("%d candle%s ago", ago, ago == 1 ? "" : "s"),
                                          FB[0].side == 1 ? "sellers" : "buyers"), C'230,140,20');
     }

   string brk = LastBreak(t, dir, tfE, tfH);
   if(brk != "") PanelRow("BREAK", brk, StringFind(brk, "up") >= 0 ? up : dn);

   if(haveSignal)
      PanelRow("SETUP", StringFormat("%s %s:  %s%s%s,  SL %s,  TP %s,  R:R %.1f", s.side == 1 ? "BUY" : "SELL", s.setup,
                                        s.side == 1 ? "BUY" : "SELL", OrderWord(s), PS(s.trigger > 0 ? s.trigger : s.entry), PS(s.stop), PS(s.target), s.rr),
               s.side == 1 ? up : dn);
   else if(armed)
      PanelRow("SETUP", StringFormat("waiting: %s%s%s, %d candles left", armedSig.side == 1 ? "BUY" : "SELL", OrderWord(armedSig),
                                        PS(armedSig.trigger), armedBarsLeft), armedSig.side == 1 ? up : dn);
   else
      PanelRow("SETUP", "none yet - wait for a rejection candle in a tradable zone", ink);

   ZPlan plans[];
   PlanZones(plans);
   int best = BestPlan(plans), nt = 0;
   for(int i = 0; i < ArraySize(plans); i++) if(plans[i].tradable) nt++;
   if(best < 0)
      PanelRow("ZONES", "no zone near price goes with the trend and pays enough", ink);
   else
     {
      ZPlan b = plans[best];
      string text = StringFormat("%s,  SL %s,  TP %s,  R:R %.1f", PlanLabel(b), PS(b.stop), PS(b.target), b.rr);
      PanelRow(C.zoneBest ? "ENTRY ZONE" : "ZONES", (C.zoneBest ? "" : StringFormat("%d tradable%s, best: ", nt, nt > 2 ? " (nearest 2 drawn)" : "")) + text,
               b.side == 1 ? up : dn);
     }

   string mainS, altS;
   Scenarios(plans, NH > 0 ? tfH : tfE, mainS, altS);
   PanelRow("MAIN", mainS, ink);
   PanelRow("ALTERNATIVE", altS, clrDimGray);
   PanelRow("STATUS", status + (lastNote != "" ? "  -  " + lastNote : ""), clrDimGray);

   PanelDraw();
   ChartRedraw(0);
  }

