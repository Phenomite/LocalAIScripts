from __future__ import annotations

import argparse
import concurrent.futures
import hashlib
import json
import os
import struct
import time
from pathlib import Path

from huggingface_hub import HfFileSystem

SCRIPT_DIR = Path(__file__).resolve().parent
TENSORS_DIR = SCRIPT_DIR / "tensors"
MANIFEST_PATH = SCRIPT_DIR / "manifest.json"

REPO = "CreeJee/NemoChonk-Nano-95B-A7B-Unified-GGUF"
VARIANTS = {
    "derisked": {
        "sources": [
            f"{REPO}/NemoChonk-Nano-95B-A7B-Derisked-UD-Q8_K_XL/NemoChonk-Nano-95B-A7B-Derisked-UD-Q8_K_XL-00001-of-00002.gguf",
            f"{REPO}/NemoChonk-Nano-95B-A7B-Derisked-UD-Q8_K_XL/NemoChonk-Nano-95B-A7B-Derisked-UD-Q8_K_XL-00002-of-00002.gguf",
            f"{REPO}/NemoChonk-Nano-95B-A7B-Derisked-GSQ-RCO-MXFP4_MOE/NemoChonk-Nano-95B-A7B-Derisked-GSQ-RCO-MXFP4_MOE-00001-of-00002.gguf",
            f"{REPO}/NemoChonk-Nano-95B-A7B-Derisked-GSQ-RCO-MXFP4_MOE/NemoChonk-Nano-95B-A7B-Derisked-GSQ-RCO-MXFP4_MOE-00002-of-00002.gguf",
        ],
        "recipe": "CreeJee NemoChonk-Nano-95B-A7B-Derisked (2026-12-31 Unified-GGUF, 68 surgical writers, zero Concise v2)",
    },
    "heretic": {
        "sources": [
            f"{REPO}/NemoChonk-Nano-95B-A7B-Heretic-Uncensored-UD-Q8_K_XL/NemoChonk-Nano-95B-A7B-Heretic-Uncensored-UD-Q8_K_XL-00001-of-00002.gguf",
            f"{REPO}/NemoChonk-Nano-95B-A7B-Heretic-Uncensored-UD-Q8_K_XL/NemoChonk-Nano-95B-A7B-Heretic-Uncensored-UD-Q8_K_XL-00002-of-00002.gguf",
            f"{REPO}/NemoChonk-Nano-95B-A7B-Heretic-Uncensored-GSQ-RCO-MXFP4_MOE/NemoChonk-Nano-95B-A7B-Heretic-Uncensored-GSQ-RCO-MXFP4_MOE-00001-of-00002.gguf",
            f"{REPO}/NemoChonk-Nano-95B-A7B-Heretic-Uncensored-GSQ-RCO-MXFP4_MOE/NemoChonk-Nano-95B-A7B-Heretic-Uncensored-GSQ-RCO-MXFP4_MOE-00002-of-00002.gguf",
        ],
        "recipe": "CreeJee NemoChonk-Nano-95B-A7B-Heretic-Uncensored (2026-12-31 Unified-GGUF, 53 surgical writers, zero Concise v2)",
    },
}

DEFAULT_PATTERN = "M-M-M*EMEMEM*EMEMEMEM*EMEMEMEM*EMEMEMEM*EMEMEMEM*EMEMEMEM*EMEMEM*EMEM-M-"
SZ = {0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8}
BLOCK = {8: (32, 34), 30: (1, 2)}
TYPE_NAME = {8: "Q8_0", 30: "BF16"}


