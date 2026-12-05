# AGENTS.md — как работать в проекте Insecticide

Входная точка для агента. Читай целиком до первой правки.

## 1. Что это

Пошаговый изометрический тактический шутер на Godot 4.7.2. Отряд из четырёх бойцов зачищает научную станцию, занятую гигантскими насекомыми. Есть бой, улей, лут-ящики, редактор уровней и короткая кампания.

Рабочий каталог: `C:\Users\Family\projects\insecticide`.

## 2. Карта репозитория

```
data/                 контент-источник: юниты, оружие, враги, боссы, атаки, предметы, карты
game/                 проект Godot
  project.godot
  autoload/
    content_db.gd     загрузка data/*.json (юниты, оружие, враги, карты)
    game.gd           текущий бой, карта, кампания (station_02 -> station_01)
    tuning.gd         tunables + override в user://
    settings.gd       звук/графика, user://settings.json
    save_system.gd    сохранение/загрузка боя в user://save_1.json
  sim/                чистая логика без сцен — тестируется headless
    grid.gd           сетка 4-направления, void-клетки, props, wall_kind
    pathfinder.gd     A* по 4 направлениям
    line_of_sight.gd  видимость по центрам клеток
    dice.gd           разбор "2d6-1", распределения
    combat.gd         урон, броня, преимущество, предпросмотр шанса
    sim_state.gd      состояние боя: юниты, ходы, действия, ИИ, лут, улей
  view/
    main.gd           приложение: бой, пауза, кампания, редактор, CLI-режимы
    world.gd          3D-сцена: полы, стены, объекты, юниты, подсветка, путь
    hud.gd            интерфейс боя: карточка, слоты, инвентарь, ящик, карточка наведения
    app_ui.gd         меню, настройки, механики, выбор уровня, пауза
    editor.gd         редактор уровней
    model_library.gd  загрузка GLB-моделей слотов + процедурные заглушки
    models_preview.gd витрина всех 3D-слотов (сцена models_preview.tscn)
  tests/              run_tests.gd + test_*.gd (386 проверок)
  tools/
    sim_battle.gd     автопрогон боя (ИИ за игроков)
    export_blockouts.gd  разовая генерация GLB-заглушек из примитивов
  assets/
    models/<group>/<id>.glb  3D-модели слотов (единицы: units, enemies, props, walls)
    textures/*.png    плоские текстуры (полы, стены, ящики)
    audio/*.wav       сгенерированные звуки и эмбиент
    icons/*.png       иконки оружия/брони/предметов из Figma
  data/maps/*.json    копия карт из data/ (Godot видит только res://)
tools/                внешние скрипты (генерация, импорт, валидация)
docs/                 проектная документация
out/                  скриншоты и логи прогонов (в git не хранится)
.github/workflows/tests.yml  CI: валидатор данных + run_tests.gd на Linux
```

## 3. Иерархия правды

Figma (настольный оригинал) → `data/*.json` → `docs/01-gdd` → код. Заметки и Google-таблица — история, не истина.
Контент, который нужен игре, обязан лежать в `data/` и быть продублирован в `game/data/` (копия, не симлинк).

## 4. Команды

Все запускаются из корня репозитория в PowerShell.

Движок `tools/godot/` в git не хранится: положите portable Godot 4.7.2 локально (`godot.exe`, `godot_console.exe`).

```powershell
# импорт ресурсов после добавления .gd/.png/.wav (обязательно для новых class_name)
.\tools\godot\godot_console.exe --headless --editor --path game --quit

# тесты логики: полный прогон — для глобальных изменений; локально — только затронутые
.\tools\godot\godot_console.exe --headless --path game --script res://tests/run_tests.gd
.\tools\godot\godot_console.exe --headless --path game --script res://tests/run_tests.gd -- --only=activation

# самопроверка UI: движение, атака, лог кубиков, сохранение, редактор, выдача предмета, экран результата
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --selftest

# прогон врагов: 6 раундов, отчёт по каждому врагу (двигался/атаковал)
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --turntest
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --turntest=sp-1

# повтор раунда: игроки идут и стреляют, затем проигрывается запись
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --replaytest
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --replaytest=sp-1

# камера: зум к курсору и панорама
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --cameratest

# автобой на карте
.\tools\godot\godot_console.exe --headless --path game --script res://tools/sim_battle.gd

# скриншоты
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --shot=out/game.png
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --editor-shot=out/editor.png
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --hover-shot=out/hover.png
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --attack-shot=out/attack.png
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --crate-shot=out/crate.png
.\tools\godot\godot_console.exe --path game --resolution 1600x900 -- --ui-shot=menu:out/menu.png

# витрина 3D-моделей и пересборка GLB-заглушек
.\tools\godot\godot_console.exe --path game res://view/models_preview.tscn
.\tools\godot\godot_console.exe --headless --path game --script res://tools/export_blockouts.gd

# запуск для человека
.\run_game.bat
```

Внимание: `--script` и `--check-only` не видят автозагрузки (Settings и т.п.) — это нормально, проверяй через игру/тесты. После добавления нового `class_name` всегда делай импорт, иначе «Identifier not declared».

### Объём проверок

- После **локальной** правки запускай только то, что могло быть затронуто: импорт (если менялись `class_name` или ресурсы), нужный `test_*.gd` через `--only=<часть имени>`, при необходимости один сценарий `--selftest` / `--turntest=<карта>` и валидатор данных.
- **Полный** прогон (`run_tests.gd` целиком, `--selftest`, `--turntest`) — только после глобальных изменений (ядро `sim/`, общие сигналы и каркас UI, формат данных, правки в десятках файлов) или по прямой просьбе.
- В отчёте коротко пиши, что проверено и что осталось непроверенным; не выдавай частичную проверку за полную.

