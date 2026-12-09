# Lyra Workspace

Development workspace for [Lyra](https://github.com/Lyra-Language), a programming language under active development.

This repo tracks only workspace files — this README, `LINUX.md`, `CLAUDE.md`, `lyra.code-workspace` and the setup scripts. The code lives in eight **independent Git repos** (not submodules; nothing pins their commits):

| Directory | Language | Purpose |
|---|---|---|
| [`tree-sitter-lyra/`](https://github.com/Lyra-Language/tree-sitter-lyra) | JavaScript | tree-sitter grammar for Lyra |
| [`lyra/`](https://github.com/Lyra-Language/lyra) | Go | Parser, AST, type system, typechecker, LSP server, compiler CLI |
| [`lyra-vscode-ext/`](https://github.com/Lyra-Language/lyra-vscode-ext) | TypeScript | VS Code extension — launches the LSP server |
| [`lyra-zed-ext/`](https://github.com/Lyra-Language/lyra-zed-ext) | Rust (wasm) | Zed extension — launches the LSP server |
| [`lyra-website/`](https://github.com/Lyra-Language/lyra-website) | Astro | Public site — dev blog and docs/guides |
| `vega/` | Lyra | Game studio, retro consoles first (private repo; `setup.sh` reports it as failed without access) |
| `sheliak/` | Lyra | Console emulator for Vega, MIT (private repo until published) |
| `termina/` | Lyra | Terminal emulator after Warp, MIT (private repo until published) |
| `squad/` | Lyra | 3D squad tactics game (private repo) |

## Quick start

**macOS / Linux**

```bash
git clone https://github.com/Lyra-Language/lyra-workspace.git
cd lyra-workspace
./setup.sh
```

**Windows (PowerShell)**

```powershell
git clone https://github.com/Lyra-Language/lyra-workspace.git
cd lyra-workspace
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

Windows blocks unsigned local scripts by default, hence `-ExecutionPolicy Bypass`. Alternatively, allow scripts for the current session only:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\setup.ps1
```

Either way you end up with all eight sub-projects side by side. On Linux, [LINUX.md](LINUX.md) takes it from here to Vega and Sheliak running.

## Prerequisites

**For the formatter probe** (`lyra/examples/lyrafmt/`): the tree-sitter runtime, **0.25 or newer** — the generated parser is ABI 15 (`LANGUAGE_VERSION` in `tree-sitter-lyra/src/parser.c`), and an older runtime is found by `pkg-config` and then refuses the grammar at run time. macOS: `brew install tree-sitter`. Ubuntu 26.04's `libtree-sitter-dev` (0.25.9) is new enough; on Debian 12 and Ubuntu 24.04 and older the packaged one is 0.20 (bookworm 0.20.7, 24.04 0.20.8) and **too old**, so build it from source, as CI does:

```bash
curl -fsSL https://github.com/tree-sitter/tree-sitter/archive/refs/tags/v0.25.10.tar.gz | tar xz
sudo make -C tree-sitter-0.25.10 install PREFIX=/usr/local && sudo ldconfig
```

Then `lyra/examples/lyrafmt/libs.sh` builds the grammar archive.

**To clone:** Git — macOS: preinstalled / `brew install git`; Debian/Ubuntu: `apt install git`; Windows: [git-scm.com](https://git-scm.com).

**To build and test:**

| Tool | Why |
|---|---|
| Go 1.25.4+ | building and testing `lyra/` |
| A C compiler (clang/gcc) | the parser is CGO; the LLVM backend tests compile and run real binaries |
| Node.js 22.12+ | `tree-sitter-lyra/` and `lyra-website/` (Astro 7 requires ≥ 22.12) |
| `rustup` | `lyra-zed-ext/` — Zed builds it to wasm and adds `wasm32-wasip1` itself |
| SDL3 | Vega, Sheliak, Termina and lyra's `ui` — macOS: `brew install sdl3`; Linux: see [LINUX.md](LINUX.md) |
| cmake and ninja | `lyra/tools/llvm-m68k.sh`, the Genesis toolchain Vega builds ROMs with — macOS: `brew install cmake ninja` |
| Xcode (optional) | `lyrac --target ios`/`ios-simulator` — builds for iOS, and runs in the Simulator; `lyra/tools/sdl3-ios.sh` builds SDL3 for it (with cmake and ninja). An iPhone or iPad also needs a provisioning profile Xcode made for your team (any project signed for the device makes one) and Developer Mode on |
| zig and Docker (optional) | `lyrac --target linux-arm64`/`linux-x86_64` from a Mac — zig links (`brew install zig`), Docker runs |

Git LFS is **not** required; only checking out a historical commit of `tree-sitter-lyra` (from when `src/parser.c` lived in LFS) needs it.

## Running setup

Both scripts are idempotent: they clone what's missing, fetch what exists, and exit non-zero if any repo had a problem.

| macOS / Linux | Windows | What it does |
|---|---|---|
| `./setup.sh` | `.\setup.ps1` | Clone missing repos, fetch existing ones, report status |
| `./setup.sh --pull` | `.\setup.ps1 -Pull` | Also fast-forward each repo to its upstream |
| `./setup.sh --https` | `.\setup.ps1 -Https` | Clone over `https://` instead of `git@` (no SSH key needed) |
| `./setup.sh --help` | `Get-Help .\setup.ps1` | Usage |

- Flags combine: `./setup.sh --pull --https`.
- `--https` affects **new clones only**; switch an existing repo with `git -C <repo> remote set-url origin …`.
- `--pull` fast-forwards only a clean repo with no local commits. Dirty or diverged repos are reported and left untouched — never merged, rebased, stashed or reset.
- A repo shipping `tools/hooks/` gets them as its `core.hooksPath` (unless one is set already): lyra's pre-push hook refuses a push CI's `lyrafmt --check` would fail. Skip it once with `git push --no-verify`.
- Then it fetches test suites too large to track, pinned by the repo that uses them: resvg's SVG tests into `lyra/cmd/lyrac/testdata/svg/` (25 MB, `lyra/tools/resvg-tests.sh`; on Windows through Git for Windows' `bash`). A re-run does nothing when the pinned commit is there.

## Verifying the workspace

```bash
cd lyra
go build ./...
go test ./...
```

Then open `lyra.code-workspace` in VS Code. Its `lyra.languageServerPath` is `${workspaceFolder}/build/lyra-lsp` (what `lyra/build.sh` produces); remove it to use `lyra-lsp` from your `PATH`.

## Linux, step by step

**[LINUX.md](LINUX.md)** goes from a fresh machine — packages, GitHub access, cloning this repo — through building Lyra, the grammar and the Genesis toolchain to building and running Vega and Sheliak. For Ubuntu 26.04 on Intel/AMD or ARM, and other distributions through an Ubuntu container.

## Troubleshooting

- **Clone fails with a permission/authentication error** — the scripts default to SSH. Without a GitHub SSH key, use `./setup.sh --https`.
- **`.\setup.ps1` is "not digitally signed"** — the execution policy; use `powershell -ExecutionPolicy Bypass -File .\setup.ps1`.
- **"directory exists but is not a Git repo"** — something non-clone is at that path. Move it aside and re-run.
- **A repo shows "ahead"/"behind" and won't update** — `--pull` protecting your work. Resolve it in that repo (commit, stash, push or merge), then re-run.
- **`tree-sitter-lyra` `npm run test`/`build` can't find `aarch64-linux-gnu-gcc`** (ARM64 Linux, with some tree-sitter CLI builds — seen on Fedora, not on Ubuntu 26.04) — the prebuilt tree-sitter CLI thinks it is cross-compiling. Set `CC` explicitly (add `export CC=gcc` to your profile to persist):

  ```bash
  CC=gcc npm run test
  ```
- **The parser compile is killed partway** — `src/parser.c` is ~15 MB and `cc1` needs real memory; on a small VM that's an OOM kill. Add RAM or swap.

## Working on Lyra

Each sub-project has its own `README.md` and `CLAUDE.md`. Start with [`lyra/`](https://github.com/Lyra-Language/lyra).

After editing `tree-sitter-lyra/grammar.js`, regenerate the parser **and** clear Go's build cache (Go doesn't hash the `#include`d `parser.c`), or tests silently run against the old grammar:

```bash
cd tree-sitter-lyra && npx tree-sitter generate
cd ../lyra && go clean -cache && go test ./...
```

## Running the suite on Linux

`./asan.sh` runs the tests in a Debian container. Needs Docker; it mounts the repos and builds its image on first use.

```bash
./asan.sh              # the AddressSanitizer suite
./asan.sh ./...        # the whole suite, on Linux
./asan.sh --shell      # shell inside the container
```

Run it before pushing memory-model changes: it catches memory faults and invalid LLVM IR that macOS's clang cannot diagnose (Debian's clang still uses typed pointers). See `CLAUDE.md` for details.
