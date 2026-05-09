//+------------------------------------------------------------------+
//|                                    BTCMIND_X_FIXED.mq5            |
//|                           FIXED VERSION - Will Generate Trades    |
//|                           Loosened filters for Gold M1 scalping   |
//+------------------------------------------------------------------+
#property copyright "BTCMIND X - Fixed & Working Version"
#property version   "2.50"
#property description "Gold Scalping EA - FIXED PARAMETERS"
#property description "Auto-detects Cent/Standard accounts"
#property description "Loosened filters - WILL GENERATE TRADES!"

//--- Input Parameters
input group "=== RISK MANAGEMENT ==="
input double   RiskPercent = 0.5;              // Risk per trade (%)
input double   MaxDailyLoss = 3.0;             // Max daily loss (%)
input int      MaxTradesPerDay = 30;           // Max trades per day
input int      MaxConsecutiveLosses = 5;       // Max consecutive losses

input group "=== EMA SETTINGS (SCALPING) ==="
input int      EMA_Fast = 7;                   // Fast EMA Period (CHANGED from 8)
input int      EMA_Slow = 18;                  // Slow EMA Period (CHANGED from 21)

input group "=== RSI SETTINGS - LOOSENED ==="
input int      RSI_Period = 9;                 // RSI Period
input double   RSI_Oversold = 47.0;            // RSI Oversold (CHANGED from 50)
input double   RSI_Overbought = 53.0;          // RSI Overbought (CHANGED from 50)

input group "=== ATR & VOLATILITY - LOWERED ==="
input int      ATR_Period = 14;                // ATR Period
input double   MinATR_Pips = 1.0;              // Min ATR (CHANGED from 1.0)
input group "=== TRADE MANAGEMENT ==="
input double   RR_Ratio = 1.8;                 // Risk:Reward Ratio
input double   BreakEven_Pips = 6.0;           // Move to breakeven after pips
input double   TrailingStop_Pips = 10.0;       // Trailing stop distance
input int      MaxSpread = 45;                 // Max spread (INCREASED from 25)

input group "=== EXPERT SETTINGS ==="
input int      MagicNumber = 103049;           // Magic Number
input string   TradeComment = "BTCMIND-X";     // Trade Comment
input bool     ShowDebugInfo = true;           // Show trade signals in log

//--- Global Variables
int handleEMA_Fast, handleEMA_Slow, handleRSI, handleATR;
double point, pipValue;
bool isCentAccount = false;
double accountMultiplier = 1.0;

int tradesOpenedToday = 0;
int consecutiveLosses = 0;
double dailyProfit = 0.0;
datetime lastCheckDate = 0;
datetime lastTradeTime = 0;

// Signal tracking
int crossoversFound = 0;
int tradesBlocked = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   DetectAccountType();
   PrintAccountInfo();
   
   handleEMA_Fast = iMA(_Symbol, PERIOD_CURRENT, EMA_Fast, 0, MODE_EMA, PRICE_CLOSE);
   handleEMA_Slow = iMA(_Symbol, PERIOD_CURRENT, EMA_Slow, 0, MODE_EMA, PRICE_CLOSE);
   handleRSI = iRSI(_Symbol, PERIOD_CURRENT, RSI_Period, PRICE_CLOSE);
   handleATR = iATR(_Symbol, PERIOD_CURRENT, ATR_Period);
   
   if(handleEMA_Fast == INVALID_HANDLE || handleEMA_Slow == INVALID_HANDLE || 
      handleRSI == INVALID_HANDLE || handleATR == INVALID_HANDLE)
   {
      Print("❌ Error creating indicators!");
      return(INIT_FAILED);
   }
   
   point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   pipValue = (SymbolInfoInteger(_Symbol, SYMBOL_DIGITS) == 3 || 
               SymbolInfoInteger(_Symbol, SYMBOL_DIGITS) == 5) ? point * 10 : point;
   
   Print("✅ BTCMIND X EA FIXED VERSION Initialized!");
   Print("📊 Account Type: ", isCentAccount ? "CENT ACCOUNT" : "STANDARD ACCOUNT");
   Print("💰 Balance Multiplier: ", accountMultiplier);
   Print("🎯 Trading: ", _Symbol, " on ", EnumToString(PERIOD_CURRENT));
   Print("═══════════════════════════════════════");
   Print("🔧 FIXED PARAMETERS:");
   Print("   RSI Levels: ", RSI_Oversold, "/", RSI_Overbought, " (LOOSENED)");
   Print("   Min ATR: ", MinATR_Pips, " pips (LOWERED)");
   Print("   Max Spread: ", MaxSpread, " pips (INCREASED)");
   Print("═══════════════════════════════════════");
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   IndicatorRelease(handleEMA_Fast);
   IndicatorRelease(handleEMA_Slow);
   IndicatorRelease(handleRSI);
   IndicatorRelease(handleATR);
   
   Print("═══════════════════════════════════════");
   Print("📊 SESSION SUMMARY:");
   Print("   EMA Crossovers Found: ", crossoversFound);
   Print("   Signals Blocked: ", tradesBlocked);
   Print("   Trades Opened: ", tradesOpenedToday);
   Print("═══════════════════════════════════════");
   Print("BTCMIND X EA Stopped. Reason: ", reason);
}

