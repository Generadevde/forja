#!/usr/bin/env python3
"""Gera manifesto.json: os arquivos desta versão (com SHA-256) e os que já saíram do repositório
(com os SHA-256 de todas as versões que existiram), para o atualizador apagar com segurança só o
que ele mesmo instalou e ninguém mudou (P-051; resposta 9.4 do criador).

Uso (na pasta do projeto, depois do commit da versão):  python3 tools/gerar_manifesto.py
"""
import hashlib, json, subprocess, sys, os

VOLATEIS = {"manifesto.json", "tests/ultimo_resultado.txt"}


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, check=True).stdout


def sha(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def main():
    root = git("rev-parse", "--show-toplevel").decode().strip()
    os.chdir(root)
    versao = json.load(open("versao.json", encoding="utf-8"))["versao"]
    tracked = [p for p in git("ls-files", "-z").decode().split("\0") if p and p not in VOLATEIS]
    arquivos = {}
    for p in tracked:
        if os.path.isfile(p):
            arquivos[p] = sha(open(p, "rb").read())
    removidos = {}
    log = git("log", "--no-renames", "--diff-filter=D", "--name-only", "--pretty=format:").decode().split("\n")
    gone = sorted({p.strip() for p in log if p.strip() and p.strip() not in arquivos and p.strip() not in VOLATEIS})
    for p in gone:
        hashes = set()
        commits = git("log", "--no-renames", "--format=%H", "--", p).decode().split()
        for c in commits:
            try:
                blob = subprocess.run(["git", "show", f"{c}:{p}"], capture_output=True, check=True).stdout
                hashes.add(sha(blob))
            except subprocess.CalledProcessError:
                pass            # neste commit ele foi apagado
        if hashes:
            removidos[p] = sorted(hashes)
    out = {"forja_manifesto": 1, "versao": versao, "arquivos": arquivos, "removidos": removidos}
    with open("manifesto.json", "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=0, sort_keys=True)
        f.write("\n")
    print(f"manifesto {versao}: {len(arquivos)} arquivos, {len(removidos)} removidos da história")


if __name__ == "__main__":
    sys.exit(main())
