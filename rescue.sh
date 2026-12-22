#!/usr/bin/env bash
set -eu

if [[ $# -lt 1 || $# -gt 2 || ( $# -eq 2 && $2 != --watch ) ]]; then
    echo "Пример: bash rescue.sh nginx [--watch]" >&2
    exit 2
fi

name=$1
config=${RESCUE_CONFIG:-${HOME:-/root}/.config/docker-rescue-telegram/telegram}

notify() {
    local token chat
    echo "$name: $1"
    if [[ ! -f $config ]]; then
        return 0
    fi

    if ! { read -r token && read -r chat; } < "$config" ||
       [[ ! $token =~ ^[0-9]+:[a-zA-Z0-9_-]+$ || ! $chat =~ ^[0-9]+$ ]]; then
        echo "Проверь настройки Telegram." >&2
        return 0
    fi

    # Если Telegram недоступен, продолжаем восстановление.
    curl -qfs --max-time 5 --config - --data-urlencode "chat_id=$chat" \
        --data-urlencode "text=Docker Rescue · $name — $1" \
        <<< "url = \"https://api.telegram.org/bot$token/sendMessage\"" >/dev/null ||
        echo "Не удалось отправить уведомление в Telegram." >&2
}

format='{{.Id}} {{.State.Status}} {{.State.ExitCode}} {{.HostConfig.RestartPolicy.Name}}'
while true; do
    if ! info=$(docker container inspect --format "$format" -- "$name"); then
        if [[ ${2:-} == --watch ]]; then
            notify "⚠️ Не могу проверить контейнер. Проверь Docker и имя контейнера. Наблюдение остановлено."
        fi
        exit 1
    fi
    read -r id status code policy <<< "$info"
    echo "$name: $status (код $code)"
    [[ ${2:-} == --watch ]] || exit 0

    if [[ $status == exited && $code != 0 ]]; then
        if [[ -n $policy && $policy != no ]]; then
            notify "⚠️ Код выхода $code. Настроен перезапуск Docker ($policy). Пропускаю запуск."
            exit 1
        fi

        notify "🔴 Контейнер упал (код $code). Вставай, на работу пора!"
        if ! docker start -- "$id" >/dev/null; then
            notify "❌ Не удалось запустить контейнер. Проверь docker logs --tail 30 $name"
            exit 1
        fi
        sleep 2
        if ! status=$(docker container inspect --format '{{.State.Status}}' -- "$id"); then
            notify "⚠️ Запуск выполнен, но проверить результат не удалось."
            exit 1
        fi
        if [[ $status == running ]]; then
            notify "🟢 Контейнер снова работает. Наблюдение завершено."
            exit 0
        fi
        notify "❌ После запуска статус $status. Проверь docker logs --tail 30 $name"
        exit 1
    fi
    sleep 30
done
