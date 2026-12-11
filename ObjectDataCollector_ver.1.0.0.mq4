//+-----------------------------------------------------------------------------------------------------------+
//|                                                                                       ObjectDataCollector |
//+-----------------------------------------------------------------------------------------------------------+
#property copyright "Copyright 2026, Andy Dufresne"
#property version   "1.00"
#property strict
//+-----------------------------------------------------------------------------------------------------------+
//| Глобальный уровень                                                                                        |
//+-----------------------------------------------------------------------------------------------------------+

// Режимы рисования: 0 - нет режима, 1..4 - соответствуют клавишам 1..4
int    g_activeMode         = 0;

// Логика захвата кликов
bool   g_waitingForSecond   = false;   // флаг ожидания второго клика
int    g_firstBar           = -1;      // индекс первого бара

//+---Прототипы функций----------------------------------------------------------------------------------------+
int    GetBarFromXY(const int x, const int y);
void   OnBarsSelected(const int mode, const int bar1, const int bar2);

//+-----------------------------------------------------------------------------------------------------------+
//| Основные функции                                                                                          |
//+-----------------------------------------------------------------------------------------------------------+
int OnInit()
{
   // Инициализация состояния советника
   g_activeMode       = 0;
   g_waitingForSecond = false;
   g_firstBar         = -1;

   Print("ObjectDataCollector initialized. Waiting for key toggle (press 1..4 to toggle mode) and two clicks.");
   return(INIT_SUCCEEDED);
}
//+-----------------------------------------------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Очистка состояния при удалении
   g_activeMode       = 0;
   g_waitingForSecond = false;
   g_firstBar         = -1;
}
//+-----------------------------------------------------------------------------------------------------------+
void OnTick()
{
   // Здесь логика тиков не требуется для шага 2
}
//+-----------------------------------------------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   // Обрабатываем нажатия/отпуски клавиш и клики мыши

      // Нажатие клавиши — переключение режима по нажатию (toggle)
   if(id == CHARTEVENT_KEYDOWN)
   {
      int key = (int)lparam; // код нажатой клавиши
      // Клавиши '1'..'4' имеют ASCII-коды 49..52
      if(key >= 49 && key <= 52)
      {
         int desiredMode = key - 48; // 1..4

         if(g_activeMode == desiredMode)
         {
            // если тот же режим уже активен — выключаем его
            PrintFormat("Mode %d: toggled off.", desiredMode);
            g_activeMode = 0;
            g_waitingForSecond = false;
            g_firstBar = -1;
         }
         else
         {
            // включаем выбранный режим
            g_activeMode = desiredMode;
            g_waitingForSecond = false;
            g_firstBar = -1;
            PrintFormat("Mode %d: toggled on. Ready to capture two clicks.", g_activeMode);
         }

         // В будущем: обновить лейбл режима (если реализован)
      }
      return;
   }


   

   // Клик мыши по графику
   if(id == CHARTEVENT_CLICK)
   {
      // Игнорируем клики если режим не активен
      if(g_activeMode == 0)
         return;

      int x = (int)lparam;
      int y = (int)dparam;

      int clickedBar = GetBarFromXY(x, y);
      if(clickedBar < 0)
      {
         Print("Click is outside chart bars area or conversion failed.");
         return;
      }

      // Первый клик
      if(g_firstBar == -1)
      {
         g_firstBar = clickedBar;
         g_waitingForSecond = true;
         // Сообщение для отладки
         PrintFormat("Mode %d: first click captured. bar=%d time=%s",
                     g_activeMode, g_firstBar, TimeToString(Time[g_firstBar], TIME_DATE|TIME_SECONDS));
         return;
      }

      // Второй клик
      int secondBar = clickedBar;
      PrintFormat("Mode %d: second click captured. bar=%d time=%s",
                  g_activeMode, secondBar, TimeToString(Time[secondBar], TIME_DATE|TIME_SECONDS));

            // Упорядочим бары по времени: bar1 — более ранний (меньшее время), bar2 — более поздний
      int bar1 = g_firstBar;
      int bar2 = secondBar;
      if(Time[bar2] < Time[bar1])
      {
         int tmp = bar1; bar1 = bar2; bar2 = tmp;
      }


      // Передаём в обработчик выбранных баров (создание объектов будет реализовано на следующем шаге)
      OnBarsSelected(g_activeMode, bar1, bar2);

      // Сброс состояния ожидания второго клика, но режим остаётся активным пока держат клавишу
      g_firstBar = -1;
      g_waitingForSecond = false;
   }
}
//+-----------------------------------------------------------------------------------------------------------+

