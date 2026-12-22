//+------------------------------------------------------------------+
//|                                                     TradeBot.mq5 |
//|  Support/resistance, trendlines and order blocks on two          |
//|  timeframes, with confirmation entries and money management.     |
//|  MQL5 port of the Python bot (tradebot/strategy.py, backtest.py).|
//+------------------------------------------------------------------+
#property copyright "Myahse"
#property version   "1.00"
#property description "Trades rejections from support/resistance zones, trendlines and order blocks,"
#property description "and trendline breakouts, in the direction of the higher-timeframe structure."
#property description "Confirmation entries, lot sizing from risk, partial profit, break-even, trailing stop,"
#property description "daily limits and a news filter. Refuses real accounts unless allowed."

#include <Trade/Trade.mqh>
#include "TradeBotCore.mqh"

input group "Preset"
input EPreset  InpPreset          = PRESET_SCALP;   // Preset (Custom uses every value below)

input group "Strategy (Custom preset)"
input ENUM_TIMEFRAMES InpHTF      = PERIOD_H1;      // Higher timeframe (trend and big levels)
input int      InpPivot           = 3;              // Swing size: bars each side (entry chart)
input int      InpHTFPivot        = 3;              // Swing size on the higher timeframe
input int      InpMinConfluence   = 2;              // Levels that must be tagged together
input double   InpMinRR           = 1.5;            // Minimum reward:risk
input double   InpDefaultRR       = 1.5;            // Target in R when nothing is in the way
input EConfirm InpConfirm         = CONFIRM_BREAK;  // Entry confirmation
input int      InpConfirmBars     = 3;              // Candles the confirmation may take
input bool     InpTrendFilter     = true;           // Only trade with the higher-timeframe trend
input bool     InpBreakouts       = true;           // Trade trendline breakouts
input int      InpRetestBars      = 12;             // Bars a broken trendline stays valid for its retest
input int      InpCooldownBars    = 6;              // Bars to stand aside after a losing trade
input double   InpMinStopATR      = 1.0;            // Minimum stop distance in ATR
input int      InpOBMaxAge        = 100;            // Bars an order block stays valid
input int      InpZoneLookback    = 30;             // Recent swings used to build zones
input int      InpZoneMinTouches  = 2;              // Swings a zone needs before it is traded (2 = as before, 3 = only tested zones)
input bool     InpZoneBest        = false;          // Chart: only the best zone (true) or every tradable zone
input bool     InpPatterns        = true;           // Candlestick/chart patterns count as levels (Custom preset)

input group "Money management (Custom preset)"
input double   InpRiskPct         = 0.5;            // Risk per trade, % of balance
input double   InpMinLotMaxRisk   = 5.0;            // Skip if even the minimum lot risks more than this %
input double   InpMaxSpreadRisk   = 20.0;           // Skip a setup when the spread is more than this % of its risk (0 = off)
input double   InpBreakevenR      = 1.0;            // Move stop to entry at this many R (0 = off)
input double   InpPartialR        = 1.0;            // Partial profit at this many R (0 = off)
input double   InpPartialPct      = 50.0;           // % of the position closed at the partial
input ETrail   InpTrail           = TRAIL_ATR;      // Trailing stop
input double   InpTrailStartR     = 1.0;            // Start trailing at this many R
input double   InpTrailATR        = 1.5;            // ATR multiple for the ATR trailing stop
input double   InpMaxDailyLossPct = 3.0;            // No new trades after losing this % today (0 = off)
input int      InpMaxTradesDay    = 8;              // Max trades per day (0 = off)

input group "When to trade (every preset)"
input ESides   InpSides           = SIDES_BOTH;     // Directions to trade
input string   InpSkipHours       = "";             // Server hours with no new trades, e.g. "8,9,21-23" (empty = none)
input int      InpLearnDays       = 0;              // Learn: skip hours whose trades lost money over this many days (0 = off)
input int      InpLearnMinTrades  = 4;              // Learn: trades an hour needs in that window before it can be skipped
input double   InpSniperPct       = 0;              // Sniper entry: wait for a pullback of this % of the stop distance (0 = off)
input int      InpSniperBars      = 6;              // Sniper entry: candles the pullback may take
input int      InpFVG             = 0;              // Fair value gaps count as a level: 0 off, 1 whole gap, 2 only from its 50% line
input double   InpFVGMinATR       = 0.3;            // Smallest fair value gap counted, in ATR
input int      InpFVGMaxAge       = 100;            // Bars a fair value gap stays valid

