# Инструкции для Nano MAX6675 Logger

## Назначение и стек

Логгер двух изолированных термопар типа K на базе Arduino Nano (`ATmega328P`,
прошивка `.ino` поверх `<SPI.h>`) и портативного 32-битного GUI-приложения под
Windows XP x86 (`NT 5.1`, Lazarus 4.8 / FPC 3.2.2, LCL Win32 + `TAChart` + Win32
Serial API).

## Команды сборки и проверки

- Компиляция прошивки (новый bootloader):
  `arduino-cli compile --fqbn arduino:avr:nano firmware/nano_max6675`
- Компиляция прошивки (старый bootloader):
  `arduino-cli compile --fqbn arduino:avr:nano:cpu=atmega328old firmware/nano_max6675`
- Сборка 32-битного GUI (`bin\nano_logger.exe`):
  `.\build.cmd` (или `C:\lazarus\lazbuild.exe app\nano_logger.lpi`)
- Покрытие контекста (из корня Control Plane):
  `uv run --no-sync python scripts/check_context_coverage.py`

## Архитектурные инварианты

1. **Протокол и тайминг MAX6675:** чтение ведётся на `SPI_MODE0` и `1 МГц` без
   внешних библиотек (`SCK=D13`, `MISO=D12`, `CS1=D10`, `CS2=D9`). Минимальный
   период между циклами опроса — `250 мс` (строго выше `t_CONV max = 0.22 с`);
   опускание `CS` сбрасывает текущее преобразование, поэтому `lastSampleMs`
   обновляется от фактического `nowMs`.
2. **Детекция `0.00 °C` против `NO_COMM`:** кадр `0x0000` допустим для валидных
   `0.00 °C` и не должен помечаться как ошибка связи; `NO_COMM` выставляется по
   `frame == 0xFFFF || (frame & 0x8000) != 0`, а `OPEN` — по `(frame & 0x0004) != 0`.
3. **Совместимость ПК-утилиты с Windows XP x86 (`NT 5.1`):** GUI-клиент
   собирается строго под `i386-win32` без `Vista+`-специфичных диалогов и API;
   настройки хранятся портативно в `.ini` рядом с `.exe`.

## Ловушки среды (`Gotchas`)

- **Прокси для `arduino-cli`:** `arduino-cli` игнорирует `HTTP_PROXY`/`HTTPS_PROXY`
  (включая обёртку `with-proxy`) и получает `403 Forbidden` от
  `downloads.arduino.cc`. Для сетевых команд (`core update-index`,
  `core install`) передавайте `ARDUINO_NETWORK_PROXY=http://127.0.0.1:2080`
  (либо параметр `network.proxy` в конфиге `arduino-cli`).
- **Lazarus 4.8 и `arduino-cli` вне `PATH`:** установщик `winget --architecture x86`
  ставит IDE в `C:\lazarus` без добавления `lazbuild.exe` и `fpc.exe` в `PATH`
  (`fpc.exe` и `objdump.exe` лежат в `C:\lazarus\fpc\3.2.2\bin\i386-win32\`).
  В старых сессиях оболочки `arduino-cli` доступен по полному пути
  `C:\Program Files\Arduino CLI\arduino-cli.exe`.
