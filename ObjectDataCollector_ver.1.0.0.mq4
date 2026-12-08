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

      // Упорядочим бары: bar1 <= bar2
      int bar1 = g_firstBar;
      int bar2 = secondBar;
      if(bar2 < bar1)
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

   // В будущем: передать параметры в функцию создания объекта и в функции сбора данных
}

//+-----------------------------------------------------------------------------------------------------------+
//| Пользовательские функции                                                                                  |
//+-----------------------------------------------------------------------------------------------------------+
// (Доп. вспомогательные функции можно добавить далее)
//+-----------------------------------------------------------------------------------------------------------+