input group "Fill safety"
input bool     InpFillRRCheck     = false;          // Recheck reward:risk at the real fill price; skip below the minimum
input bool     InpFillRecheck     = false;          // Recheck news and spread at the fill, not only when the setup is armed
input double   InpBEOffsetR       = 0;              // Break-even: put the stop this many R past entry, plus the spread (0 = exactly at entry)

input group "Drawdown brake"
input double   InpDDBrakePct      = 0;              // Cut risk once the balance is this % below its peak (0 = off)
input double   InpDDBrakeMult     = 0.5;            // Risk multiplier while the brake is on
input double   InpWeeklyLossPct   = 0;              // No new trades for the rest of the week after losing this % since Monday (0 = off)

input group "News and safety"
input bool     InpNewsFilter      = true;           // No new trades around high-impact news (forex/gold)
input int      InpNewsMinutes     = 30;             // Minutes before/after the news
input bool     InpAllowReal       = false;          // Allow trading a REAL account
input long     InpMagic           = 20261007;       // Magic number

input group "History"
input int      InpHistoryBars     = 5000;           // Chart candles analysed (more = older levels, slower)
input int      InpHTFHistoryBars  = 1000;           // Higher-timeframe candles (zones use all of them)

input group "Display"
input bool     InpDraw            = true;           // Draw zones, trendlines, order blocks, swings
input bool     InpPanel           = true;           // Show the analysis panel
input bool     InpFullDetail      = false;          // Show full analysis (patterns, swing labels, every fake break, every panel row)
input bool     InpScreenshots     = true;           // Save a screenshot for every trade (MQL5/Files)

input group "Alerts"
input bool     InpAlertPopup      = true;           // Pop-up and sound: break, fake break, trend change, new setup
input bool     InpAlertPush       = true;           // Push to your phone too (MT5 app: set your MetaQuotes ID in Options)

//--- EA state
CTrade   trade;
datetime lastBar = 0;
bool     tradingPermitted = false;
string   lastNote = "";
bool     algoWarned = false;     // the "Algo Trading is off" alert was shown
string   tfWarning = "";         // the chart's timeframe is not the one the preset is built for

// a setup waiting for its confirmation
bool     armed = false;
Signal   armedSig;
int      armedBarsLeft = 0;

//+------------------------------------------------------------------+
//| Small helpers                                                    |
//+------------------------------------------------------------------+
int LotDigits(double step)
  {
   int d = (int)MathRound(-MathLog10(step));
   return d < 0 ? 0 : d;
  }

// MT5 sends no order unless the toolbar's Algo Trading button and the EA's own "Allow Algo Trading"
// are both on: without them every order fails with 10027.
bool AlgoOn()
  {
   return MQLInfoInteger(MQL_TESTER) || (TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) && MQLInfoInteger(MQL_TRADE_ALLOWED));
  }

// A setup is acted on once: re-attaching the EA, changing an input or switching timeframes
// re-reads the last closed candle, and must not send the same setup again.
string TakenKey() { return StringFormat("TB.taken.%s.%d.%d", _Symbol, InpMagic, (int)Period()); }
bool   Taken(datetime bar) { return GlobalVariableCheck(TakenKey()) && (datetime)GlobalVariableGet(TakenKey()) == bar; }
void   MarkTaken(datetime bar) { GlobalVariableSet(TakenKey(), (double)bar); }

double StopsLevel()
  {
   return (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
  }

void Journal(string event, string detail)
  {
   PrintFormat("TradeBot %s: %s - %s", _Symbol, event, detail);
   StringReplace(detail, ",", ";");
   int h = FileOpen("TradeBot_journal.csv", FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE, ',');
   if(h == INVALID_HANDLE)
      return;
   FileSeek(h, 0, SEEK_END);
   FileWrite(h, TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES), _Symbol, event, detail);
   FileClose(h);
  }

void Screenshot(string tag)
  {
   if(!InpScreenshots)
      return;
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE))
      return;
   MqlDateTime d;
   TimeToStruct(TimeCurrent(), d);
   string sym = _Symbol;
   StringReplace(sym, " ", "");
   string name = StringFormat("TradeBot_%s_%04d%02d%02d_%02d%02d_%s.png", sym, d.year, d.mon, d.day, d.hour, d.min, tag);
   ChartRedraw(0);
   if(!ChartScreenShot(0, name, 1600, 900, ALIGN_RIGHT))
      Print("TradeBot: screenshot failed, error ", GetLastError());
  }

