#!/usr/bin/env python3
"""Confere as traduções do app.

Uso: check_localization.py <arquivo .xliff exportado pelo Xcode> <pasta FotografoTenis>

O Xcode extrai do código todos os textos traduzíveis (chave = texto em português).
Este script falha se algum texto do código não tiver tradução em inglês ou espanhol,
ou se algum arquivo de tradução tiver uma chave que não existe mais no código
(o que costuma indicar marcador errado, como %d no lugar de %lld).
"""
import plistlib
import re
import sys
import xml.etree.ElementTree as ET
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


def main() -> int:
    xliff, app = Path(sys.argv[1]), Path(sys.argv[2])
    ns = {"x": "urn:oasis:names:tc:xliff:document:1.2"}
    root = ET.parse(xliff).getroot()
    sources = set()
    for f in root.findall("x:file", ns):
        original = f.get("original", "")
        units = list(f.iter("{urn:oasis:names:tc:xliff:document:1.2}trans-unit"))
        print(f"arquivo no export: {original} ({len(units)} textos)")
        if "Localizable" not in original:
            continue
        for unit in units:
            # O id é a chave usada no código (com %lld); o <source> pode vir reescrito.
            key = unit.get("id", "")
            if original.endswith(".stringsdict"):
                # Plurais aparecem como "/chave:dict/variavel:dict/one:dict/:string".
                key = key.lstrip("/").split(":dict/")[0]
            if key:
                sources.add(key)
    if not sources:
        print("Nenhum texto extraído do código: algo deu errado na exportação.")
        return 1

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
    print(f"{len(sources)} textos extraídos do código.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
