#!/usr/bin/env bash
set -euo pipefail
# Inicia o servidor dedicado headless do TRAMPO.
# Variáveis opcionais:
#   PORT=7777     porta UDP/ENet
#   PLAYERS=10    vagas por sala (1 humano + até 9 bots, ou 2-9 humanos + 1-8 bots)
#   FILL=90       tempo máximo de espera em segundos (1m30s)
#   MINUTES=10    duração da partida em minutos
#   SOLO=1        1 = devolve jogador sozinho após FILL para simulação local no celular (economiza servidor)
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${PORT:-7777}"
PLAYERS="${PLAYERS:-10}"
FILL="${FILL:-90}"
MINUTES="${MINUTES:-10}"
SOLO="${SOLO:-1}"
GODOT="${GODOT:-$ROOT/tools/godot}"

exec "$GODOT" --headless --path "$ROOT" res://net/server.tscn -- \
  "port=$PORT" "players=$PLAYERS" "fill=$FILL" "minutes=$MINUTES" "solo=$SOLO"
