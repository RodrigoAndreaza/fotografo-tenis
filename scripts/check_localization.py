#!/usr/bin/env python3
"""Confere as traduções do app.

Uso: check_localization.py <pasta da compilação> <pasta FotografoTenis>

Na compilação com SWIFT_EMIT_LOC_STRINGS=YES o compilador grava, para cada arquivo
Swift, os textos traduzíveis em arquivos .stringsdata (chave = texto em português,
com os marcadores reais, como %lld para números inteiros).
Este script falha se algum texto do código não tiver tradução em inglês ou espanhol,
ou se algum arquivo de tradução tiver uma chave que não existe mais no código
(o que costuma indicar marcador errado, como %@ no lugar de %lld).
"""
import json
import plistlib
import re
import sys
from pathlib import Path

# Textos que não precisam de tradução (iguais nas três línguas).
SAME_EVERYWHERE = {"Smashot", "OK", "Total", "%lld", "1/%lld s · ISO %lld",
                   "1/250 s", "1/500 s", "1/1000 s", "1/2000 s", "%@%@%lld · %@"}


def read_strings(path: Path) -> set[str]:
    text = path.read_text(encoding="utf-8")
    keys = set()
    for m in re.finditer(r'^"((?:[^"\\]|\\.)*)"\s*=', text, re.M):
        keys.add(m.group(1).encode().decode("unicode_escape").encode("latin-1").decode("utf-8"))
    return keys


def load_stringsdata(path: Path):
    raw = path.read_bytes()
    try:
        return json.loads(raw)
    except ValueError:
        return plistlib.loads(raw)


def main() -> int:
    build, app = Path(sys.argv[1]), Path(sys.argv[2])
    files = sorted(build.rglob("*.stringsdata"))
    if not files:
        print("Nenhum .stringsdata encontrado: a compilação não extraiu os textos.")
        return 1
    sources = set()
    for f in files:
        data = load_stringsdata(f)
        for table, entries in data.get("tables", {}).items():
            if table != "Localizable":
                print(f"tabela inesperada {table!r} em {f.name}")
            for e in entries:
                sources.add(e["key"])
    print(f"{len(files)} arquivos .stringsdata, {len(sources)} textos extraídos do código.")

    ok = True
    for lang in ("en", "es"):
        keys = read_strings(app / f"{lang}.lproj" / "Localizable.strings")
        with open(app / f"{lang}.lproj" / "Localizable.stringsdict", "rb") as fh:
            keys |= set(plistlib.load(fh))
        missing = sorted(s for s in sources if s not in keys and s not in SAME_EVERYWHERE
                         and re.search(r"[A-Za-zÀ-ú]", s))
        unused = sorted(keys - sources)
        for s in missing:
            print(f"[{lang}] sem tradução: {s!r}")
        for s in unused:
            print(f"[{lang}] chave que não existe no código: {s!r}")
        ok = ok and not missing and not unused
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
