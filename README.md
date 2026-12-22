# Docker Rescue Telegram


Скрипт на Bash проверяет один контейнер каждые 30 секунд. Если тот завершился с ошибкой, скрипт пишет в Telegram, один раз пробует запустить контейнер и через две секунды проверяет результат.

> 🔴 Docker Rescue · nginx — Контейнер упал (код 1). Вставай, на работу пора!
>
> 🟢 Docker Rescue · nginx — Контейнер снова работает. Наблюдение завершено.

Если запуск не удался, бот подскажет, где посмотреть логи. Дальше скрипт проверяет контейнер раз в минуту. Пока контейнер лежит, придёт до пяти напоминаний — через 1, 2, 3, 4 и 5 минут с момента обнаружения сбоя.

> ⏰ Docker Rescue · nginx — Контейнер лежит уже 3 мин.

После пятой минуты напоминания закончатся. Скрипт продолжит проверять статус и, когда увидит `running`, отправит одно зелёное сообщение и завершится. Если Telegram недоступен, скрипт всё равно попробует поднять контейнер.

## 1. Скачай проект

Понадобится Ubuntu с работающим Docker. Проверь, что команда `docker ps -a` работает от твоего пользователя.

```bash
sudo apt update
sudo apt install -y git curl python3
git clone https://github.com/Valery-Odd/docker-rescue-telegram.git
cd docker-rescue-telegram
```

## 2. Подключи Telegram

1. Открой [@BotFather](https://t.me/BotFather), отправь `/newbot` и создай отдельного бота. Скопируй токен.
2. Выполни в терминале `bash telegram.sh`. Вставь токен и нажми Enter. Символы при вводе скрыты.
3. Открой личный чат с новым ботом, нажми **Start** и отправь ему код из терминала.
4. Вернись в терминал и нажми Enter. Если пришло «Docker Rescue на связи», всё готово.

Токен и ID чата хранятся в `~/.config/docker-rescue-telegram/telegram`. Не публикуй этот файл. Для настройки нужен отдельный бот без webhook и других программ, читающих его сообщения.

## 3. Выбери контейнер

```bash
docker ps -a
```

Возьми имя из колонки NAMES. У меня для примера `nginx`. Сначала просто посмотрим его состояние.

```bash
bash rescue.sh nginx
```

Теперь включим уведомления и одну попытку восстановления.

```bash
bash rescue.sh nginx --watch
```

Пока контейнер работает, бот молчит. При коде выхода 0 скрипт оставляет контейнер в покое. Если у контейнера уже задана политика перезапуска Docker, при обнаружении ошибки скрипт предупредит и пропустит запуск.

**Напоминания не запускают контейнер повторно.** После сообщения о восстановлении запусти команду снова, чтобы следить за следующим сбоем. Перед ручной остановкой нажми Ctrl+C, потому что она тоже может дать ненулевой код выхода.

Скрипт замечает состояние `exited` в момент проверки. Быстрый перезапуск между проверками он может пропустить. Статус `running` говорит только о том, что процесс запущен.

## Как проверить на учебном контейнере

Этот контейнер в первый раз специально завершится с кодом 1. При втором запуске он найдёт созданный файл и проработает пять минут.

```bash
docker run --name rescue-tg-demo alpine:3.22 sh -c '
  if [ ! -f /tmp/ready ]; then
    touch /tmp/ready
    exit 1
  fi
  exec sleep 300
'
```

Теперь выполни команду и проверь оба сообщения в Telegram.

```bash
bash rescue.sh rescue-tg-demo --watch
```

После опыта удали учебный контейнер командой `docker rm -f rescue-tg-demo`.

<details>
<summary>Как проверить напоминания</summary>

Этот контейнер сразу завершается с ошибкой при каждом запуске. Так и задумано.

```bash
docker run --name rescue-tg-down alpine:3.22 sh -c 'exit 1'
bash rescue.sh rescue-tg-down --watch
```

Через минуту после обнаружения сбоя жди первое напоминание. После пятого подожди ещё минуту и убедись, что шестого нет. Нажми Ctrl+C, затем удали учебный контейнер командой `docker rm rescue-tg-down`.

</details>

<details>
<summary>Автозапуск через systemd на Ubuntu</summary>

Сначала настрой бота. Останови ручной запуск и прежнюю службу Docker Rescue, если они следят за тем же контейнером. Для обычного системного Docker выполни из папки проекта:

```bash
sudo install -m 755 rescue.sh /usr/local/bin/docker-rescue-telegram
sudo install -D -m 600 "$HOME/.config/docker-rescue-telegram/telegram" /etc/docker-rescue-telegram/telegram
sudo install -m 644 docker-rescue-telegram@.service /etc/systemd/system/
sudo systemctl daemon-reload
```

Замени nginx на имя контейнера.

```bash
sudo systemctl enable --now docker-rescue-telegram@nginx.service
sudo journalctl -u docker-rescue-telegram@nginx.service -n 10 --no-pager
```

После сообщения о восстановлении запусти наблюдение снова через `sudo systemctl restart docker-rescue-telegram@nginx.service`. Для отключения используй `sudo systemctl disable --now docker-rescue-telegram@nginx.service`.

Если служба уже установлена, после обновления проекта скопируй новую версию скрипта и перезапусти службу. Замени `nginx` на имя своего контейнера.

```bash
sudo install -m 755 rescue.sh /usr/local/bin/docker-rescue-telegram
sudo systemctl restart docker-rescue-telegram@nginx.service
```

Если сменил токен, снова скопируй файл настроек в /etc командой выше. Cron здесь не нужен.

</details>

Версия без Telegram — [Docker Rescue](https://github.com/Valery-Odd/docker-rescue).
