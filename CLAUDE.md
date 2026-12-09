# Lyra — Project Context

Lyra is a programming language under active development. This workspace holds nine sub-projects: grammar, compiler, two editor extensions, the public website, Vega (a game studio written in Lyra, retro consoles first), Sheliak (its console emulator), Termina (a Warp-style terminal), and Squad (a 3D tactics game).

## Working Agreements

- **Commit directly to `main`.** No feature branches (single-developer workspace). Commit only when asked.
- **Lyra sources read top-down.** `main` at the top, the functions it calls below in rough order of use; for a library, public API first, private helpers after. Order is for the reader only — there is no forward-declaration constraint.
- **Keep todo items succinct** — 2–3 sentences max.
- **Maintenance:** when changing code, update the relevant docs — `CLAUDE.md` at the root and in each sub-project (packages, files, commands, architecture, focus), and **`lyra/LANGUAGE.md` for any language rule or semantics**.
- **CLAUDE.md records rules, not history.** Reasoning goes in `lyra/COMPLETED.md`; open work in `lyra/todo.md`.

## Sub-Projects

| Directory | Language | Purpose |
|---|---|---|
| `tree-sitter-lyra/` | JavaScript | tree-sitter grammar |
| `lyra/` | Go | Parser, AST, types, collector, typechecker, LSP server, compiler CLI |
| `lyra-vscode-ext/` | TypeScript | VS Code extension — launches the LSP server |
| `lyra-zed-ext/` | Rust (wasm) | Zed extension — launches the LSP server; owns its tree-sitter queries |
| `lyra-website/` | Astro | Public site — dev blog and docs (Starlight) |
| `vega/` | Lyra | Game studio on lyra's `ui`: retro consoles, and modern platforms through `std.game` (SDL3) — **private, proprietary** |
| `sheliak/` | Lyra | Genesis emulator for Vega — MIT; its repo is private until published |
| `termina/` | Lyra | Terminal emulator after Warp (blocks, an editor for the command line) — MIT; its repo is private until published |
| `squad/` | Lyra | 3D squad game — hex-grid tactics on `bindings.gpu3d` first (`vega/todo.md` § Squad tactics) — **private, proprietary** |

The Go module (`github.com/Lyra-Language/lyra`) depends on the grammar via a `replace` directive to `../tree-sitter-lyra`. Each sub-project has its own `CLAUDE.md`.

## Bootstrapping the Workspace

Each sub-project is an **independent Git repo** under `Lyra-Language` — **not submodules**. The workspace repo tracks only `CLAUDE.md`, `README.md`, `LINUX.md`, `lyra.code-workspace` and the setup scripts (`.gitignore` ignores the rest). `README.md` covers per-OS prerequisites and the Windows execution-policy step; `LINUX.md` is the tested Linux walkthrough, clone to Vega and Sheliak running — **keep it current when a build step, package or script changes**.

```bash
./setup.sh              # clone anything missing, fetch the rest   (setup.ps1 on Windows)
./setup.sh --pull       # also fast-forward each repo to upstream
./setup.sh --https      # https:// remotes instead of git@
```

- Idempotent; processes the grammar first; removes a failed clone's partial directory.
- Points a repo that ships `tools/hooks/` at them (`core.hooksPath`, unless set otherwise):
  lyra's pre-push hook runs CI's `lyrafmt --check` on what a push carries.
- `--pull` fast-forwards **only clean repos with no local commits** — dirty/diverged trees are reported, never merged or reset.
- Fetches untracked test suites last, each pinned by the repo using it: resvg's SVG tests (`lyra/tools/resvg-tests.sh` → `lyra/cmd/lyrac/testdata/svg/`).
- **No git-lfs needed**: `tree-sitter-lyra/src/parser.c` (~15 MB) is ordinary tracked text. Only historical commits need lfs.

## Running the Suite on Linux (`asan.sh`)

Runs tests in a Debian container (`asan.Dockerfile`), mounting `lyra/` and `tree-sitter-lyra/` read-only. No Node/tree-sitter CLI needed. Caches live in a named volume, separate from host artifacts.