## 5. Архитектура и правила

- `sim/` не знает про сцены, ввод, звук и время. Только данные и правила.
- Случайность — `SimState.rng` (seed из карты). В `sim/` нет `randi()`.
- Изменения состояния — методы `SimState`; вид подписан на сигналы (`turn_changed`, `unit_moved`, `attacked`, `unit_died`, `unit_spawned`, `battle_over`, `logged`, `inventory_changed`).
- Ходы: у юнита три ресурса — основное (`primary_used`), движение (`move_left`), дополнительное (`secondary_used`). Дополнительное — всё, кроме атаки основным: слот доп. действия, инвентарь, присед/встать, рывок, подготовка (вместе с основным).
- Переключение между бойцами свободное (`select_unit`), ход врагам — когда у всех `has_actions() == false` (`end_active_turn`).
- «Конец хода» = `finish_active_unit` (обнуляет действия) → `end_active_turn`.
- Кампания: `Game.campaign`, перенос HP/инвентаря/брони/оружия в `_next_mission` (main.gd).
- В редакторе карта может быть любой формы: клетки без пола хранятся в `Grid.void_cells` (символ пробела в JSON).
- Объекты: `Grid.props` + `Grid.props_rot`; поворот 0/90/180/270, сохраняется в JSON полем `rot`.
- Вместимость инвентаря: `ARMOR_CAP` в `sim_state.gd` (uniform 8, light 6, medium 4, heavy 3).

## 6. Частые задачи

- **Новая карта руками** — редактор (F2 из боя или «Редактор» в меню), «Сохранить» → имя → `user://maps/<имя>.json`; карта появляется в «Загрузить» и в «Выборе уровня».
- **Новая карта кодом** — `tools/gen_level2.py` как образец: пишет `data/maps/*.json` и копию в `game/data/maps/`.
- **Изменить баланс** — `data/tunables.json` (или экран «Механики», пишет в `user://tunables_override.json`).
- **Новое оружие/враг** — правь `data/*.json`, затем копируй в `game/data/` и прогоняй `python tools/validate_data.py`.
- **Новая иконка** — положи PNG в `game/assets/icons/<id>.png` (id совпадает с id оружия/брони/предмета), затем импорт.
- **Новая 3D-модель** — положи GLB в `game/assets/models/<group>/<id>.glb` (см. `docs/03-art/3d-handoff.md`), прогони импорт; витрина — `res://view/models_preview.tscn`. Нет файла — используется процедурная заглушка.
- **Проверка правила** — тест в `game/tests/test_*.gd`: класс `extends RefCounted`, метод `run(t)`, `t.eq/t.ok`.

## 7. Известные особенности и долги

- Перетаскивание мышью в окне ящика реализовано через `DropGrid`, но вживую не проверялось; клик-перенос убран.
- ИИ врагов простой: атака, если достаёт, иначе шаг по A* к ближайшему игроку; укрытия не использует.
- Планировка `station_02` — приближение листа Figma, не пиксельная копия.
- Подпись над юнитом при наведении может уходить под карточку справа.
- Кампания из двух карт реализована, но полный проход не отыгран.
- Часть иконок в карточке мелковата.

## 8. Документация — живая (обязательное правило)

Документация описывает **только текущее состояние** проекта и **планы/целевое состояние**. Истории изменений, устаревших описаний и «раньше было так» в ней быть не должно.

Правила:

1. **Любое изменение кода, данных, правил, интерфейса или структуры папок → в том же изменении обновляется документация.** Не «потом», не отдельной задачей.
2. Обновляй затронутые файлы: `README.md`, `AGENTS.md` (карта кода и команды), `docs/02-tech/architecture.md` (структура и классы), `docs/01-gdd/*` (правила и числа), `docs/04-plan/progress.md` (что готово и что нет), `docs/04-plan/target.md` (цель и планы), `docs/04-plan/PLAY.md` (управление и правила для игрока).
3. **Удаляй устаревшее, а не дописывай рядом.** Если система переделана — перепиши раздел. Если файл больше не отражает реальность — удали его или перемести в `docs/archive/` с одной пометкой «не актуально». Ссылки на удалённое из README и AGENTS убираются.
4. **Не веди changelog в документации.** Никаких «Обновление: …», «ранее было», «в прошлой версии». Для истории есть git.
5. **Числа и поведение — из кода и данных.** Если в документе формула, команда или число расходятся с `game/sim` или `data/`, документ считается багом и правится сразу.
6. **Планы — отдельно от факта.** В `progress.md` только текущее состояние; в `target.md` — куда идём и что осталось. Незавершённое честно помечается как неготовое.
7. **Проверка документации входит в приёмку** (см. Definition of Done ниже).

## 9. Definition of Done

- Логика покрыта тестом; затронутые тесты зелёные; полный `run_tests.gd` и `--selftest` — после глобальных изменений или по запросу.
- Для визуальных правок — свежий скриншот в `out/`.
- Изменения в `data/` продублированы в `game/data/` и проходят валидатор.
- Документация обновлена по разделу 8: текущее состояние, без истории; устаревшие файлы удалены или перенесены в архив.
- `README.md` и `AGENTS.md` соответствуют фактической структуре и командам.
- Один коммит — один смысл, префикс вехи (`M4: ...`).
