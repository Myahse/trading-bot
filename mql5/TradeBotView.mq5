//+------------------------------------------------------------------+
//|                                                 TradeBotView.mq5 |
//|  Display only: draws what TradeBot sees on any chart - the zone  |
//|  to trade from with its stop and target, trendlines, order       |
//|  blocks, a live setup ("ENTER HERE") and the panel. It never     |
//|  places an order, so it can sit on every chart.                  |
//+------------------------------------------------------------------+
#property copyright "Myahse"
#property version   "1.00"
#property description "TradeBot's analysis on any chart, without trading: the trade plan (zone, stop, target),"
#property description "a live setup with ENTER HERE, entry, stop and target, and the panel. Places no orders."
#property description "Defaults are the live bot's settings (t1, gold M5). Put it in the default template to see it on every new chart."
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

#include "TradeBotCore.mqh"

// Its own object names, so it never wipes the EA's drawings (the EA uses "TB_").
#undef  PFX
#define PFX "TBV_"

input group "Preset"
input EPreset  InpPreset          = PRESET_CUSTOM;  // Preset (Custom = the values below: the live bot's t1 settings)

input group "Strategy (Custom preset)"
input ENUM_TIMEFRAMES InpHTF      = PERIOD_H1;      // Higher timeframe (trend and big levels)
input int      InpPivot           = 6;              // Swing size: bars each side (entry chart)
input int      InpHTFPivot        = 4;              // Swing size on the higher timeframe
input int      InpMinConfluence   = 1;              // Levels that must be tagged together
input int      InpZoneMinTouches  = 2;              // Swings a zone needs before it is traded
input double   InpMinRR           = 2.5;            // Minimum reward:risk
input double   InpDefaultRR       = 2.5;            // Target in R when nothing is in the way
input EConfirm InpConfirm         = CONFIRM_NONE;   // Entry confirmation
input int      InpConfirmBars     = 3;              // Candles a setup stays on the chart (and its confirmation may take)
input bool     InpTrendFilter     = false;          // Only trade with the higher-timeframe trend
input bool     InpBreakouts       = true;           // Trade trendline breakouts
input int      InpRetestBars      = 15;             // Bars a broken trendline stays valid for its retest
input double   InpMinStopATR      = 0.0;            // Minimum stop distance in ATR
input int      InpOBMaxAge        = 150;            // Bars an order block stays valid
input int      InpZoneLookback    = 20;             // Recent swings used to build zones
input bool     InpZoneBest        = true;           // Chart: only the best zone (true) or every tradable zone
input bool     InpPatterns        = false;          // Candlestick/chart patterns count as levels
input int      InpFVG             = 0;              // Fair value gaps count as a level: 0 off, 1 whole gap, 2 only from its 50% line
input double   InpFVGMinATR       = 0.3;            // Smallest fair value gap counted, in ATR
input int      InpFVGMaxAge       = 100;            // Bars a fair value gap stays valid

input group "History"
input int      InpHistoryBars     = 5000;           // Chart candles analysed (more = older levels, slower)
input int      InpHTFHistoryBars  = 1000;           // Higher-timeframe candles (zones use all of them)

input group "Display"
input bool     InpDraw            = true;           // Draw zones, trendlines, order blocks, the setup
input bool     InpPanel           = true;           // Show the panel
input bool     InpFullDetail      = false;          // Show full analysis (patterns, swing labels, every fake break, every panel row)
input bool     InpHideUnderEA     = true;           // Stay hidden on a chart where the TradeBot EA already draws
input bool     InpIntactOnly      = true;           // Only valid zones: hide a zone once a candle has closed through it
input int      InpBrokenBars      = 6;              // Candles a broken zone stays marked BROKEN on the chart

input group "Alerts"
input bool     InpAlertPopup      = false;          // Pop-up and sound: break, fake break, trend change, new setup
input bool     InpAlertPush       = false;          // Push to your phone too (MT5 app: set your MetaQuotes ID in Options)

