# CorvusJS UI — пример редактора и отладчика

Это учебный Lazarus/LCL-пример, который показывает, как встроить
`TJSEngine` в настольное приложение: отредактировать JavaScript, выполнить
его, поставить breakpoint, пройти по шагам и посмотреть стек, локальные
переменные и watch-выражения.

Пример намеренно небольшой. Он не является полноценной IDE: нет проекта,
нескольких файлов, сохранения breakpoint-ов между запусками, удалённой
отладки и фонового выполнения. Зато весь путь «редактор → движок →
отладчик → UI» виден в одном модуле `mainunit.pas`.

## Что умеет

- Редактор JavaScript с подсветкой синтаксиса SynEdit.
- Открытие, сохранение и создание нового `.js`-файла.
- Запуск без отладчика (`Run`).
- Отладка с breakpoint-ами по строкам.
- Пошаговое выполнение: Step Into, Step Over, Step Out.
- Continue и Stop на паузе.
- Call Stack с выбором кадра.
- Locals для выбранного кадра.
- Watch: вычисление выражения в выбранном кадре. Вкладка видна только на
  паузе отладчика; результаты сохраняются в истории.
- Output: `print(...)`, сообщения примера и ошибки движка.
- Status Bar: причина паузы, source и текущая строка.
- Подсветка строк: light-red фон у breakpoint-ов, light-yellow — текущая
  строка остановки отладчика.
- Watch содержит строку ввода, кнопку `Evaluate` и историю результатов;
  если список пуст, показывается подсказка. Вне паузы вкладка скрыта.

## Требования

- Free Pascal 3.2.2+ в режиме ObjFPC.
- Lazarus с установленными пакетами:
  - `LCL`;
  - `SynEdit`;
  - `SynEditDsgn` (нужен для проекта, который использует SynEdit).
- Linux x86_64 с GTK2 — основная конфигурация.
- Windows x86_64: проект успешно собирается кросс-компиляцией в build mode
  `Win32`; результат — `CorvusJSui.exe` (GUI PE32+).
- Исходники движка находятся в `src/`; проект уже содержит `../src` в
  `OtherUnitFiles`.

## Сборка

Из корня репозитория:

```sh
lazbuild --build-mode=Linux ui/CorvusJSui.lpi
```

Или из каталога `ui/`:

```sh
lazbuild --build-mode=Linux CorvusJSui.lpi
```

Если проект открыт в Lazarus IDE, выберите нужный build mode: `Linux` или
`Win32`.

Сборка под Windows x86_64 (проверена):

```sh
lazbuild --build-mode=Win32 CorvusJSui.lpi
```

Результат: `CorvusJSui.exe` (PE32+ GUI executable).

Готовый бинарник:

```sh
./ui/CorvusJSui
```

`lazbuild` должен быть доступен в `PATH`; в fpcupdeluxe-установке он обычно
лежит в `<fpcupdeluxe>/lazarus/lazbuild`.

## Быстрый старт

1. Запустите `./ui/CorvusJSui`.
2. Нажмите `F5` (`Run`) — в Output появятся строки `fib(...)` и `total`.
3. `Debug` (`F9`) всегда останавливается на входе, поэтому Step-кнопки
   становятся активными сразу.
4. Чтобы остановиться в конкретном месте, поставьте breakpoint:
   - щёлкните нужную строку в редакторе;
   - нажмите `Ctrl+F8` или кнопку `Breakpoint`.
5. На паузе:
   - `F5`/`Continue` — продолжить;
   - `F8`/`Step Into` — войти в функцию;
   - `F7`/`Step Over` — выполнить строку целиком;
   - `Shift+F8`/`Step Out` — выйти из функции;
   - `Shift+F5`/`Stop` — отменить выполнение.
6. Откройте вкладки `Call Stack`, `Locals`, `Watch`, чтобы посмотреть
   состояние на паузе.

## Горячие клавиши

| Действие | Клавиши |
|---|---|
| Новый файл | `Ctrl+N` |
| Открыть | `Ctrl+O` |
| Сохранить | `Ctrl+S` |
| Запустить | `F5` |
| Запустить под отладчиком | `F9` |
| Продолжить на паузе | `F5` |
| Step Into | `F8` |
| Step Over | `F7` |
| Step Out | `Shift+F8` |
| Stop на паузе | `Shift+F5` |
| Переключить breakpoint | `Ctrl+F8` |
| Выход | `Alt+X` |

## Демонстрационная программа

При старте в редактор загружается небольшой пример с `fib(n)`, циклом и
`print(...)`:

```js
function fib(n) {
  if (n < 2) return n;
  return fib(n - 1) + fib(n - 2);
}

var total = 0;
for (var i = 0; i < 7; i++) {
  var value = fib(i);
  total += value;
  print("fib(" + i + ") = " + value);
}
print("total = " + total);
```