//+------------------------------------------------------------------+
//| Presets                                                          |
//+------------------------------------------------------------------+
void LoadConfig()
  {
   // Custom: the inputs
   C.htf = InpHTF; C.pivot = InpPivot; C.htfPivot = InpHTFPivot; C.minConfluence = InpMinConfluence; C.zoneMinTouches = InpZoneMinTouches;
   C.confirm = (int)InpConfirm; C.confirmBars = InpConfirmBars; C.retest = InpRetestBars; C.cooldown = InpCooldownBars;
   C.obMaxAge = InpOBMaxAge; C.zoneLookback = InpZoneLookback; C.minRR = InpMinRR; C.defaultRR = InpDefaultRR;
   C.minStopATR = InpMinStopATR; C.trendFilter = InpTrendFilter; C.breakouts = InpBreakouts;
   C.riskPct = InpRiskPct; C.minLotMaxRisk = InpMinLotMaxRisk; C.beR = InpBreakevenR; C.partialR = InpPartialR;
   C.partialPct = InpPartialPct; C.trail = (int)InpTrail; C.trailStartR = InpTrailStartR; C.trailATR = InpTrailATR;
   C.maxDailyLoss = InpMaxDailyLossPct; C.maxTradesDay = InpMaxTradesDay; C.zoneBest = InpZoneBest; C.patterns = InpPatterns;

   ApplyPreset((int)InpPreset);   // Scalp/Swing overwrite the inputs
   C.sniperPct = InpSniperPct;
   C.fvg = InpFVG; C.fvgMinATR = InpFVGMinATR; C.fvgMaxAge = InpFVGMaxAge;
   gHistoryBars = InpHistoryBars;
   gHTFHistoryBars = InpHTFHistoryBars;
  }

//+------------------------------------------------------------------+
//| Account checks                                                   |
//+------------------------------------------------------------------+
bool IsSynthetic()
  {
   string path = SymbolInfoString(_Symbol, SYMBOL_PATH);
   return StringFind(path, "Volatility") >= 0 || StringFind(path, "Synthetic") >= 0 || StringFind(path, "Derived") >= 0 ||
          StringFind(_Symbol, "Index") >= 0 || StringFind(_Symbol, "Volatility") >= 0;
  }

bool NewsBlocked(string &why)
  {
   if(!InpNewsFilter || MQLInfoInteger(MQL_TESTER) || IsSynthetic()) return false;
   string cur[3];
   cur[0] = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_BASE);
   cur[1] = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_PROFIT);
   cur[2] = "USD";
   datetime now = TimeTradeServer();
   datetime from = now - InpNewsMinutes * 60, to = now + InpNewsMinutes * 60;
   for(int k = 0; k < 3; k++)
     {
      if(cur[k] == "" || (k == 2 && (cur[0] == "USD" || cur[1] == "USD"))) continue;
      MqlCalendarValue values[];
      int n = CalendarValueHistory(values, from, to, NULL, cur[k]);
      for(int i = 0; i < n; i++)
        {
         MqlCalendarEvent ev;
         if(CalendarEventById(values[i].event_id, ev) && ev.importance == CALENDAR_IMPORTANCE_HIGH)
           {
            why = StringFormat("high-impact news: %s %s at %s", cur[k], ev.name, TimeToString(values[i].time, TIME_MINUTES));
            return true;
           }
        }
     }
   return false;
  }

datetime DayStart()
  {
   MqlDateTime d;
   TimeToStruct(TimeCurrent(), d);
   d.hour = 0; d.min = 0; d.sec = 0;
   return StructToTime(d);
  }

// Daily loss and trade-count limits, over all symbols traded with this magic number.
bool DailyLimitsOk(string &why)
  {
   datetime start = DayStart();
   if(!HistorySelect(start, TimeCurrent() + 60)) return true;
   double closedToday = 0;
   int entries = 0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
      long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_IN) entries++;
      closedToday += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_COMMISSION);
     }
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double startBalance = balance - closedToday;
   if(C.maxDailyLoss > 0 && startBalance > 0 && balance <= startBalance * (1 - C.maxDailyLoss / 100.0))
     { why = StringFormat("daily loss limit reached (%.2f today)", closedToday); return false; }
   if(C.maxTradesDay > 0 && entries >= C.maxTradesDay)
     { why = StringFormat("%d trades today (limit %d)", entries, C.maxTradesDay); return false; }
   return true;
  }