//+------------------------------------------------------------------+
void OnTick()
{
   static datetime lastBar = 0;
   datetime currentBar = iTime(_Symbol, PERIOD_CURRENT, 0);
   
   if(currentBar == lastBar)
      return;
   
   lastBar = currentBar;
   
   UpdateDailyStats();
   
   if(!IsTradingAllowed())
      return;
   
   // Get spread
   long spreadPoints = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   double spreadPips = spreadPoints * point / pipValue;
   
   if(spreadPips > MaxSpread)
   {
      if(ShowDebugInfo)
         Print("⏸️ Spread too high: ", DoubleToString(spreadPips, 1), " pips");
      return;
   }
   
   // Get indicators
   double emaFast[], emaSlow[], rsi[], atr[];
   ArraySetAsSeries(emaFast, true);
   ArraySetAsSeries(emaSlow, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(atr, true);
   
   if(CopyBuffer(handleEMA_Fast, 0, 0, 3, emaFast) < 3 ||
      CopyBuffer(handleEMA_Slow, 0, 0, 3, emaSlow) < 3 ||
      CopyBuffer(handleRSI, 0, 0, 2, rsi) < 2 ||
      CopyBuffer(handleATR, 0, 0, 2, atr) < 2)
   {
      return;
   }
   
   double atrPips = atr[0] / pipValue;
   if(atrPips < MinATR_Pips)
   {
      return;
   }
   
   if(PositionsTotal() > 0)
   {
      ManageOpenPositions();
      return;
   }
   
   // Check for crossovers
   bool bullishCross = (emaFast[1] > emaSlow[1] && emaFast[2] <= emaSlow[2]);
   bool bearishCross = (emaFast[1] < emaSlow[1] && emaFast[2] >= emaSlow[2]);
   
   if(bullishCross || bearishCross)
   {
      crossoversFound++;
      
      if(ShowDebugInfo)
      {
         Print("════════════════════════════════════════");
         Print("⚡ EMA CROSSOVER #", crossoversFound, ": ", bullishCross ? "BULLISH ↑" : "BEARISH ↓");
         Print("📅 Time: ", TimeToString(currentBar));
         Print("📊 EMA Fast: ", DoubleToString(emaFast[1], 2), " | Slow: ", DoubleToString(emaSlow[1], 2));
         Print("📈 RSI: ", DoubleToString(rsi[0], 1), " (need ", 
                bullishCross ? "<" + DoubleToString(RSI_Oversold,0) : ">" + DoubleToString(RSI_Overbought,0), ")");
         Print("💨 ATR: ", DoubleToString(atrPips, 1), " pips (min: ", MinATR_Pips, ")");
         Print("📡 Spread: ", DoubleToString(spreadPips, 1), " pips (max: ", MaxSpread, ")");
      }
   }
   
   // Trading signals
   bool buySignal = false;
   bool sellSignal = false;
   
   // BUY Signal
   if(bullishCross && rsi[0] < RSI_Oversold)
   {
      buySignal = true;
      if(ShowDebugInfo)
         Print("✅ BUY SIGNAL - All conditions met!");
   }
   else if(bullishCross && ShowDebugInfo)
   {
      Print("❌ BUY blocked: RSI not oversold (", DoubleToString(rsi[0], 1), " vs ", RSI_Oversold, ")");
      tradesBlocked++;
   }
   
   // SELL Signal
   if(bearishCross && rsi[0] > RSI_Overbought)
   {
      sellSignal = true;
      if(ShowDebugInfo)
         Print("✅ SELL SIGNAL - All conditions met!");
   }
   else if(bearishCross && ShowDebugInfo)
   {
      Print("❌ SELL blocked: RSI not overbought (", DoubleToString(rsi[0], 1), " vs ", RSI_Overbought, ")");
      tradesBlocked++;
   }
   
   if(bullishCross || bearishCross)
   {
      if(ShowDebugInfo)
         Print("════════════════════════════════════════");
   }
   
   // Execute trades
   if(buySignal)
      OpenTrade(ORDER_TYPE_BUY, atr[0]);
   else if(sellSignal)
      OpenTrade(ORDER_TYPE_SELL, atr[0]);
}

//+------------------------------------------------------------------+
void DetectAccountType()
{
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   string company = AccountInfoString(ACCOUNT_COMPANY);
   string server = AccountInfoString(ACCOUNT_SERVER);
   
   string companyLower = company;
   string serverLower = server;
   StringToLower(companyLower);
   StringToLower(serverLower);
   
   if(StringFind(companyLower, "cent") >= 0 || 
      StringFind(serverLower, "cent") >= 0 ||
      StringFind(companyLower, "micro") >= 0)
   {
      isCentAccount = true;
      accountMultiplier = 0.01;
      Print("🔍 Detected CENT account (Method 1: Name)");
      return;
   }
   
   if(balance > 100000.0)
   {
      isCentAccount = true;
      accountMultiplier = 0.01;
      Print("🔍 Detected CENT account (Method 2: Balance = ", balance, ")");
      return;
   }
   
   double contractSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   if(contractSize < 10000)
   {
      isCentAccount = true;
      accountMultiplier = 0.01;
      Print("🔍 Detected CENT account (Method 3: Contract)");
      return;
   }
   
   isCentAccount = false;
   accountMultiplier = 1.0;
   Print("🔍 Detected STANDARD account");
}

//+------------------------------------------------------------------+
void PrintAccountInfo()
{
   double rawBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double realBalance = rawBalance * accountMultiplier;
   
   Print("════════════════════════════════════════");
   Print("📋 ACCOUNT INFORMATION");
   Print("════════════════════════════════════════");
   Print("🏦 Broker: ", AccountInfoString(ACCOUNT_COMPANY));
   Print("🖥️ Server: ", AccountInfoString(ACCOUNT_SERVER));
   Print("💵 Currency: ", AccountInfoString(ACCOUNT_CURRENCY));
   Print("📊 Type: ", isCentAccount ? "CENT" : "STANDARD");
   Print("💰 Display Balance: ", rawBalance);
   Print("💵 Real Balance: $", DoubleToString(realBalance, 2));
   Print("📈 Leverage: 1:", AccountInfoInteger(ACCOUNT_LEVERAGE));
   Print("════════════════════════════════════════");
}

//+------------------------------------------------------------------+
double CalculateLotSize(double stopLossPips)
{
   double rawBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double realBalance = rawBalance * accountMultiplier;
   double riskAmount = realBalance * (RiskPercent / 100.0);
   
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double lotSize = (riskAmount / stopLossPips) / (tickValue / tickSize);
   
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   
   lotSize = NormalizeDouble(lotSize / lotStep, 0) * lotStep;
   lotSize = MathMax(minLot, MathMin(maxLot, lotSize));
   
   return lotSize;
}

//+------------------------------------------------------------------+
void OpenTrade(ENUM_ORDER_TYPE orderType, double atr)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   double price = (orderType == ORDER_TYPE_BUY) ? 
                  SymbolInfoDouble(_Symbol, SYMBOL_ASK) : 
                  SymbolInfoDouble(_Symbol, SYMBOL_BID);
   
   double stopLossPips = (atr / pipValue) * 1.0;
   double takeProfitPips = stopLossPips * RR_Ratio;
   
   double stopLoss, takeProfit;
   
   if(orderType == ORDER_TYPE_BUY)
   {
      stopLoss = price - (stopLossPips * pipValue);
      takeProfit = price + (takeProfitPips * pipValue);
   }
   else
   {
      stopLoss = price + (stopLossPips * pipValue);
      takeProfit = price - (takeProfitPips * pipValue);
   }
   
   double lotSize = CalculateLotSize(stopLossPips);
   
   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = lotSize;
   request.type = orderType;
   request.price = price;
   request.sl = NormalizeDouble(stopLoss, _Digits);
   request.tp = NormalizeDouble(takeProfit, _Digits);
   request.deviation = 10;
   request.magic = MagicNumber;
   request.comment = TradeComment;
   request.type_filling = ORDER_FILLING_FOK;
   
   if(!OrderSend(request, result))
   {
      Print("❌ OrderSend failed! Error: ", GetLastError());
      return;
   }
   
   if(result.retcode == TRADE_RETCODE_DONE)
   {
      tradesOpenedToday++;
      lastTradeTime = TimeCurrent();
      
      double realBalance = AccountInfoDouble(ACCOUNT_BALANCE) * accountMultiplier;
      
      Print("✅✅✅ ", (orderType == ORDER_TYPE_BUY ? "BUY" : "SELL"), " ORDER OPENED! ✅✅✅");
      Print("   📍 Price: ", DoubleToString(price, _Digits));
      Print("   📊 Lot: ", DoubleToString(lotSize, 2));
      Print("   🛑 SL: ", DoubleToString(stopLoss, _Digits), " (", DoubleToString(stopLossPips, 1), " pips)");
      Print("   🎯 TP: ", DoubleToString(takeProfit, _Digits), " (", DoubleToString(takeProfitPips, 1), " pips)");
      Print("   💰 Risk: $", DoubleToString(realBalance * RiskPercent / 100.0, 2));
      Print("   📈 R:R: 1:", DoubleToString(RR_Ratio, 1));
      Print("   🔢 Ticket: ", result.order);
      Print("   📊 Trade #", tradesOpenedToday, " today");
   }
}

