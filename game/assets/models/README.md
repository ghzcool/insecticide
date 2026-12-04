# 3D-модели

Один файл — один слот. Имена и папки фиксированы: игра ищет модель по пути
`res://assets/models/<group>/<id>.glb`. Если файла нет, рисуется процедурная заглушка.

```
models/
  units/      бойцы: officer, medic, heavy, sniper
  enemies/    враги + hive
  props/      объекты: crate, barrel, table, cabinet, locker, console,
              generator, loot_weapon, loot_armor, chair, tank,
              crate_stack, pipes
  walls/      panel, hazard, door, dark, light, thin
```

Сейчас в репозитории лежат GLB-заглушки: их можно открыть, заменить геометрию и
экспортировать обратно под тем же именем. Игра подхватит файл при следующем запуске.

Требования кратко: glTF 2.0 (`.glb`), 1 единица = 1 метр, Y вверх, лицом в **−Z**,
точка отсчёта в центре основания (ноги/дно на y = 0), масштаб и поворот применены,
без камер и источников света, материалы внутри файла.

Подробно: `docs/03-art/3d-handoff.md`.
Витрина: `tools/preview_models.bat` или `docs/03-art/models-preview.png`.