//+---Вспомогательные функции----------------------------------------------------------------------------------+

// Получить индекс бара по координатам клика (x,y)
int GetBarFromXY(const int x, const int y)
{
   // Попытка преобразования экранных координат в время/цену
   datetime clickTime = 0;
      double   clickPrice = 0.0;
      int      window = 0;

      // ChartXYToTimePrice доступна начиная с build600; возвращает true при успешном преобразовании
      if(!ChartXYToTimePrice(ChartID(), x, y, window, clickTime, clickPrice))
      {
         PrintFormat("ChartXYToTimePrice failed for x=%d y=%d", x, y);
         return(-1);
      }

   // Находим ближайший бар по времени
   int barIndex = iBarShift(Symbol(), Period(), clickTime, true);
   if(barIndex == -1)
   {
      PrintFormat("iBarShift: bar not found for time %s", TimeToString(clickTime, TIME_DATE|TIME_SECONDS));
      return(-1);
   }

   return(barIndex);
}

// Обработчик выбранной пары баров. На этом шаге просто логируем данные,
// создание графических объектов будет реализовано в следующем шаге.
// Счётчик для уникальных имён объектов
int g_objCounter = 0;

// Цвета для типов объектов
int COLOR_TREND      = clrBlue;
int COLOR_IMPULSE    = clrRed;
int COLOR_PATTERN_C  = clrAqua;
int COLOR_PATTERN_R  = clrMagenta;

// Вспомогательные функции для создания объектов формаций
string MakeObjectName(const string type, const datetime t1, const datetime t2)
{
   g_objCounter++;
   return(StringFormat("ODC_%s_%d_%d_%d", type, (int)t1, (int)t2, g_objCounter));
}

// Округление времени к ближайшей границе M5 (300 секунд)
datetime SnapTimeToM5(const datetime t)
{
   int periodSeconds = 5 * 60;
   return(t - (t % periodSeconds));
}

// Нормализация цены по числу знаков символа
double NormalizePrice(const double price)
{
   return(NormalizeDouble(price, (int)Digits));
}

