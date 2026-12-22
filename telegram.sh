#!/usr/bin/env bash
set -eu
umask 077
config="$HOME/.config/docker-rescue-telegram/telegram"

fail() {
    echo "$1" >&2
    exit 1
}

# Токен передаём через stdin, чтобы он не попал в список процессов.
telegram() {
    local method=$1
    shift
    curl -qfs --max-time 12 --config - "$@" <<< "url = https://api.telegram.org/bot$token/$method"
}

read -rsp "Токен от @BotFather: " token
echo
[[ $token =~ ^[0-9]+:[a-zA-Z0-9_-]+$ ]] || fail "Проверь формат токена."

code=$(python3 -c 'import secrets; print(secrets.token_hex(5))')
echo "Отправь боту в личку этот код: $code"
read -rp "После отправки нажми Enter. " answer

chat=$(telegram getUpdates | python3 -c '
import json, sys
for update in json.load(sys.stdin)["result"]:
    message = update.get("message", {})
    chat = message.get("chat", {})
    if chat.get("type") == "private" and message.get("text") == sys.argv[1]:
        print(chat["id"])
        break
' "$code" 2>/dev/null) || fail "Проверь токен, сеть и отсутствие webhook."
[[ $chat =~ ^[0-9]+$ ]] || fail "Не нашёл код. Повтори настройку в личном чате с ботом."

telegram sendMessage --data-urlencode "chat_id=$chat" \
    --data-urlencode "text=✅ Docker Rescue на связи. Это тест." >/dev/null ||
    fail "Тест не отправлен. Настройки не изменены."

mkdir -p "$(dirname "$config")"
tmp=$(mktemp "$config.XXXXXX")
trap 'rm -f "$tmp"' EXIT
printf '%s\n%s\n' "$token" "$chat" > "$tmp"
mv -f "$tmp" "$config"
echo "Готово. Проверь сообщение в Telegram."