// Weekly loss stop: closed P/L since Monday 00:00 server time, over all symbols with this magic number.
bool WeeklyLimitOk(string &why)
  {
   if(InpWeeklyLossPct <= 0) return true;
   MqlDateTime d;
   TimeToStruct(TimeCurrent(), d);
   int back = (d.day_of_week + 6) % 7;                     // days since Monday
   d.hour = 0; d.min = 0; d.sec = 0;
   datetime start = StructToTime(d) - back * 86400;
   if(!HistorySelect(start, TimeCurrent() + 60)) return true;
   double closed = 0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong dl = HistoryDealGetTicket(i);
      if(dl == 0 || HistoryDealGetInteger(dl, DEAL_MAGIC) != InpMagic) continue;
      closed += HistoryDealGetDouble(dl, DEAL_PROFIT) + HistoryDealGetDouble(dl, DEAL_SWAP) + HistoryDealGetDouble(dl, DEAL_COMMISSION);
     }
   double balance = AccountInfoDouble(ACCOUNT_BALANCE), startBal = balance - closed;
   if(startBal > 0 && closed <= -startBal * InpWeeklyLossPct / 100.0)
     { why = StringFormat("weekly loss stop: %.2f since Monday (limit %.1f%%)", closed, InpWeeklyLossPct); return false; }
   return true;
  }

// Drawdown brake: the highest balance seen, kept in a terminal global so a restart keeps it.
double PeakBalance(double balance)
  {
   string key = "TB.peak." + IntegerToString(InpMagic);
   double peak = GlobalVariableCheck(key) ? GlobalVariableGet(key) : 0;
   if(balance > peak) { peak = balance; GlobalVariableSet(key, peak); }
   return peak;
  }

double RiskNow(double balance)
  {
   if(InpDDBrakePct <= 0) return C.riskPct;
   double peak = PeakBalance(balance);
   if(peak > 0 && balance <= peak * (1 - InpDDBrakePct / 100.0)) return C.riskPct * InpDDBrakeMult;
   return C.riskPct;
  }

// The spread must not eat more than InpMaxSpreadRisk % of the setup's risk (it made most scalp losses).
bool SpreadOk(const Signal &s, string &why)
  {
   if(InpMaxSpreadRisk <= 0) return true;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return true;
   double spread = tick.ask - tick.bid, risk = MathAbs((s.trigger > 0 ? s.trigger : s.entry) - s.stop);
   if(risk <= 0 || spread <= InpMaxSpreadRisk / 100.0 * risk) return true;
   why = StringFormat("skipped: the spread (%s) is %.0f%% of the risk (max %.0f%%)", PS(spread), 100 * spread / risk, InpMaxSpreadRisk);
   return false;
  }

// InpSkipHours parsed into one flag per server hour, filled in OnInit.
bool skipHour[24];

// Reads "8,9,21-23" (a range may wrap, as in "22-2"). Returns false on anything it can't read.
bool ParseSkipHours(string text)
  {
   ArrayInitialize(skipHour, false);
   StringReplace(text, " ", "");
   if(text == "") return true;
   string parts[];
   int n = StringSplit(text, ',', parts);
   for(int i = 0; i < n; i++)
     {
      if(parts[i] == "") continue;
      string ends[];
      int m = StringSplit(parts[i], '-', ends);
      if(m < 1 || m > 2) return false;
      int a = (int)StringToInteger(ends[0]), b = (m == 2) ? (int)StringToInteger(ends[1]) : a;
      if(a < 0 || a > 23 || b < 0 || b > 23) return false;
      for(int h = a; ; h = (h + 1) % 24)
        {
         skipHour[h] = true;
         if(h == b) break;
        }
     }
   return true;
  }