```bash
./asan.sh                 # ASan suite (pkg/backend/llvm)
./asan.sh ./...           # whole suite on Linux
./asan.sh --shell         # interactive shell
./asan.sh --rebuild       # rebuild the image
LEAKS=1 ./asan.sh         # also LeakSanitizer (expect known noise)
```

- **Catches:** (a) memory faults; (b) **invalid IR Apple clang can't diagnose** — the container pins `clang-15` (14 can't split coroutines, 16 dropped typed pointers), whose typed pointers reject function-type mismatches.
- It is not the fix for ASan missing faults (that was `sanitize_address` instrumentation in the harness; see `lyra/CLAUDE.md`).
- **Clears the container's Go build cache when `parser.c` changes** (keyed on size+mtime), since Go doesn't hash `#include`d sources.
- **Preflights ASan** and fails hard if it can't link/run (Debian's `clang` lacks `libclang-rt-dev`; without it every ASan test skips).
- **Carries the tree-sitter runtime** (built from source, pinned like CI — never Debian's too-old package) so lyrafmt, LSP formatting and the Lyra collector run rather than skip; a **preflight fails a stale image** built before it (`./asan.sh --rebuild`). The pin moves with CI's and `tree-sitter-lyra/package.json`'s.
- **Carries HarfBuzz, FreeType and DejaVu Sans**, as CI does, so the `ui` layout, cascade and text tests run rather than skip; a preflight fails an image built without them.

## Critical Cross-Project Dependency

After changing `tree-sitter-lyra/grammar.js`:
1. `npx tree-sitter generate` — regenerate `src/parser.c`
2. `go clean -cache` — **required**: otherwise tests silently run against the old grammar
3. `go test ./...`

**CI for `lyra`** (`.github/workflows/ci.yml`) checks out the **`tree-sitter-lyra` remote** and builds its **committed `src/parser.c`** — not your local sibling, and not regenerated (nothing in CI checks `parser.c` against `grammar.js`). Two things must both hold:
1. **Push ordering:** push the grammar change to `tree-sitter-lyra` **before (or with)** the dependent `lyra` code, or CI fails every test using the new grammar. **Commit the regenerated `parser.c` with the grammar** — CI tests that file, so a `grammar.js` pushed alone changes nothing CI sees.
2. **Cache staleness:** the CGO binding does `#include "../../src/parser.c"`, which Go's cache doesn't hash, so a restored `setup-go` cache keeps the old parser. **Keep the `go clean -cache` step** in CI.

**Zed** (`lyra-zed-ext/extension.toml`) pins `tree-sitter-lyra` **by commit** and compiles `parser.c` itself. A grammar change reaches Zed only once pushed *and* the pin is bumped; a pin to an unpushed commit fails the build. Queries live in `lyra-zed-ext/languages/lyra/`; a query naming a node that no longer exists makes Zed drop the file and **all Lyra highlighting disappears**. See `lyra-zed-ext/CLAUDE.md`.

## Where to Look

- **Language semantics:** `lyra/LANGUAGE.md` — not auto-loaded; read the relevant section before changing or relying on language behaviour.
- **Compiler map** (packages, cross-package rules, per-package READMEs): `lyra/CLAUDE.md`.

## Current Development Focus

`lyrafmt`, the formatter written in Lyra, as the self-hosting probe — it keeps finding compiler bugs rather than formatter ones. Beside it, `lyra/examples/SDL3/` grows the SDL3 bindings example by example towards an NES-style game, and `lyra/ui/` is a GUI framework written in Lyra (a display list drawn through SDL3 behind swappable `Platform`/`Renderer` traits; `lyra/ui/README.md`). The typechecker is maintenance: exhaustiveness and the purity work are built, and what turns up is a position that accepts a value it should refuse. Detail in `lyra/CLAUDE.md`; open work in `lyra/todo.md`; finished work and reasoning in `lyra/COMPLETED.md`.
