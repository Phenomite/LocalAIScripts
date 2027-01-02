# CreeJee Unified (2026-12-31) trunk patch for Maya Nemochonk

Fetches surgical trunk tensors via HTTP range requests from `CreeJee/NemoChonk-Nano-95B-A7B-Unified-GGUF` (default `--variant derisked`, or `--variant heretic`; zero `Concise v2`).

1. Dry-run remote HTTP headers against your stock Maya-S GGUF (writes nothing):
   - `uv run --with huggingface_hub python fetch-creejee-tensors.py --variant derisked --input <maya-s-stock.gguf> --dry-run`
2. Fetch all 312 trunk tensors via HTTP ranges into `./tensors` and `./manifest.json`:
   - `uv run --with huggingface_hub python fetch-creejee-tensors.py --variant derisked --input <maya-s-stock.gguf>`
3. Apply to a copy (or `--in-place` / `--dry-run`):
   - `uv run --with huggingface_hub python apply-maya-s-patch.py --input <maya-s-stock.gguf> --output <maya-s-derisked.gguf>`
