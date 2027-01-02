from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import struct
import time
from pathlib import Path

SZ = {0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8}
BLOCK = {8: (32, 34), 30: (1, 2)}
CHUNK = 64 << 20


def sha256_range(fp, off: int, n: int) -> str:
    fp.seek(off)
    h = hashlib.sha256()
    rem = n
    while rem > 0:
        b = fp.read(min(CHUNK, rem))
        if not b:
            raise EOFError(f"Short read at offset {off} ({rem} bytes left)")
        h.update(b)
        rem -= len(b)
    return h.hexdigest()


def parse_gguf_layout(path: Path) -> tuple[int, dict[str, tuple[int, tuple[int, ...], int]]]:
    with path.open("rb") as f:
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
                    f.seek(al * SZ[at], 1)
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
        align = 32
        for _ in range(nkv):
            k = rstr()
            vt = struct.unpack("<I", rd(4))[0]
            v = skip(vt)
            if k == "general.alignment" and isinstance(v, int) and v > 0:
                align = v

        tensors: dict[str, tuple[int, tuple[int, ...], int]] = {}
        for _ in range(nt):
            name = rstr()
            nd = struct.unpack("<I", rd(4))[0]
            dims = struct.unpack(f"<{nd}Q", rd(8 * nd))
            tid, off = struct.unpack("<IQ", rd(12))
            tensors[name] = (tid, dims, off)

        pos = f.tell()
        data_off = ((pos + align - 1) // align) * align
        return data_off, tensors


def main() -> None:
    ap = argparse.ArgumentParser(description="Apply CreeJee Unified-GGUF (2026-12-31) 312-tensor trunk patch to Maya-S GGUF.")
    ap.add_argument("--input", type=Path, required=True, help="Path to unpatched Maya-S GGUF")
    ap.add_argument("--output", type=Path, default=None, help="Output patched GGUF path (copies input first)")
    ap.add_argument("--in-place", action="store_true", help="Patch --input directly in place")
    ap.add_argument("--dry-run", action="store_true", help="Verify target GGUF header and tensor layout only; write nothing")
    ap.add_argument(
        "--patch-dir",
        type=Path,
        default=Path(__file__).resolve().parent,
        help="Directory containing manifest.json and tensors/",
    )
    args = ap.parse_args()

    if not args.dry_run and not args.in_place and args.output is None:
        raise SystemExit("Specify --output <path>, --in-place, or --dry-run")
    if args.in_place and args.output is not None:
        raise SystemExit("Use either --output or --in-place, not both")

    t0 = time.time()
    manifest = json.loads((args.patch_dir / "manifest.json").read_text(encoding="utf-8"))
    tensors_meta = manifest["tensors"]
    tensors_dir = args.patch_dir / "tensors"

    target = args.input if (args.in_place or args.dry_run) else args.output
    assert target is not None
    if not args.in_place and not args.dry_run:
        target.parent.mkdir(parents=True, exist_ok=True)
        print(f"Copying {args.input} -> {target}...", flush=True)
        shutil.copy2(args.input, target)

    data_off, layout = parse_gguf_layout(target)
    missing = [name for name in tensors_meta if name not in layout]
    if missing:
        raise RuntimeError(f"Target GGUF missing {len(missing)} expected tensors, e.g. {missing[:5]}")

    for name, info in tensors_meta.items():
        tid, dims, _off = layout[name]
        assert tid == info["tid"], f"Type mismatch on {name}: {tid} != {info['tid']}"
        assert list(dims) == info["dims"], f"Shape mismatch on {name}: {list(dims)} != {info['dims']}"
        bs, tb = BLOCK[tid]
        ne = 1
        for d in dims:
            ne *= d
        assert (ne // bs) * tb == info["nbytes"], f"Byte-length mismatch on {name}"

    if args.dry_run:
        print(f"DRY RUN PASS: verified layout for all {len(tensors_meta)} trunk tensors in {target} ({time.time() - t0:.1f}s)", flush=True)
        return

    with target.open("r+b") as fp:
        for i, (name, info) in enumerate(tensors_meta.items(), 1):
            blob = (tensors_dir / f"{name}.bin").read_bytes()
            got_sha = hashlib.sha256(blob).hexdigest()
            assert got_sha == info["sha256"], f"Patch tensor SHA-256 mismatch on {name}"
            _tid, _dims, off = layout[name]
            fp.seek(data_off + off)
            fp.write(blob)
            if i % 64 == 0 or i == len(tensors_meta):
                print(f"  Patched [{i:3d}/{len(tensors_meta)}] tensors...", flush=True)

    with target.open("rb") as fp:
        for name, info in tensors_meta.items():
            _tid, _dims, off = layout[name]
            got_sha = sha256_range(fp, data_off + off, info["nbytes"])
            assert got_sha == info["sha256"], f"Post-write SHA-256 mismatch on {name}"

    print(
        f"PASS: patched and SHA-256-verified all {len(tensors_meta)} trunk tensors in {target} ({time.time() - t0:.1f}s)",
        flush=True,
    )


if __name__ == "__main__":
    main()