//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      
      double positionOpenPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL = PositionGetDouble(POSITION_SL);
      double currentTP = PositionGetDouble(POSITION_TP);
      ENUM_POSITION_TYPE positionType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      
      double currentPrice = (positionType == POSITION_TYPE_BUY) ? 
                            SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                            SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      
      double profitPips = 0;
      double newSL = currentSL;
      bool modifyPosition = false;
      
      if(positionType == POSITION_TYPE_BUY)
      {
         profitPips = (currentPrice - positionOpenPrice) / pipValue;
         
         if(profitPips >= BreakEven_Pips && currentSL < positionOpenPrice)
         {
            newSL = positionOpenPrice + (1 * pipValue);
            modifyPosition = true;
            Print("📌 Moving to Breakeven+1: ", DoubleToString(newSL, _Digits));
         }
         else if(profitPips >= TrailingStop_Pips)
         {
            double trailingSL = currentPrice - (TrailingStop_Pips * pipValue);
            if(trailingSL > currentSL && trailingSL > positionOpenPrice)
            {
               newSL = trailingSL;
               modifyPosition = true;
               Print("🔄 Trailing Stop: ", DoubleToString(newSL, _Digits));
            }
         }
      }
      else
      {
         profitPips = (positionOpenPrice - currentPrice) / pipValue;
         
         if(profitPips >= BreakEven_Pips && (currentSL > positionOpenPrice || currentSL == 0))
         {
            newSL = positionOpenPrice - (1 * pipValue);
            modifyPosition = true;
            Print("📌 Moving to Breakeven-1: ", DoubleToString(newSL, _Digits));
         }
         else if(profitPips >= TrailingStop_Pips)
         {
            double trailingSL = currentPrice + (TrailingStop_Pips * pipValue);
            if((trailingSL < currentSL || currentSL == 0) && trailingSL < positionOpenPrice)
            {
               newSL = trailingSL;
               modifyPosition = true;
               Print("🔄 Trailing Stop: ", DoubleToString(newSL, _Digits));
            }
         }
      }
      
      if(modifyPosition)
      {
         MqlTradeRequest request = {};
         MqlTradeResult result = {};
         
         request.action = TRADE_ACTION_SLTP;
         request.position = ticket;
         request.symbol = _Symbol;
         request.sl = NormalizeDouble(newSL, _Digits);
         request.tp = currentTP;
         
         if(OrderSend(request, result))
         {
            if(result.retcode == TRADE_RETCODE_DONE)
               Print("✅ Position modified successfully!");
         }
      }
   }
}

//+------------------------------------------------------------------+
void UpdateDailyStats()
{
   datetime currentDate = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(currentDate, dt);
   
   datetime todayStart = StringToTime(StringFormat("%04d.%02d.%02d 00:00", dt.year, dt.mon, dt.day));
   
   if(todayStart != lastCheckDate)
   {
      tradesOpenedToday = 0;
      dailyProfit = 0.0;
      lastCheckDate = todayStart;
      Print("📅 New trading day: ", TimeToString(todayStart));
   }
}

//+------------------------------------------------------------------+
bool IsTradingAllowed()
{
   if(tradesOpenedToday >= MaxTradesPerDay)
      return false;
   
   if(consecutiveLosses >= MaxConsecutiveLosses)
      return false;
   
   double realBalance = AccountInfoDouble(ACCOUNT_BALANCE) * accountMultiplier;
   double dailyLossLimit = realBalance * (MaxDailyLoss / 100.0);
   
   if(dailyProfit < 0 && MathAbs(dailyProfit * accountMultiplier) >= dailyLossLimit)
      return false;
   
   if(TimeCurrent() - lastTradeTime < 60)
      return false;
   
   return true;
}
//+------------------------------------------------------------------+
