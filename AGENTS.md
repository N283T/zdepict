# zdepict — 2D/3D depiction, movies, and WASM viewer for biomolecular structures and small molecules

## Checks

```bash
zig fmt --check src/ build.zig
zig build test --summary all            # unit, CLI, C API tests + wasm32-freestanding viewer.wasm.gz
zig build -Doptimize=ReleaseFast
zig build lib -Doptimize=ReleaseFast && (cd python && uv run pytest)
```

## Reference & data

- No numerical oracle (visualization tool; quality is checked via unit tests and legibility benchmarks).
- Structure data: `$HOME/pdb` (AFDB under `$HOME/pdb/afdb`), read-only.

## Invariants

- Deterministic output: identical input and options always produce byte-identical PNG, SVG, movie, and HTML viewer files.
- `src/root.zig` (`zdepict` module) and `src/wasm.zig` must compile cleanly on `wasm32-freestanding` (`+simd128`, `+bulk_memory`, `+nontrapping_fptoint`, `+sign_ext`).
- Trajectory readers (`traj`) and BinaryCIF decoding (`bcif`) come from `zbiokit-commons`; SMILES 2D/3D comes from `zchem`.
- Every self-contained HTML viewer embeds `viewer.wasm.gz` and `THIRD_PARTY_NOTICES.md`.

## Do not

- Introduce native-only I/O or threading into `src/root.zig` or `src/wasm.zig`.
- Change CLI `--help` text without updating `docs/cli.md` (CI checks exact match).
- Modify `$HOME/pdb`.
