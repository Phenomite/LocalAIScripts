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

SRC_Q8 = "CreeJee/Concise-NemoChonk-Nano-95B-A7B-Derisked-GSQ-RCO-GGUF/Concise-NemoChonk-Nano-95B-A7B-Derisked-GSQ-RCO-IQ3_XXS.gguf"
SRC_BF16_1 = "CreeJee/Concise-NemoChonk-Nano-95B-A7B-Derisked-Unsloth-UD-GGUF/UD-Q8_K_XL/Concise-NemoChonk-Nano-95B-A7B-Derisked-UD-Q8_K_XL-00001-of-00002.gguf"
SRC_BF16_2 = "CreeJee/Concise-NemoChonk-Nano-95B-A7B-Derisked-Unsloth-UD-GGUF/UD-Q8_K_XL/Concise-NemoChonk-Nano-95B-A7B-Derisked-UD-Q8_K_XL-00002-of-00002.gguf"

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


def fetch_one(job: dict) -> dict:
    dst = TENSORS_DIR / f"{job['maya_name']}.bin"
    tmp = TENSORS_DIR / f"{job['maya_name']}.bin.tmp"
    if dst.exists() and dst.stat().st_size == job["nbytes"]:
        data = dst.read_bytes()
        return {
            "maya_name": job["maya_name"],
            "blk_name": job["blk_name"],
            "tid": job["tid"],
            "type": TYPE_NAME[job["tid"]],
            "dims": list(job["dims"]),
            "nbytes": job["nbytes"],
            "source_repo_file": job["src_path"],
            "sha256": hashlib.sha256(data).hexdigest(),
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
        description="Fetch CreeJee Concise-Derisked trunk tensor ranges into ./tensors and ./manifest.json alongside this script."
    )
    ap.add_argument("--input", type=Path, default=None, help="Optional Maya GGUF to read exact tensor types/pattern from")
    ap.add_argument("--workers", type=int, default=6, help="Parallel HF Range read workers (default: 6)")
    ap.add_argument("--dry-run", action="store_true", help="Verify remote headers and tensor plan only; write nothing")
    args = ap.parse_args()

    t0 = time.time()
    local_tensors = None
    pat = DEFAULT_PATTERN
    if args.input is not None:
        with args.input.open("rb") as f:
            kvs, _, local_tensors = parse_gguf_stream(f)
        pat = kvs.get("nemochonk.hybrid_layer_pattern") or kvs.get("nemochonk.params.hybrid_layer_pattern") or DEFAULT_PATTERN

    specs = build_tensor_specs(pat, local_tensors)
    need_q8 = any(tid == 8 for _, _, tid in specs)
    need_bf16 = any(tid == 30 for _, _, tid in specs)

    fs = HfFileSystem()
    print("Indexing remote CreeJee GGUF headers...", flush=True)
    off_q8, idx_q8 = (0, {})
    off_b1, idx_b1 = (0, {})
    off_b2, idx_b2 = (0, {})
    if need_q8:
        with fs.open(SRC_Q8, "rb") as f:
            _, off_q8, idx_q8 = parse_gguf_stream(f)
    if need_bf16:
        with fs.open(SRC_BF16_1, "rb") as f:
            _, off_b1, idx_b1 = parse_gguf_stream(f)
        with fs.open(SRC_BF16_2, "rb") as f:
            _, off_b2, idx_b2 = parse_gguf_stream(f)

    jobs = []
    for mname, bname, tid in specs:
        if tid == 8:
            stid, sdims, soff = idx_q8[bname]
            src_path = SRC_Q8
            src_abs_off = off_q8 + soff
        else:
            if bname in idx_b1:
                stid, sdims, soff = idx_b1[bname]
                src_path = SRC_BF16_1
                src_abs_off = off_b1 + soff
            else:
                stid, sdims, soff = idx_b2[bname]
                src_path = SRC_BF16_2
                src_abs_off = off_b2 + soff
        assert stid == tid, f"Type mismatch {bname}: {stid} != {tid}"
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
        futs = [ex.submit(fetch_one, j) for j in jobs]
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
        "recipe": "CreeJee Concise-NemoChonk-Nano-95B-A7B-Derisked (beta*=1.00, 100% Concise v2 + 100% Blackfrost arm2 Balanced Derisked + Frozen-GDP)",
        "n_tensors": len(results),
        "total_bytes": total_bytes,
        "tensors": {r["maya_name"]: r for r in results},
    }
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"Done in {time.time() - t0:.1f}s. Manifest written to {MANIFEST_PATH}", flush=True)


if __name__ == "__main__":
    main()