//--- the setup shown on the chart until it plays out or its candles run out (no orders: display only)
bool     armed = false;
Signal   armedSig;
int      armedBarsLeft = 0;
string   lastNote = "";

#include "TradeBotView.mqh"

datetime lastBar = 0;
int      htfWaits = 0;                                 // tries while the higher timeframe loads

// the zone shown last candle, and one that price has just closed through (marked BROKEN for a while)
double   shownLo = 0, shownHi = 0;
int      shownSide = 0;
double   brokenLo = 0, brokenHi = 0;
int      brokenSide = 0, brokenLeft = 0;
string   brokenNote = "";

// The zone the chart shows now: the live setup's zone, else the best plan's.
void CurrentZone(double &lo, double &hi, int &side)
  {
   lo = 0; hi = 0; side = 0;
   if(armed && armedSig.zoneHi > 0) { lo = armedSig.zoneLo; hi = armedSig.zoneHi; side = armedSig.side; return; }
   if(armed && armedSig.htfHi > 0)  { lo = armedSig.htfLo;  hi = armedSig.htfHi;  side = armedSig.side; return; }
   ZPlan plans[];
   PlanZones(plans);
   int b = BestPlan(plans);
   if(b >= 0) { lo = plans[b].lo; hi = plans[b].hi; side = plans[b].side; }
  }

// Price closed through the zone shown on the last candle: mark it BROKEN so it isn't traded.
void CheckBroken(bool newBar)
  {
   int t = N - 1;
   if(newBar && brokenLeft > 0) brokenLeft--;
   if(newBar && shownSide != 0 && (shownSide == 1 ? R[t].close < shownLo : R[t].close > shownHi))
     {
      brokenLo = shownLo; brokenHi = shownHi; brokenSide = shownSide; brokenLeft = MathMax(1, InpBrokenBars);
      brokenNote = StringFormat("%s ZONE %s-%s BROKEN at %s - plan cancelled, don't trade it",
                                brokenSide == 1 ? "BUY" : "SELL", PS(brokenLo), PS(brokenHi), PS(R[t].close));
      if(armed && armedSig.side == brokenSide) armed = false;
      Notify(brokenNote);
     }
   if(brokenLeft <= 0) brokenNote = "";
  }

void DrawBroken()
  {
   if(!InpDraw || brokenLeft <= 0 || N < 2) return;
   int t = N - 1, sec = PeriodSeconds(PERIOD_CURRENT);
   color g = C'150,150,150';
   Rect(PFX + "brk", R[MathMax(0, t - 60)].time, brokenLo, R[t].time + 12 * sec, brokenHi, g, false, 1);
   ObjectSetInteger(0, PFX + "brk", OBJPROP_STYLE, STYLE_DOT);
   Text(PFX + "brkT", R[MathMax(0, t - 60)].time, brokenSide == 1 ? brokenLo : brokenHi,
        (brokenSide == 1 ? "BUY" : "SELL") + string(" ZONE BROKEN - not valid"), g,
        brokenSide == 1 ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER, 8, "Arial Bold");
   ChartRedraw(0);
  }

void LoadConfig()
  {
   C.htf = InpHTF; C.pivot = InpPivot; C.htfPivot = InpHTFPivot; C.minConfluence = InpMinConfluence;
   C.zoneMinTouches = InpZoneMinTouches;
   C.confirm = (int)InpConfirm; C.confirmBars = InpConfirmBars; C.retest = InpRetestBars; C.cooldown = 0;
   C.obMaxAge = InpOBMaxAge; C.zoneLookback = InpZoneLookback; C.minRR = InpMinRR; C.defaultRR = InpDefaultRR;
   C.minStopATR = InpMinStopATR; C.trendFilter = InpTrendFilter; C.breakouts = InpBreakouts;
   C.zoneBest = InpZoneBest; C.patterns = InpPatterns;
   ApplyPreset((int)InpPreset);   // Scalp/Swing overwrite the inputs
   C.sniperPct = 0;
   C.fvg = InpFVG; C.fvgMinATR = InpFVGMinATR; C.fvgMaxAge = InpFVGMaxAge;
   gIntactOnly = InpIntactOnly;
   gHistoryBars = InpHistoryBars;
   gHTFHistoryBars = InpHTFHistoryBars;
  }

