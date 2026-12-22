#!/usr/bin/env bash
set -eu
umask 077

config="$HOME/.config/docker-rescue-telegram/telegram"
read -rsp "Токен от @BotFather: " token
echo
if [[ ! $token =~ ^[0-9]+:[a-zA-Z0-9_-]+$ ]]; then
    echo "Проверь формат токена." >&2
    exit 1
fi

# Передаём URL через stdin, чтобы токен не попал в список процессов.
telegram() {
    local method=$1
    shift
    curl -qfs --max-time 12 --config - "$@" <<< "url = \"https://api.telegram.org/bot$token/$method\""
}

code=$(python3 -c 'import secrets; print(secrets.token_hex(5))')
echo "Отправь боту в личку этот код: $code"
read -rp "После отправки нажми Enter. " answer

if ! chat=$(telegram getUpdates | python3 -c '
import json, sys
for item in json.load(sys.stdin)["result"]:
    message = item.get("message", {})
    chat = message.get("chat", {})
    if chat.get("type") == "private" and message.get("text") == sys.argv[1]:
        print(chat["id"])
        break
else:
    sys.exit(1)
' "$code" 2>/dev/null); then
    echo "Не нашёл код. Проверь токен, сеть и личный чат. Для настройки нужен отдельный бот без webhook." >&2
    exit 1
fi

if ! telegram sendMessage --data-urlencode "chat_id=$chat" \
    --data-urlencode "text=✅ Docker Rescue на связи. Это тест." >/dev/null; then
    echo "Тест не отправлен. Настройки не изменены." >&2
    exit 1
fi

mkdir -p "$(dirname "$config")"
tmp=$(mktemp "$config.XXXXXX")
trap 'rm -f "$tmp"' EXIT
printf '%s\n%s\n' "$token" "$chat" > "$tmp"
mv -f "$tmp" "$config"
echo "Готово. Проверь сообщение в Telegram."