// Learned hour filter: net result of this bot's closed trades on this symbol, by the server hour they
// were entered, over the last InpLearnDays. An hour with enough trades and a net loss is skipped until
// its losing trades age out of the window.
bool LearnedSkip(int hour, string &why)
  {
   if(InpLearnDays <= 0) return false;
   if(!HistorySelect(TimeCurrent() - (datetime)InpLearnDays * 86400, TimeCurrent() + 60)) return false;
   int n = 0;
   double net = 0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN) continue;
      MqlDateTime t;
      TimeToStruct((datetime)HistoryDealGetInteger(d, DEAL_TIME), t);
      if(t.hour != hour) continue;
      long pid = HistoryDealGetInteger(d, DEAL_POSITION_ID);
      bool closed = false;
      double result = 0;
      for(int j = 0; j < total; j++)
        {
         ulong e = HistoryDealGetTicket(j);
         if(e == 0 || HistoryDealGetInteger(e, DEAL_POSITION_ID) != pid) continue;
         long entry = HistoryDealGetInteger(e, DEAL_ENTRY);
         if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY) closed = true;
         result += HistoryDealGetDouble(e, DEAL_PROFIT) + HistoryDealGetDouble(e, DEAL_SWAP) + HistoryDealGetDouble(e, DEAL_COMMISSION);
        }
      if(!closed || PositionSelectByTicket((ulong)pid)) continue;   // still open: not a result yet
      n++;
      net += result;
     }
   if(n < InpLearnMinTrades || net >= 0) return false;
   why = StringFormat("skipped: learned - %02d:00 lost %.2f over its last %d trades (%d days)", hour, net, n, InpLearnDays);
   return true;
  }

// The direction and hour filters: no new trade on a side or in an hour the inputs rule out.
bool WhenOk(const Signal &s, string &why)
  {
   if(InpSides != SIDES_BOTH && s.side != (int)InpSides)
     { why = StringFormat("skipped: %s only", InpSides == SIDES_LONG ? "buys" : "sells"); return false; }
   MqlDateTime d;
   TimeToStruct(TimeCurrent(), d);
   if(skipHour[d.hour])
     { why = StringFormat("skipped: no new trades at %02d:00 server time", d.hour); return false; }
   if(LearnedSkip(d.hour, why)) return false;
   return true;
  }

// Stand aside for C.cooldown bars after a losing trade on this symbol.
bool InCooldown(string &why)
  {
   if(C.cooldown <= 0) return false;
   if(!HistorySelect(TimeCurrent() - 30 * 86400, TimeCurrent() + 60)) return false;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY) continue;
      long pid = HistoryDealGetInteger(d, DEAL_POSITION_ID);
      double total = 0;
      for(int j = HistoryDealsTotal() - 1; j >= 0; j--)
        {
         ulong e = HistoryDealGetTicket(j);
         if(e != 0 && HistoryDealGetInteger(e, DEAL_POSITION_ID) == pid)
            total += HistoryDealGetDouble(e, DEAL_PROFIT) + HistoryDealGetDouble(e, DEAL_SWAP) + HistoryDealGetDouble(e, DEAL_COMMISSION);
        }
      if(total >= 0) return false;
      int barsSince = iBarShift(_Symbol, PERIOD_CURRENT, (datetime)HistoryDealGetInteger(d, DEAL_TIME)) - 1;
      if(barsSince <= C.cooldown)
        { why = StringFormat("cooldown after a loss (%d/%d bars)", barsSince, C.cooldown); return true; }
      return false;
     }
   return false;
  }

ulong MyPosition()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic)
         return tk;
     }
   return 0;
  }

//+------------------------------------------------------------------+
//| Position size from risk (tick value handles any currency)        |
//+------------------------------------------------------------------+
double CalcLots(int side, double entry, double stop, string &note)
  {
   note = "";
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tickValue <= 0) tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double dist = MathAbs(entry - stop);
   if(balance <= 0 || tickSize <= 0 || tickValue <= 0 || step <= 0 || dist <= 0)
     { note = "symbol data unavailable"; return 0; }
   double perLot = dist / tickSize * tickValue;          // account currency lost per lot at the stop
   double riskPct = RiskNow(balance);
   double lots = MathFloor(balance * riskPct / 100.0 / perLot / step + 1e-9) * step;
   if(lots < vmin - 1e-12)
     {
      double minRisk = vmin * perLot / balance * 100.0;
      if(minRisk > C.minLotMaxRisk)
        {
         note = StringFormat("skipped: the minimum %.3g lot would risk %.1f%% of the account (limit %.1f%%)", vmin, minRisk, C.minLotMaxRisk);
         return 0;
        }
      lots = vmin;
      note = StringFormat("minimum lot: risking %.1f%% instead of %.1f%%", minRisk, riskPct);
     }
   lots = MathMin(lots, vmax);
   double margin = 0;
   ENUM_ORDER_TYPE type = (side == 1) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double free = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(OrderCalcMargin(type, _Symbol, lots, entry, margin) && margin > free * 0.95)
     {
      double perLotMargin = margin / lots;
      lots = MathFloor(free * 0.95 / perLotMargin / step + 1e-9) * step;
      if(lots < vmin - 1e-12)
        {
         note = StringFormat("skipped: not enough free margin (%.2f) for the minimum lot", free);
         return 0;
        }
      note = "reduced to fit the free margin";
     }
   return NormalizeDouble(lots, LotDigits(step));
  }