// The TradeBot EA is on this chart and draws the same thing itself.
bool EAOnChart()
  {
   string ea = ChartGetString(0, CHART_EXPERT_NAME);
   return InpHideUnderEA && StringFind(ea, "TradeBot") == 0;
  }

// What the panel's STATUS row says.
string ViewStatus()
  {
   string s = brokenNote != "" ? brokenNote + "  -  display only" : "display only - no orders";
   ENUM_TIMEFRAMES want = (InpPreset == PRESET_SWING) ? PERIOD_H4 : PERIOD_M5;
   if(Period() != want)
      s += StringFormat("  -  settings tuned for %s, this chart is %s", StringSubstr(EnumToString(want), 7),
                        StringSubstr(EnumToString(Period()), 7));
   return s;
  }

// A setup on the chart is over once price reaches its stop or its target.
void CheckArmedTick()
  {
   if(!armed) return;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;
   bool stopHit = armedSig.side == 1 ? tick.bid <= armedSig.stop : tick.ask >= armedSig.stop;
   bool tpHit = armedSig.side == 1 ? tick.bid >= armedSig.target : tick.ask <= armedSig.target;
   if(stopHit || tpHit)
     {
      armed = false;
      lastNote = StringFormat("last setup (%s at %s): %s", armedSig.side == 1 ? "buy" : "sell",
                              PS(armedSig.trigger > 0 ? armedSig.trigger : armedSig.entry), stopHit ? "stop reached" : "target reached");
      lastBar = 0;                                        // redraw now
     }
  }

// Analyse the last closed candle and draw. False if the data isn't ready yet (tried again later).
bool Refresh()
  {
   if(EAOnChart()) { ObjectsDeleteAll(0, PFX); return true; }
   datetime bar0 = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(bar0 == 0) return false;
   if(bar0 == lastBar) return true;
   if(!Analyse()) return false;
   // an indicator can't wait for the higher timeframe to load: try again (the timer calls back) for ~20 s
   if(NH == 0 && PeriodSeconds(C.htf) > PeriodSeconds(PERIOD_CURRENT) && ++htfWaits < 10) return false;
   htfWaits = 0;
   bool newBar = lastBar != 0 && bar0 != lastBar;
   lastBar = bar0;

   if(armed && newBar && --armedBarsLeft <= 0) armed = false;
   CheckBroken(newBar);
   Signal s;
   ClearSignal(s);
   bool haveSignal = Setup(1, s) || Setup(-1, s);
   if(haveSignal)
     {
      armed = true;
      armedSig = s;
      armedBarsLeft = MathMax(1, C.confirmBars);
      lastNote = "";
     }
   CheckAlerts(s, haveSignal);
   Draw(s, haveSignal);
   DrawBroken();
   Panel(s, haveSignal, ViewStatus());
   CurrentZone(shownLo, shownHi, shownSide);
   return true;
  }

int OnInit()
  {
   LoadConfig();
   IndicatorSetString(INDICATOR_SHORTNAME, "TradeBot View");
   lastBar = 0;
   armed = false;
   EventSetTimer(2);                                     // draws even with no ticks (market closed, data still loading)
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
  }

void OnTimer()
  {
   CheckArmedTick();
   Refresh();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[], const double &open[],
                const double &high[], const double &low[], const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
  {
   CheckArmedTick();
   Refresh();
   return rates_total;
  }
//+------------------------------------------------------------------+
