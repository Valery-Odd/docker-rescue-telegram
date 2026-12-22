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

fail() {
    notify "$1"
    exit 1
}

format='{{.Id}} {{.State.Status}} {{.State.ExitCode}} {{.HostConfig.RestartPolicy.Name}}'
while true; do
    info=$(docker container inspect --format "$format" -- "$name") ||
        fail "⚠️ Не могу проверить контейнер. Проверь Docker и имя контейнера."
    read -r id status code policy <<< "$info"
    echo "$name: $status (код $code)"

    [[ $mode == --watch ]] || exit 0
    [[ $status == exited && $code != 0 ]] && break
    sleep 30
done

# Одна попытка запуска. Если Docker уже сам перезапускает контейнер, не вмешиваемся.
if [[ -n $policy && $policy != no ]]; then
    fail "⚠️ Код выхода $code. Перезапуском управляет Docker ($policy)."
fi

notify "🔴 Контейнер упал (код $code). Вставай, на работу пора!"
logs="Проверь docker logs --tail 30 $name"
docker start -- "$id" >/dev/null || fail "❌ Не удалось запустить контейнер. $logs"

sleep 2
status=$(docker container inspect --format '{{.State.Status}}' -- "$id") ||
    fail "⚠️ Запуск выполнен, но проверить результат не удалось."
[[ $status == running ]] || fail "❌ После запуска статус $status. $logs"
notify "🟢 Контейнер снова работает. Наблюдение завершено."
