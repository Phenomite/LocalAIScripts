# CreeJee's Concise patch for Maya Nemochonk

First fetch the tensors using http ranges script `uv run --with huggingface_hub python fetch-creejee-tensors.py`, then:

- Verify headers only (writes nothing)
  - `uv run --with huggingface_hub python apply-maya-s-patch.py --input <maya.gguf> --dry-run`
- Stream and patch in-place
  - `uv run --with huggingface_hub python apply-maya-s-patch.py --input <maya.gguf> --in-place`
- OR copy to a new file and patch
  - `uv run --with huggingface_hub python apply-maya-s-patch.py --input <src.gguf> --output <dst.gguf>`