void CreateFormationObject(const int mode, const int bar1, const int bar2)
{
   if(bar1 < 0 || bar2 < 0)
   {
      Print("CreateFormationObject: invalid bar indices");
      return;
   }

   string typeName = "unknown";
   int current_clr = clrWhite;

   // Определяем тип и вычисляем координаты
   datetime time1 = Time[bar1];
   datetime time2 = Time[bar2];

   // Snap времена к M5
   time1 = SnapTimeToM5(time1);
   time2 = SnapTimeToM5(time2);

   double price1 = 0.0;
   double price2 = 0.0;

   switch(mode)
   {
      case 1: // trend
      {
         typeName = "trend";
         current_clr = COLOR_TREND;
         // Определяем направление тренда по Low
         if(Low[bar2] > Low[bar1])
         {
            // up
            price1 = Low[bar1];
            price2 = Low[bar2];
         }
         else
         {
            // down
            price1 = High[bar1];
            price2 = High[bar2];
         }

         price1 = NormalizePrice(price1);
         price2 = NormalizePrice(price2);

         string name = MakeObjectName(typeName, time1, time2);
         // Создаём OBJ_TREND с двумя точками
         if(!ObjectCreate(0, name, OBJ_TREND, 0, time1, price1, time2, price2))
         {
            PrintFormat("Failed to create trend object %s", name);
            return;
         }

         ObjectSetInteger(0, name, OBJPROP_COLOR, current_clr);
         ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, name, OBJPROP_RAY_LEFT, false);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);

         PrintFormat("Created trend object %s: t1=%s p1=%.5f, t2=%s p2=%.5f",
                     name, TimeToString(time1, TIME_DATE|TIME_SECONDS), price1,
                     TimeToString(time2, TIME_DATE|TIME_SECONDS), price2);
      }
      break;

      case 2: // impulse
      {
         typeName = "impulse";
         current_clr = COLOR_IMPULSE;
         // Направление по Close
         if(Close[bar2] > Close[bar1])
         {
            // up
            price1 = Low[bar1];
            price2 = High[bar2];
         }
         else
         {
            // down
            price1 = High[bar1];
            price2 = Low[bar2];
         }

         price1 = NormalizePrice(price1);
         price2 = NormalizePrice(price2);

         string name = MakeObjectName(typeName, time1, time2);
         if(!ObjectCreate(0, name, OBJ_TREND, 0, time1, price1, time2, price2))
         {
            PrintFormat("Failed to create impulse object %s", name);
            return;
         }

         ObjectSetInteger(0, name, OBJPROP_COLOR, current_clr);
         ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, name, OBJPROP_RAY_LEFT, false);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);

         PrintFormat("Created impulse object %s: t1=%s p1=%.5f, t2=%s p2=%.5f",
                     name, TimeToString(time1, TIME_DATE|TIME_SECONDS), price1,
                     TimeToString(time2, TIME_DATE|TIME_SECONDS), price2);
      }
      break;

            case 3: // pattern_continuation
      case 4: // pattern_reversal
      {
         if(mode == 3) { typeName = "pattern_continuation"; current_clr = COLOR_PATTERN_C; }
         else           { typeName = "pattern_reversal"; current_clr = COLOR_PATTERN_R; }

         // Вычисляем границы диапазона баров (включительно) и находим max High и min Low
         int startBar = MathMin(bar1, bar2);
         int endBar   = MathMax(bar1, bar2);

         double topPrice = High[startBar];
         double bottomPrice = Low[startBar];

         for(int i = startBar; i <= endBar; i++)
         {
            if(High[i] > topPrice) topPrice = High[i];
            if(Low[i] < bottomPrice) bottomPrice = Low[i];
         }

         topPrice = NormalizePrice(topPrice);
         bottomPrice = NormalizePrice(bottomPrice);

         string name = MakeObjectName(typeName, time1, time2);
         // Для прямоугольника указываем верхнюю точку (max High) в первой координате и нижнюю (min Low) во второй
         if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, time1, topPrice, time2, bottomPrice))
         {
            PrintFormat("Failed to create rectangle object %s", name);
            return;
         }

         ObjectSetInteger(0, name, OBJPROP_COLOR, current_clr);
         ObjectSetInteger(0, name, OBJPROP_BACK, true);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_SOLID);

         PrintFormat("Created pattern object %s: t1=%s top=%.5f, t2=%s bottom=%.5f",
                     name, TimeToString(time1, TIME_DATE|TIME_SECONDS), topPrice,
                     TimeToString(time2, TIME_DATE|TIME_SECONDS), bottomPrice);
      }
      break;

      default:
         PrintFormat("CreateFormationObject: unknown mode %d", mode);
         return;
   }
}


void OnBarsSelected(const int mode, const int bar1, const int bar2)
{
   string modeName = "unknown";
   switch(mode)
   {
      case 1: modeName = "trend"; break;
      case 2: modeName = "impulse"; break;
      case 3: modeName = "pattern_continuation"; break;
      case 4: modeName = "pattern_reversal"; break;
   }

   PrintFormat("OnBarsSelected: mode=%d (%s), bar1=%d (%s), bar2=%d (%s)",
               mode, modeName,
               bar1, TimeToString(Time[bar1], TIME_DATE|TIME_SECONDS),
               bar2, TimeToString(Time[bar2], TIME_DATE|TIME_SECONDS));

   // Создаём объект формации с привязкой времени к M5 и нормализацией цен
   CreateFormationObject(mode, bar1, bar2);

   // В будущем: передать параметры в функцию сбора данных
}


//+-----------------------------------------------------------------------------------------------------------+
//| Пользовательские функции                                                                                  |
//+-----------------------------------------------------------------------------------------------------------+
// (Доп. вспомогательные функции можно добавить далее)
//+-----------------------------------------------------------------------------------------------------------+