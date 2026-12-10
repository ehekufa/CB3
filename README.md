# Cubic Battle — Odin port

Порт мобильного twin-stick шутера с кубиками
[Cubic_Battle_3](https://github.com/andreibioazum-cell/Cubic_Battle_3)
(оригинал — Lua/LÖVE 11.5) на язык **Odin** c рендером **raylib**.

Воспроизведены все экраны и механики оригинала:

- **Lobby** — космический фон со звёздами, заголовок, кнопки Play / Shop / Settings / Credits.
- **Game** — джойстик, кнопка Shot, кнопка Super-способности, кнопка Back,
  HP-бары игрока и врага, прицельная линия, камера с плавным следованием.
- **Shop** — скины `AZUM CUBE` (500 монет, одно воскрешение до 5 HP) и
  `NASTYA CUBE` (350 монет, щит 3 с, кулдаун 15 с) с покупкой/экипировкой.
- **Credits** — список разработчиков.
- **Settings** — тумблер `SOUNDS: ON/OFF`.

Сохранение — файл `data.txt` в текущей рабочей директории (4 строки):
монеты; купленные скины через запятую; надетый скин; звук `1/0`.

## Сборка

```sh
./build.sh          # собирает ./build/cubic-battle
./build.sh --check  # только проверка типов (odin check src)
```

Требования: компилятор Odin, gcc, X11-библиотеки (libX11) для запуска.
Скрипт сам находит компилятор (`$ODIN`, `PATH` или `/tmp/Odin/odin`) и,
если статическая raylib в `vendor/` недоступна (git-LFS-указатель),
подставляет общую raylib из pypi-колеса `raylib==6.2.0.0`
(дополнительно компилируется `py_stubs.c` — заглушки символов CPython,
на которые ссылается колесо).

Ручная сборка:

```sh
export ODIN_ROOT=/path/to/Odin
odin build src -out:build/cubic-battle -define:RAYLIB_SHARED=true \
  -extra-linker-flags:"-rdynamic -Wl,-rpath,$ODIN_ROOT/vendor/raylib/linux build/py_stubs.o"
```

## ПК (Windows / Linux)

Портативные сборки для ПК собираются в
`.github/workflows/desktop.yml` при каждом push, PR и вручную — так же,
как Android-workflow. Используются Odin `dev-2026-11a` и статическая
raylib `6.2` из официальных релизов; устанавливать raylib отдельно не нужно.

Артефакты workflow:

- `cubic-battle-windows-x64.zip` — `cubic-battle.exe`, `assets/`,
  `cubic-battle.bat` и краткая инструкция;
- `cubic-battle-linux-x64.zip` — `cubic-battle`, `assets/`,
  `cubic-battle.sh` и краткая инструкция.

Запускайте игру через `.bat`/`.sh` или напрямую из папки архива: она ищет
`assets/` и пишет `data.txt` в текущей рабочей директории. Перед упаковкой
CI запускает `--smoke` и проверяет игровую логику без дисплея.

## Android (APK)

APK собирается автоматически в GitHub Actions — ветка
`.github/workflows/android.yml` при каждом push:

1. ставится релизный компилятор Odin (`dev-2026-11a`) и JDK 21;
2. из исходников (тег `6.2`) собирается статичная raylib для `arm64-v8a`
   через NDK-cmake;
3. `odin build src -target:linux_arm64 -subtarget:android -build-mode:shared`
   даёт `android/app/lib/arm64-v8a/libmain.so`;
4. `odin bundle android android/app` пакует манифест, ресурсы, ассеты и
   `.so` в подписанный debug-APK `cubic-battle.apk`;
5. APK загружается артефактом workflow (`cubic-battle-apk`).

Локально то же самое (нужны `ODIN_ANDROID_SDK`, `ODIN_ANDROID_NDK`,
`JAVA_HOME`) — см. шаги workflow.

## Запуск

```sh
./build/cubic-battle           # оконный режим (1280×720, VSync, MSAA 4x)
./build/cubic-battle --smoke   # headless-прогон игровой логики без графики
```

Без дисплея (`DISPLAY`/`WAYLAND_DISPLAY` не заданы) игра печатает
подсказку про `--smoke` и корректно завершается. `--smoke` проверяет:
save/load roundtrip, покупку/экипировку в магазине, переключение звука,
загрузку всех состояний, стрельбу, убийство врага с наградой +10 монет,
смерть игрока и способности AZUM/NASTYA/NONE.

## Управление

| Действие | Мышь/тач | Клавиатура |
|---|---|---|
| Движение + прицел | джойстик слева | WASD / стрелки |
| Shot (удерживать — прицел, отпустить — выстрел) | кнопка справа снизу | Space |
| Super-способность | кнопка рядом с Shot | E |
| Back / выход из экрана | кнопка Back | Esc |
| Полный экран | — | F11 |

## Структура

```
src/
  main.odin     состояние, сохранение, диспетчеризация touch/mouse/клавиатуры
  android_entry.odin  точка входа Android (__wrap_main → intrinsics.__entry_point)
  lobby.odin    экран Lobby
  game.odin     игровой экран: игрок, пули, камера, HUD, способности
  enemy.odin    ИИ врага (wander/chase/attack/retreat/dodge), стрельба
  controls.odin тач-контролы (джойстик, Shot, Super, Back)
  shop.odin     магазин скинов
  credits.odin  экран Credits
  settings.odin экран Settings (тумблер звука)
  smoke.odin    headless-тест (--smoke)
  ui.odin       шрифты, текст, скруглённые прямоугольники, цвета
android/app/    AndroidManifest.xml, res/, lib/ и assets/ (генерируются в CI)
.github/workflows/android.yml  CI-сборка APK
.github/workflows/desktop.yml  CI-сборка ПК-версий (Windows/Linux)
py_stubs.c      заглушки символов CPython для raylib-колеса
assets/         спрайты и аудио оригинала
```
