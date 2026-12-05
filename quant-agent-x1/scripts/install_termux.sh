#!/data/data/com.termux/files/usr/bin/sh
# QUANT AGENT X1 - Termux setup (V0.2). Run it yourself after reading it; nothing runs automatically.
# Installs only from Termux's package repository (pkg) and PyPI (pip). No third-party scripts.
# NOT yet verified on a real Android device (see docs/TERMUX_COMPATIBILITY.md).
set -eu
pkg update -y
pkg install -y python sqlite
python3 -m pip install --upgrade pip
python3 -m pip install -r requirements.txt pytest
mkdir -p var
[ -f .env ] || { cp .env.example .env; chmod 600 .env; echo ".env created from .env.example - add your TWELVEDATA_API_KEY"; }
python3 scripts/termux_compat_check.py --json var/env_probe_termux.json || true
python3 -m pytest tests/ -q
python3 main.py init-db
echo "Next: python3 main.py import-evtl <evtradelabs zip>  then  python3 main.py sync-td"