Он удобен для отладки: `fib` создаёт вложенные кадры, а цикл позволяет
проверить повторные попадания в breakpoint и работу Continue.

## Как это устроено

### Владение движком

`TMainForm` создаёт один `TJSEngine` в `FormCreate` и освобождает его в
`FormDestroy`. Перед освобождением снимается `OnDebugPause`, чтобы движок
не вызвал UI после уничтожения формы.

### `print`

В `FormCreate` регистрируется глобальная native-функция:

```pascal
FEngine.RegisterFunction('print', @PrintCallback, Self);
```

`PrintCallback` соединяет аргументы пробелом и пишет строку в `Output`.
Это тот же приём, который использует CLI, только вывод идёт в `TMemo`, а не
в stdout.

### Breakpoint-ы

Breakpoint-ы в примере — номера строк редактора (`TBreakpointLine`).
Перед debug-запуском `RebuildBreakpoints` вызывает:

```pascal
FEngine.ClearAllBreakpoints;
FEngine.SetBreakpoint(FSourceName, Line);
```

`FSourceName` — имя, под которым исходник передан в `Evaluate`. Оно должно
совпадать с именем в breakpoint-ах. При открытии файла именем становится
basename файла; breakpoint-ы очищаются, потому что относятся к другому
файлу.

### Синхронная пауза

`TJSEngine` вызывает `OnDebugPause` синхронно из VM. Пока callback не
вернётся, `Evaluate` не продолжается. Пример использует упрощённую схему:

1. `DebugPauseHandler` заполняет Call Stack/Locals и выставляет `FAtPause`.
2. Пока `FAtPause`, вызывается `Application.ProcessMessages`, чтобы кнопки
   и меню продолжали работать.
3. Кнопка Continue/Step/Stop записывает команду в `FCommand` и сбрасывает
   `FAtPause`.
4. Callback применяет команду: `DebugContinue`, `DebugStepInto`,
   `DebugStepOver`, `DebugStepOut`; для Stop сначала вызывается
   `RequestCancel`, затем `DebugContinue`.

Важное ограничение: на паузе нельзя вызывать `Evaluate`,
`ProcessDeferred` и `CollectGarbage`; можно читать кадры/переменные и
выполнять `DebugEvaluate` (watch). Это ограничение самого движка.

### Потоки

Пример однопоточный. `Application.ProcessMessages` внутри паузы — это
компромисс для учебного кода. В production-приложении лучше запускать
`Evaluate` в отдельном потоке, а UI обновлять через
`TThread.Synchronize`/`Queue` и отдельный протокол команд отладчика.
Host-обёртка `TJSEngineRunner` (`docs/ARCHITECTURE.md` §15.83,
`docs/USER_API_MANUAL.md` §8.5, реализована) инкапсулирует такую схему:
приватный `TJSEngine` на своём `TThread`, `Poll` или `OnEvent`,
`Cancel`/`Pause` и результаты без передачи `TJSValue` между потоками.

## Ограничения примера

- Нет отдельных маркеров breakpoint-ов в gutter; строки подсвечиваются
  фоном, а текущая строка отладчика выделяется другим цветом.
- Нет паузы «извне» во время обычного `Run`: пока `Evaluate` выполняется,
  главный поток занят. Остановка доступна на паузе отладчика.
- `Debug` стартует с паузой на входе; это упрощает первый шаг, но не
  является обязательной семантикой для полноценной IDE.
- Breakpoint-ы не сохраняются в файл.
- Нет проекта, дерева файлов, автодополнения и рефакторинга.
- Нет удалённой отладки и DAP; сам пример однопоточный, а фоновый запуск
  доступен через отдельную host-обёртку `TJSEngineRunner` (см. выше; в этом
  примере не используется).
- `print` поддерживает только простой вывод; `console.log` не
  регистрируется.
- Ошибки показываются текстом в Output; отдельного окна исключений нет.

## Если сборка не проходит

- `Can't find unit jscore` — проверьте, что в `CorvusJSui.lpi` есть
  `OtherUnitFiles Value="../src"`.
- `Can't find unit SynEdit` — установите пакет SynEdit в Lazarus или
  укажите правильные пути пакетов в `.lpi`.
- `lazbuild: command not found` — добавьте каталог Lazarus в `PATH` или
  запускайте `lazbuild` по полному пути.
- Приложение не открывает окно — проверьте `DISPLAY`/GTK2 и доступ к
  графической сессии.

## Файлы

- `mainunit.pas` — вся логика примера.
- `mainunit.lfm` — минимальный каркас формы; toolbar и вкладки создаются
  программно.
- `CorvusJSui.lpr` — точка входа LCL.
- `CorvusJSui.lpi` — проект Lazarus; содержит `../src` в search path.
