#!/usr/bin/env bash
# RouteMind: one-step setup (backend venv, frontend packages, default Ollama models)
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

echo "Setting up RouteMind..."

for cmd in python3 npm ollama; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: '$cmd' is not installed or not on PATH. See the Requirements section in README.md." >&2
        exit 1
    fi
done

# 1. Backend
echo "-> Python backend"
cd backend
[ -d venv ] || python3 -m venv venv
# shellcheck disable=SC1091
source venv/bin/activate
pip install --upgrade pip
pip install -r requirements.txt
[ -f .env ] || cp .env.example .env
deactivate
cd "$ROOT_DIR"

# 2. Frontend
echo "-> React frontend"
cd frontend
npm install
[ -f .env ] || cp .env.example .env
cd "$ROOT_DIR"

# 3. Default Ollama models
echo "-> Pulling default Ollama models"
ollama pull gemma3:4b
ollama pull nomic-embed-text
ollama pull llava

echo
echo "Setup complete. To start RouteMind:"
echo "  Terminal 1: cd backend && source venv/bin/activate && python main.py"
echo "  Terminal 2: cd frontend && npm run dev"