def parse_gguf_stream(f) -> tuple[dict, int, dict[str, tuple[int, tuple[int, ...], int]]]:
    def rd(n: int) -> bytes:
        b = f.read(n)
        if len(b) != n:
            raise EOFError(f"Short read {len(b)} != {n}")
        return b

    def rstr() -> str:
        return rd(struct.unpack("<Q", rd(8))[0]).decode("utf-8", "replace")

    def skip(vt: int):
        if vt == 8:
            return rstr()
        if vt == 9:
            at, al = struct.unpack("<IQ", rd(12))
            if at in SZ:
                rd(al * SZ[at])
            else:
                for _ in range(al):
                    skip(at)
            return None
        b = rd(SZ[vt])
        if vt == 4:
            return struct.unpack("<I", b)[0]
        if vt == 10:
            return struct.unpack("<Q", b)[0]
        return None

    magic, ver, nt, nkv = struct.unpack("<4sIQQ", rd(24))
    assert magic == b"GGUF" and ver == 3, (magic, ver)
    kvs = {}
    align = 32
    for _ in range(nkv):
        k = rstr()
        vt = struct.unpack("<I", rd(4))[0]
        v = skip(vt)
        if k == "general.alignment" and isinstance(v, int) and v > 0:
            align = v
        if "hybrid_layer_pattern" in k:
            kvs[k] = v

    tensors: dict[str, tuple[int, tuple[int, ...], int]] = {}
    for _ in range(nt):
        name = rstr()
        nd = struct.unpack("<I", rd(4))[0]
        dims = struct.unpack(f"<{nd}Q", rd(8 * nd))
        tid, off = struct.unpack("<IQ", rd(12))
        tensors[name] = (tid, dims, off)

    pos = f.tell()
    data_off = ((pos + align - 1) // align) * align
    return kvs, data_off, tensors


def parse_hybrid_pattern(pat: str) -> list[dict]:
    blocks = []
    for i, ch in enumerate(pat):
        if ch in ("M", "*"):
            blocks.append({"mixer": ch, "ffn": None, "mix_sub": i, "ffn_sub": i})
        elif ch in ("-", "E"):
            blocks[-1]["ffn"] = ch
            blocks[-1]["ffn_sub"] = i if ch == "-" else blocks[-1]["mix_sub"]
        else:
            raise ValueError(f"Unexpected pattern char {ch!r}")
    return blocks


def build_tensor_specs(pat: str, local_tensors: dict | None) -> list[tuple[str, str, int]]:
    specs: list[tuple[str, str, int]] = []
    for bi, bm in enumerate(parse_hybrid_pattern(pat)):
        mp = f"layers.{bm['mix_sub']}."
        bp = f"blk.{bi}."
        if bm["mixer"] == "M":
            items = [
                (mp + "attention.wq.weight", bp + "attn_q.weight", 8),
                (mp + "attention.wk.weight", bp + "attn_k.weight", 8),
                (mp + "attention.wv.weight", bp + "attn_v.weight", 8),
                (mp + "attention.wo.weight", bp + "attn_output.weight", 8),
                (mp + "attention.wo_gate.weight", bp + "attn_gate.weight", 8),
            ]
        else:
            items = [
                (mp + "attention.wq.weight", bp + "attn_q.weight", 8),
                (mp + "attention.wk.weight", bp + "attn_k.weight", 30),
                (mp + "attention.wv.weight", bp + "attn_v.weight", 30),
                (mp + "attention.wo.weight", bp + "attn_output.weight", 8),
            ]
        if bm["ffn"] == "-":
            fp = f"layers.{bm['ffn_sub']}."
            items += [
                (fp + "ffn.ffn.w1.weight", bp + "ffn_up.weight", 8),
                (fp + "ffn.ffn.w2.weight", bp + "ffn_down.weight", 8),
            ]
        elif bm["ffn"] == "E":
            fp = f"layers.{bm['ffn_sub']}."
            items += [
                (fp + "routed_expert_down_proj.weight", bp + "ffn_latent_down.weight", 30),
                (fp + "routed_expert_up_proj.weight", bp + "ffn_latent_up.weight", 30),
                (fp + "shared_experts.w1.weight", bp + "ffn_up_shexp.weight", 8),
                (fp + "shared_experts.w2.weight", bp + "ffn_down_shexp.weight", 8),
            ]
        for mname, bname, default_tid in items:
            if local_tensors is not None:
                if mname not in local_tensors:
                    continue
                tid = local_tensors[mname][0]
            else:
                tid = default_tid
            specs.append((mname, bname, tid))
    return specs


def tensor_nbytes(tid: int, dims: tuple[int, ...]) -> int:
    bs, tb = BLOCK[tid]
    ne = 1
    for d in dims:
        ne *= d
    assert ne % bs == 0
    return (ne // bs) * tb


def fetch_one(job: dict, prev_manifest_tensors: dict, force: bool) -> dict:
    dst = TENSORS_DIR / f"{job['maya_name']}.bin"
    tmp = TENSORS_DIR / f"{job['maya_name']}.bin.tmp"
    prev = prev_manifest_tensors.get(job["maya_name"])
    if (
        not force
        and dst.exists()
        and isinstance(prev, dict)
        and prev.get("source_repo_file") == job["src_path"]
        and prev.get("sha256")
    ):
        data = dst.read_bytes()
        got_sha = hashlib.sha256(data).hexdigest()
        if got_sha == prev["sha256"]:
            return {
                "maya_name": job["maya_name"],
                "blk_name": job["blk_name"],
                "tid": job["tid"],
                "type": TYPE_NAME[job["tid"]],
                "dims": list(job["dims"]),
                "nbytes": job["nbytes"],
                "source_repo_file": job["src_path"],
                "sha256": got_sha,
            }

    fs = HfFileSystem()
    with fs.open(job["src_path"], "rb") as f:
        f.seek(job["src_abs_off"])
        raw = f.read(job["nbytes"])
    if len(raw) != job["nbytes"]:
        raise EOFError(f"{job['maya_name']}: got {len(raw)}, expected {job['nbytes']}")

    tmp.write_bytes(raw)
    os.replace(tmp, dst)
    return {
        "maya_name": job["maya_name"],
        "blk_name": job["blk_name"],
        "tid": job["tid"],
        "type": TYPE_NAME[job["tid"]],
        "dims": list(job["dims"]),
        "nbytes": job["nbytes"],
        "source_repo_file": job["src_path"],
        "sha256": hashlib.sha256(raw).hexdigest(),
    }


def main() -> None:
    ap = argparse.ArgumentParser(
        description="Fetch CreeJee Unified-GGUF (2026-12-31) trunk tensor HTTP ranges into ./tensors and ./manifest.json."
    )
    ap.add_argument("--variant", choices=sorted(VARIANTS.keys()), default="derisked", help="CreeJee track (default: derisked)")
    ap.add_argument("--input", type=Path, default=None, help="Optional Maya GGUF to read exact tensor types/pattern from")
    ap.add_argument("--workers", type=int, default=6, help="Parallel HF Range read workers (default: 6)")
    ap.add_argument("--force", action="store_true", help="Re-fetch all tensors even if already verified in manifest.json")
    ap.add_argument("--dry-run", action="store_true", help="Verify remote headers and tensor plan only; write nothing")
    args = ap.parse_args()

    t0 = time.time()
    vcfg = VARIANTS[args.variant]

    prev_manifest_tensors: dict = {}
    if MANIFEST_PATH.exists():
        try:
            prev_manifest_tensors = json.loads(MANIFEST_PATH.read_text(encoding="utf-8")).get("tensors", {})
        except Exception:
            prev_manifest_tensors = {}

    local_tensors = None
    pat = DEFAULT_PATTERN
    if args.input is not None:
        with args.input.open("rb") as f:
            kvs, _, local_tensors = parse_gguf_stream(f)
        pat = kvs.get("nemochonk.hybrid_layer_pattern") or kvs.get("nemochonk.params.hybrid_layer_pattern") or DEFAULT_PATTERN

    specs = build_tensor_specs(pat, local_tensors)

    fs = HfFileSystem()
    print(f"Indexing remote CreeJee {args.variant} GGUF headers via HTTP...", flush=True)
    remote_indices: list[tuple[str, int, dict]] = []
    for sp in vcfg["sources"]:
        with fs.open(sp, "rb") as f:
            _, data_off, idx = parse_gguf_stream(f)
        remote_indices.append((sp, data_off, idx))

    jobs = []
    for mname, bname, tid in specs:
        found = None
        seen_tids = []
        for sp, data_off, idx in remote_indices:
            if bname in idx:
                stid, sdims, soff = idx[bname]
                if stid == tid:
                    found = (sp, data_off + soff, stid, sdims)
                    break
                seen_tids.append((sp.rsplit("/", 1)[-1], stid))
        if found is None:
            raise AssertionError(f"No matching type {tid} ({TYPE_NAME.get(tid)}) for {bname}; saw {seen_tids}")
        src_path, src_abs_off, stid, sdims = found
        dims = tuple(sdims[:2])
        if local_tensors is not None:
            assert local_tensors[mname][1] == dims, f"Shape mismatch {mname}: {local_tensors[mname][1]} != {dims}"
        jobs.append({
            "maya_name": mname,
            "blk_name": bname,
            "tid": tid,
            "dims": dims,
            "nbytes": tensor_nbytes(tid, dims),
            "src_path": src_path,
            "src_abs_off": src_abs_off,
        })

    total_bytes = sum(j["nbytes"] for j in jobs)
    n_q8 = sum(1 for j in jobs if j["tid"] == 8)
    n_bf16 = sum(1 for j in jobs if j["tid"] == 30)
    print(f"Plan: {len(jobs)} tensors ({n_q8} Q8_0, {n_bf16} BF16, {total_bytes / (1024**3):.3f} GiB) -> {TENSORS_DIR}", flush=True)
    if args.dry_run:
        print(f"DRY RUN PASS in {time.time() - t0:.1f}s.", flush=True)
        return

    TENSORS_DIR.mkdir(parents=True, exist_ok=True)
    results = []
    done_bytes = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
        futs = [ex.submit(fetch_one, j, prev_manifest_tensors, args.force) for j in jobs]
        for i, fut in enumerate(concurrent.futures.as_completed(futs), 1):
            res = fut.result()
            results.append(res)
            done_bytes += res["nbytes"]
            if i % 32 == 0 or i == len(jobs):
                elapsed = time.time() - t0
                mb_s = (done_bytes / (1024 * 1024)) / max(elapsed, 0.1)
                print(
                    f"  [{i:3d}/{len(jobs)}] {done_bytes / (1024**3):.2f}/{total_bytes / (1024**3):.2f} GiB ({mb_s:.1f} MiB/s)",
                    flush=True,
                )

    results.sort(key=lambda x: x["maya_name"])
    manifest = {
        "recipe": vcfg["recipe"],
        "variant": args.variant,
        "n_tensors": len(results),
        "total_bytes": total_bytes,
        "tensors": {r["maya_name"]: r for r in results},
    }
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"Done in {time.time() - t0:.1f}s. Manifest written to {MANIFEST_PATH}", flush=True)


if __name__ == "__main__":
    main()
