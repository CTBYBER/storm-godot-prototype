#!/usr/bin/env python3
import argparse
import datetime
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.parse
import urllib.request

CONFIG_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "patch_fetch.json")


def load_config():
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def repo_path(cfg, rel):
    return os.path.normpath(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(CONFIG_PATH))), rel))


def safe_id(asset_id):
    return asset_id.replace(":", "__").replace("/", "__")


def api_get(cfg, path):
    url = cfg["api_base"] + path
    req = urllib.request.Request(url, headers={"User-Agent": "patch_fetch/1.0"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read().decode("utf-8"))


def http_get(url, dest):
    req = urllib.request.Request(url, headers={"User-Agent": "patch_fetch/1.0"})
    with urllib.request.urlopen(req, timeout=180) as resp, open(dest, "wb") as out:
        shutil.copyfileobj(resp, out)


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def now_z():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def cmd_search(cfg, args):
    type_map = {"model": "model", "material": "material", "hdri": "hdri", "sound": "audio"}
    params = {"q": args.q, "limit": cfg["search_page_limit"]}
    if args.type:
        params["type"] = type_map[args.type]
    data = api_get(cfg, "/assets/search?" + urllib.parse.urlencode(params))
    print("total:", data.get("total"))
    for hit in data.get("hits", []):
        fit = hit.get("fit") or {}
        print("\t".join(str(x) for x in [
            hit.get("id"), hit.get("type"), hit.get("license"),
            fit.get("mb"), fit.get("texture_px"), hit.get("title"),
            ",".join(hit.get("creators") or [])]))
    return 0


def add_slot_take(cfg):
    state_path = os.path.join(cfg["temp_root"], "add_state.json")
    now = time.time()
    state = {"window_start": now, "count": 0}
    if os.path.exists(state_path):
        try:
            with open(state_path, "r", encoding="utf-8") as f:
                state = json.load(f)
        except Exception:
            state = {"window_start": now, "count": 0}
    if now - state.get("window_start", 0) > cfg["add_window_seconds"]:
        state = {"window_start": now, "count": 0}
    if state["count"] >= cfg["max_adds_per_window"]:
        return False
    state["count"] = state.get("count", 0) + 1
    os.makedirs(cfg["temp_root"], exist_ok=True)
    with open(state_path, "w", encoding="utf-8") as f:
        json.dump(state, f)
    return True


def pick_variant(cfg, meta):
    forbidden = set(cfg["forbidden_variants"])
    forbidden_comp = set(cfg["forbidden_compression"])
    for name in cfg["variant_priority"]:
        for v in meta.get("variants", []):
            if v.get("name") in forbidden:
                continue
            if v.get("facts", {}).get("compression") in forbidden_comp:
                continue
            if v.get("name") == name:
                return v
    return None


def godot_import_gate(cfg, safe_id, downloaded):
    proj = cfg["godot_project_dir"]
    stage = os.path.join(proj, "assets", safe_id)
    shutil.rmtree(stage, ignore_errors=True)
    os.makedirs(stage, exist_ok=True)
    for fname in downloaded:
        shutil.copy2(os.path.join(cfg["temp_root"], safe_id, fname), os.path.join(stage, fname))
    proc = subprocess.run(["godot", "--headless", "--import", "--path", proj],
                          capture_output=True, text=True, timeout=600)
    out = proc.stdout + proc.stderr
    imported_dir = os.path.join(proj, ".godot", "imported")
    artifacts = os.listdir(imported_dir) if os.path.isdir(imported_dir) else []
    per_file = {}
    for fname in downloaded:
        per_file[fname] = any(a.startswith(fname + ".") or a.startswith(fname + "-") for a in artifacts)
    ok = proc.returncode == 0 and "ERR_PARSE_ERROR" not in out and all(per_file.values())
    return ok, out, per_file


def cmd_add(cfg, args):
    ids = args.ids
    if len(ids) != 1:
        print("ERROR: exactly one asset id per run (bulk add forbidden)", file=sys.stderr)
        return 2
    asset_id = ids[0]
    if any(ch in asset_id for ch in "*?[, \t") or not asset_id.strip():
        print("ERROR: invalid asset id (wildcard/multi not allowed)", file=sys.stderr)
        return 2
    if not add_slot_take(cfg):
        print("ERROR: add limit reached for this window (max %d)" % cfg["max_adds_per_window"], file=sys.stderr)
        return 4
    meta = api_get(cfg, "/assets/" + urllib.parse.quote(asset_id, safe="") + "?runtime=files")
    spdx = (meta.get("license") or {}).get("spdx")
    if cfg.get("block_ai_generated") and meta.get("ai"):
        print("ERROR: ai-generated asset blocked:", asset_id, file=sys.stderr)
        return 5
    if spdx not in cfg["allowed_licenses"]:
        print("ERROR: license not allowed:", spdx, file=sys.stderr)
        return 5
    variant = pick_variant(cfg, meta)
    if variant is None:
        print("ERROR: no allowed variant (src/web, non-preview, non-meshopt)", file=sys.stderr)
        return 5
    files = variant.get("files", [])
    if args.role:
        files = [f for f in files if f.get("role") == args.role]
        if not files:
            print("ERROR: no file with role", args.role, file=sys.stderr)
            return 5
    sid = safe_id(asset_id)
    tmp_dir = os.path.join(cfg["temp_root"], sid)
    shutil.rmtree(tmp_dir, ignore_errors=True)
    os.makedirs(tmp_dir, exist_ok=True)
    for f in files:
        dest = os.path.join(tmp_dir, f["name"])
        http_get(f["url"], dest)
        if sha256_file(dest) != f["sha256"] or os.path.getsize(dest) != f["size"]:
            shutil.rmtree(tmp_dir, ignore_errors=True)
            print("ERROR: sha256/size mismatch for", f["name"], file=sys.stderr)
            return 3
    ok, out, per_file = godot_import_gate(cfg, sid, [f["name"] for f in files])
    if not ok:
        print("ERROR: Godot headless import gate failed\n" + out[-2000:], file=sys.stderr)
        return 6
    install_dir = repo_path(cfg, os.path.join(cfg["install_root"], sid))
    os.makedirs(install_dir, exist_ok=True)
    entries = []
    for f in files:
        src = os.path.join(tmp_dir, f["name"])
        dst = os.path.join(install_dir, f["name"])
        shutil.copy2(src, dst)
        entries.append({
            "role": f.get("role"),
            "name": f["name"],
            "local_path": "res://" + cfg["install_root"] + "/" + sid + "/" + f["name"],
            "sha256": f["sha256"],
            "size": f["size"],
        })
    manifest_path = repo_path(cfg, cfg["manifest_path"])
    os.makedirs(os.path.dirname(manifest_path), exist_ok=True)
    if os.path.exists(manifest_path):
        with open(manifest_path, "r", encoding="utf-8") as fh:
            manifest = json.load(fh)
    else:
        manifest = {"schema_version": "1.0.0", "contract": "HQ3757-patch-asset-manifest", "config": cfg, "assets": {}}
    manifest["assets"][asset_id] = {
        "id": asset_id,
        "type": meta.get("type"),
        "variant": variant.get("name"),
        "version": (meta.get("source") or {}).get("rev"),
        "license": spdx,
        "credit": meta.get("credit"),
        "source_url": (meta.get("source") or {}).get("url"),
        "ai": bool(meta.get("ai")),
        "downloaded_at": now_z(),
        "files": entries,
    }
    with open(manifest_path, "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=2, ensure_ascii=False)
    if spdx == "CC-BY-4.0":
        credits_path = repo_path(cfg, cfg["credits_file"])
        line = "- " + str(meta.get("credit") or "")
        existed = os.path.exists(credits_path)
        body = open(credits_path, "r", encoding="utf-8").read() if existed else "# Patch (patch.gg) asset credits\n\n"
        if line not in body:
            with open(credits_path, "w", encoding="utf-8") as fh:
                fh.write(body.rstrip("\n") + "\n" + line + "\n")
            print("credits appended:", credits_path)
    print("ADDED", asset_id, "variant=" + str(variant.get("name")), "license=" + str(spdx),
          "files=" + str(len(entries)), "import=OK")
    return 0


def cmd_verify(cfg, args):
    manifest_path = repo_path(cfg, cfg["manifest_path"])
    if not os.path.exists(manifest_path):
        print("ERROR: manifest not found", manifest_path, file=sys.stderr)
        return 1
    with open(manifest_path, "r", encoding="utf-8") as fh:
        manifest = json.load(fh)
    bad = 0
    for asset_id, entry in manifest.get("assets", {}).items():
        for fentry in entry.get("files", []):
            local = repo_path(cfg, fentry["local_path"].replace("res://", ""))
            if not os.path.exists(local):
                print("MISSING", asset_id, fentry["name"])
                bad += 1
                continue
            digest = sha256_file(local)
            if digest != fentry["sha256"] or os.path.getsize(local) != fentry["size"]:
                print("MISMATCH", asset_id, fentry["name"])
                bad += 1
            else:
                print("OK", asset_id, fentry["name"], digest[:16])
    print("VERIFY", "PASS" if bad == 0 else "FAIL", "(%d bad)" % bad)
    return 1 if bad else 0


def main():
    parser = argparse.ArgumentParser(prog="patch_fetch")
    sub = parser.add_subparsers(dest="cmd", required=True)
    p_search = sub.add_parser("search")
    p_search.add_argument("q")
    p_search.add_argument("--type", choices=["model", "material", "hdri", "sound"])
    p_add = sub.add_parser("add")
    p_add.add_argument("ids", nargs="+")
    p_add.add_argument("--role")
    p_verify = sub.add_parser("verify")
    args = parser.parse_args()
    cfg = load_config()
    if args.cmd == "search":
        return cmd_search(cfg, args)
    if args.cmd == "add":
        return cmd_add(cfg, args)
    if args.cmd == "verify":
        return cmd_verify(cfg, args)
    return 1


if __name__ == "__main__":
    sys.exit(main())
