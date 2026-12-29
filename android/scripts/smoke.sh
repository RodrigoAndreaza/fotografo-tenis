#!/usr/bin/env bash
# Teste de fumaça no emulador: instala, abre a câmera, entra em Ajustes e Galeria,
# inicia e para uma sessão, e falha se o app fechar sozinho. Tira prints de cada tela.
set -u
APK="$1"
OUT="$2"
PKG=com.rodrigoandreaza.smashot
mkdir -p "$OUT"

tap_desc() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb shell cat /sdcard/ui.xml > "$OUT/ui.xml"
  local b
  b=$(python3 - "$1" "$OUT/ui.xml" <<'PY'
import re, sys
want, path = sys.argv[1], sys.argv[2]
xml = open(path, encoding="utf-8", errors="ignore").read()
for m in re.finditer(r'<node [^>]*>', xml):
    n = m.group(0)
    if f'content-desc="{want}"' in n or f'text="{want}"' in n:
        x1, y1, x2, y2 = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n).groups())
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
PY
)
  if [ -z "$b" ]; then echo "não achei '$1' na tela"; return 1; fi
  echo "toque em '$1' ($b)"
  adb shell input tap $b
}

shot() { adb exec-out screencap -p > "$OUT/$1.png"; }

alive() {
  if [ -z "$(adb shell pidof $PKG | tr -d '\r')" ]; then
    echo "O app fechou ($1)"
    adb logcat -d > "$OUT/logcat.txt"
    exit 1
  fi
}

adb uninstall $PKG >/dev/null 2>&1
adb install -r "$APK" || exit 1
adb shell pm grant $PKG android.permission.CAMERA
adb logcat -c
adb shell am start -W -n $PKG/.MainActivity
sleep 12; shot 1-camera; alive "abertura"

tap_desc "Settings" && sleep 3 && shot 2-ajustes && alive "ajustes"
adb shell input keyevent KEYCODE_BACK; sleep 2

tap_desc "Gallery" && sleep 3 && shot 3-galeria && alive "galeria"
adb shell input keyevent KEYCODE_BACK; sleep 2

tap_desc "Start or stop the session" && sleep 10 && shot 4-sessao && alive "sessão"
tap_desc "Start or stop the session"; sleep 3; shot 5-parado; alive "fim da sessão"

adb shell am start -W -n $PKG/.MainActivity >/dev/null
adb logcat -d > "$OUT/logcat.txt"
grep -E "SmashotCamera|SmashotBilling" "$OUT/logcat.txt" | head -20
if grep -q "FATAL EXCEPTION" "$OUT/logcat.txt"; then
  grep -A20 "FATAL EXCEPTION" "$OUT/logcat.txt" | head -40
  exit 1
fi
# Prints reduzidos no log (para conferir as telas sem baixar o artefato).
python3 -m pip install --quiet --user pillow >/dev/null 2>&1
for f in "$OUT"/*.png; do
  small="${f%.png}-small.jpg"
  python3 -c "import sys; from PIL import Image; im=Image.open(sys.argv[1]).convert('RGB'); im.thumbnail((360,800)); im.save(sys.argv[2], quality=60)" "$f" "$small" \
    && echo "PRINT $(basename "$f") $(base64 -w0 "$small")"
done
echo "Teste de fumaça ok"
