#!/usr/bin/env bash
set -eu

mode=${2:-}
if (( $# < 1 || $# > 2 )) || [[ $# == 2 && $mode != --watch ]]; then
    echo "Пример: bash rescue.sh nginx [--watch]" >&2
    exit 2
fi

name=$1
config=${RESCUE_CONFIG:-${HOME:-/root}/.config/docker-rescue-telegram/telegram}

send_telegram() {
    local token chat
    read -r token || return 1
    read -r chat || return 1
    [[ $token =~ ^[0-9]+:[a-zA-Z0-9_-]+$ && $chat =~ ^[0-9]+$ ]] || return 1

    curl -qfs --max-time 5 --config - --data-urlencode "chat_id=$chat" \
        --data-urlencode "text=Docker Rescue · $name — $1" \
        <<< "url = https://api.telegram.org/bot$token/sendMessage" >/dev/null
}

notify() {
    echo "$name: $1"
    if [[ $mode == --watch && -f $config ]]; then
        send_telegram "$1" < "$config" || echo "Проверь Telegram и настройки бота." >&2
    fi
}

check_container() {
    local info
    local format='{{.Id}} {{.State.Status}} {{.State.ExitCode}} {{.HostConfig.RestartPolicy.Name}}'
    if ! info=$(docker container inspect --format "$format" -- "$name"); then
        notify "⚠️ Не могу проверить контейнер. Проверь Docker и имя контейнера. Наблюдение остановлено."
        exit 1
    fi
    read -r id status code policy <<< "$info"
}

while true; do
    check_container
    echo "$name: $status (код $code)"
    [[ $mode == --watch ]] || exit 0
    [[ $status == exited && $code != 0 ]] && break
    sleep 30
done

# Отсчитываем минуты с момента обнаружения сбоя.
SECONDS=0
if [[ -n $policy && $policy != no ]]; then
    notify "⚠️ Код выхода $code. Перезапуском управляет Docker ($policy)."
else
    notify "🔴 Контейнер упал (код $code). Вставай, на работу пора!"
    if docker start -- "$id" >/dev/null; then
        sleep 2
    fi
    check_container
    if [[ $status != running ]]; then
        notify "❌ Статус после попытки запуска: $status. Проверь docker logs --tail 30 $name"
    fi
fi

# Ждём до следующей полной минуты с учётом времени на запуск и отправку.
while [[ $status != running ]]; do
    sleep "$((60 - SECONDS % 60))"
    check_container
    minute=$((SECONDS / 60))
    if [[ $status != running ]] && (( minute <= 5 )); then
        notify "⏰ Контейнер лежит уже $minute мин."
    fi
done

notify "🟢 Контейнер снова работает. Наблюдение завершено."