//+------------------------------------------------------------------+
//| Orders                                                           |
//+------------------------------------------------------------------+
string GV(ulong ticket, string key) { return "TB." + IntegerToString((long)ticket) + "." + key; }

bool OpenMarket(const Signal &s)
  {
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return false;
   double price = (s.side == 1) ? tick.ask : tick.bid;
   if(s.side == 1 ? (price <= s.stop || price >= s.target) : (price >= s.stop || price <= s.target))
     { Journal("skipped", "price already beyond the stop or the target"); return false; }
   if(InpFillRRCheck)
     {
      double fillRR = MathAbs(s.target - price) / MathMax(MathAbs(price - s.stop), _Point);
      if(fillRR < C.minRR - 1e-9)
        {
         lastNote = StringFormat("skipped: R:R at the fill price is %.2f (min %.2f)", fillRR, C.minRR);
         Journal("skipped", lastNote); return false;
        }
     }
   if(InpFillRecheck)
     {
      string why = "";
      if(NewsBlocked(why) || !SpreadOk(s, why))
        { lastNote = "skipped at fill: " + why; Journal("skipped", lastNote); return false; }
     }
   double sl = Px(s.stop), tp = Px(s.target);
   double minDist = StopsLevel();
   if(MathAbs(price - sl) < minDist || MathAbs(tp - price) < minDist)
     { Journal("skipped", "stop or target closer than the broker allows"); return false; }
   string note;
   double lots = CalcLots(s.side, price, sl, note);
   if(lots <= 0) { Journal("skipped", note); lastNote = note; return false; }

   string comment = "TradeBot " + s.setup;
   bool ok = (s.side == 1) ? trade.Buy(lots, _Symbol, 0, sl, tp, comment) : trade.Sell(lots, _Symbol, 0, sl, tp, comment);
   if(!ok || (trade.ResultRetcode() != TRADE_RETCODE_DONE && trade.ResultRetcode() != TRADE_RETCODE_PLACED))
     {
      Journal("order failed", StringFormat("%d %s", trade.ResultRetcode(), trade.ResultRetcodeDescription()));
      return false;
     }
   ulong tk = MyPosition();
   if(tk > 0 && PositionSelectByTicket(tk))
     {
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      GlobalVariableSet(GV(tk, "risk"), MathAbs(openPrice - sl));   // 1R, kept after the stop moves
      GlobalVariableSet(GV(tk, "part"), 0);
     }
   lastNote = note;
   Journal("filled", StringFormat("%s %s %.2f lots at %s, SL %s, TP %s, R:R %.1f%s - %s",
                                  s.side == 1 ? "BUY" : "SELL", s.setup, lots, PS(price), PS(sl), PS(tp), s.rr,
                                  note == "" ? "" : " (" + note + ")", s.reasons));
   Screenshot(s.side == 1 ? "buy" : "sell");
   return true;
  }

// Confirmation: checked on every tick for "break" and sniper pullbacks, at each candle close for "close".
void CheckArmedTick()
  {
   bool sniper = C.sniperPct > 0;
   if(!armed || armedSig.trigger <= 0 || (!sniper && C.confirm != CONFIRM_BREAK)) return;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;
   if(armedSig.side == 1 ? tick.bid <= armedSig.stop : tick.ask >= armedSig.stop)
     { armed = false; Journal("order cancelled", "stop level traded before the confirmation"); return; }
   if(sniper)
     {
      if(armedSig.side == 1 ? tick.bid >= armedSig.target : tick.ask <= armedSig.target)
        { armed = false; Journal("order cancelled", "target reached without the pullback"); return; }
      if(armedSig.side == 1 ? tick.ask <= armedSig.trigger : tick.bid >= armedSig.trigger)
        { armed = false; OpenMarket(armedSig); }
      return;
     }
   if(armedSig.side == 1 ? tick.ask >= armedSig.trigger : tick.bid <= armedSig.trigger)
     {
      armed = false;
      OpenMarket(armedSig);
     }
  }

void CheckArmedBar()
  {
   if(!armed) return;
   int t = N - 1;
   if(C.confirm == CONFIRM_CLOSE && C.sniperPct <= 0)
     {
      if(armedSig.side == 1 ? R[t].low <= armedSig.stop : R[t].high >= armedSig.stop)
        { armed = false; Journal("order cancelled", "stop level traded before the confirmation"); return; }
      if(armedSig.side == 1 ? R[t].close > armedSig.trigger : R[t].close < armedSig.trigger)
        { armed = false; OpenMarket(armedSig); return; }
     }
   armedBarsLeft--;
   if(armed && armedBarsLeft <= 0)
     { armed = false; Journal("order cancelled", "not confirmed in time"); }
  }

//+------------------------------------------------------------------+
//| Position management                                              |
//+------------------------------------------------------------------+
// Partial profit: on every tick, once price has gone partialR x 1R in favour.
void ManagePartial()
  {
   if(C.partialR <= 0 || C.partialPct <= 0) return;
   ulong tk = MyPosition();
   if(tk == 0 || !PositionSelectByTicket(tk)) return;
   if(GlobalVariableCheck(GV(tk, "part")) && GlobalVariableGet(GV(tk, "part")) > 0) return;
   int side = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double risk = GlobalVariableCheck(GV(tk, "risk")) ? GlobalVariableGet(GV(tk, "risk")) : MathAbs(openPrice - PositionGetDouble(POSITION_SL));
   if(risk <= 0) return;
   double level = openPrice + side * C.partialR * risk;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;
   if(side == 1 ? tick.bid < level : tick.ask > level) return;
   double vol = PositionGetDouble(POSITION_VOLUME);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double part = NormalizeDouble(MathFloor(vol * C.partialPct / 100.0 / step + 1e-9) * step, LotDigits(step));
   if(part < vmin - 1e-12 || vol - part < vmin - 1e-12)
     {
      GlobalVariableSet(GV(tk, "part"), 1);
      Journal("partial skipped", StringFormat("%.3g lots can't be split", vol)); return;
     }
   if(trade.PositionClosePartial(tk, part))                // marked done only once it worked, so a failed close is retried
     {
      GlobalVariableSet(GV(tk, "part"), 1);
      Journal("partial", StringFormat("closed %.3g of %.3g lots at +%.1fR", part, vol, C.partialR));
     }
  }

// Break-even and trailing stop: at each candle close, only ever tightening.
void ManageStops()
  {
   ulong tk = MyPosition();
   if(tk == 0 || !PositionSelectByTicket(tk)) return;
   int t = N - 1;
   int side = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
   double risk = GlobalVariableCheck(GV(tk, "risk")) ? GlobalVariableGet(GV(tk, "risk")) : MathAbs(openPrice - sl);
   if(risk <= 0) return;
   int shift = iBarShift(_Symbol, PERIOD_CURRENT, (datetime)PositionGetInteger(POSITION_TIME));
   if(shift < 1) return;                                   // no closed candle since the entry yet
   double best = (side == 1) ? iHigh(_Symbol, PERIOD_CURRENT, iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, shift, 1))
                             : iLow(_Symbol, PERIOD_CURRENT, iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, shift, 1));
   double progress = side * (best - openPrice) / risk;
   double lastClose = R[t].close;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;
   double market = (side == 1) ? tick.bid : tick.ask, minDist = StopsLevel();
   double newSL = sl;
   string kind = "";

   double beLevel = openPrice;
   if(InpBEOffsetR > 0) beLevel = openPrice + side * (InpBEOffsetR * risk + (tick.ask - tick.bid));
   if(C.beR > 0 && progress >= C.beR && (side == 1 ? beLevel > newSL && beLevel < lastClose : beLevel < newSL && beLevel > lastClose))
     { newSL = beLevel; kind = "break-even"; }
   if(C.trail != TRAIL_NONE && progress >= C.trailStartR)
     {
      double level = 0;
      bool haveLevel = false;
      if(C.trail == TRAIL_ATR)
        { level = best - side * C.trailATR * A[t]; haveLevel = true; }
      else
        {
         int entryIdx = N - shift;                          // the entry candle in R[] (R[N-1] is shift 1)
         for(int i = NP - 1; i >= 0; i--)
            if(P[i].kind == -side && P[i].index >= entryIdx)
              { level = P[i].price - side * STOP_BUF_ATR * A[t]; haveLevel = true; break; }
        }
      if(haveLevel && (side == 1 ? level > newSL && level < lastClose : level < newSL && level > lastClose))
        { newSL = level; kind = "trailing stop"; }
     }
   newSL = Px(newSL);
   if(newSL == Px(sl) || kind == "") return;
   if(side == 1 ? newSL > market - minDist : newSL < market + minDist) return;   // too close to price for the broker
   if(trade.PositionModify(tk, newSL, tp))
      Journal("stop moved", StringFormat("%s to %s (+%.1fR reached)", kind, PS(newSL), progress));
  }

#include "TradeBotView.mqh"

//+------------------------------------------------------------------+
//| Event handlers                                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   LoadConfig();
   if(!ParseSkipHours(InpSkipHours))
     {
      Alert("TradeBot: can't read the hours \"", InpSkipHours, "\" - use server hours 0-23 like 8,9,21-23");
      return INIT_PARAMETERS_INCORRECT;
     }
   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetDeviationInPoints(50);
   long mode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   tradingPermitted = MQLInfoInteger(MQL_TESTER) || mode == ACCOUNT_TRADE_MODE_DEMO || InpAllowReal;
   if(!tradingPermitted)
      Alert("TradeBot: this is a REAL account and 'Allow trading a REAL account' is off - analysis only, no orders.");
   ENUM_TIMEFRAMES want = (InpPreset == PRESET_SCALP) ? PERIOD_M5 : PERIOD_H4;
   tfWarning = "";
   if(InpPreset != PRESET_CUSTOM && Period() != want)              // Custom runs on any timeframe
     {
      tfWarning = StringFormat("wrong timeframe: %s is built for %s charts, this one is %s - results untested",
                               InpPreset == PRESET_SCALP ? "Scalp" : "Swing", StringSubstr(EnumToString(want), 7),
                               StringSubstr(EnumToString(Period()), 7));
      Alert("TradeBot: ", tfWarning);
     }
   lastBar = 0;
   algoWarned = false;
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, PFX);
   Comment("");
  }

void OnTick()
  {
   if(tradingPermitted && AlgoOn())
     {
      ManagePartial();
      CheckArmedTick();
     }
   datetime bar0 = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(bar0 == lastBar) return;
   lastBar = bar0;

   if(!Analyse()) return;
   string status = tradingPermitted ? "trading" : "analysis only (real account)";
   bool algo = AlgoOn();
   if(tradingPermitted && !algo)
     {
      status = "Algo Trading is OFF - press the Algo Trading button in the toolbar (no orders until then)";
      if(!algoWarned) Alert("TradeBot: Algo Trading is off - setups are shown but no order can be sent. "
                            "Press the Algo Trading button in the toolbar, and tick Allow Algo Trading in the EA's Common tab.");
      algoWarned = true;
     }
   else if(algo)
      algoWarned = false;
   Signal s;
   ClearSignal(s);
   bool haveSignal = Setup(1, s) || Setup(-1, s);
   CheckAlerts(s, haveSignal);

   if(tradingPermitted && algo)
     {
      CheckArmedBar();
      ManageStops();
      string why = "";
      if(MyPosition() > 0)
         status = "in a trade";
      else if(armed)
         status = "waiting for confirmation";
      else if(!DailyLimitsOk(why) || !WeeklyLimitOk(why) || InCooldown(why))
         status = why;
      else if(haveSignal && Taken(R[N - 1].time))
         status = "this setup was already taken";
      else if(haveSignal)
        {
         MarkTaken(R[N - 1].time);
         if(!WhenOk(s, why) || NewsBlocked(why) || !SpreadOk(s, why))
           { Journal("skipped", why); status = why; lastNote = why; }
         else if(C.confirm == CONFIRM_NONE && C.sniperPct <= 0)
            OpenMarket(s);
         else
           {
            armed = true;
            armedSig = s;
            armedBarsLeft = C.sniperPct > 0 ? InpSniperBars : C.confirmBars;
            Journal("setup armed", StringFormat("%s %s: %s %s, SL %s, TP %s, R:R %.1f - %s",
                                                 s.side == 1 ? "LONG" : "SHORT", s.setup,
                                                 C.sniperPct > 0 ? "enter on a pullback to" :
                                                 C.confirm == CONFIRM_BREAK ? "enter on a break of" : "enter after a close beyond",
                                                 PS(s.trigger), PS(s.stop), PS(s.target), s.rr, s.reasons));
            Screenshot("setup");
            CheckArmedTick();                               // price may already be through the trigger
           }
        }
     }
   if(tfWarning != "" && (status == "trading" || status == "waiting for confirmation"))
      status = tfWarning;
   Draw(s, haveSignal);
   Panel(s, haveSignal, status);
  }
//+------------------------------------------------------------------+
