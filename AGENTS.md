# AGENTS.md

## NON-NEGOTIABLE CAD RULES (READ FIRST)

1. **NEVER `Read`, `Grep`, or raw-edit `.sexp` files** with file tools, text editors, `sed`, `perl`, Python, or shell redirects — ALWAYS use `ship symbols`, `ship inspect`, `ship query`, and `ship edit` over `ship-serve`.
2. **NEVER resend whole modules/files or hand-indent giant heredocs.** Formatting is automatic — compact one-liners are parsed into canonical CAD AST and auto-formatted on save. Send small, surgical one-line edits (`ship edit patch`, `replace`, `insert`, `delete`, `rewrite`, small `def add --into` / `def set`).
3. **NEVER use `git worktree`.** ALWAYS use native CAD branches (`ship branch`, `ship diff`, `ship merge`).
4. **Always pass explicit `<scope>@<branch>` targets** (e.g. `apps/demo@live`, `apps/demo@feat`, `.@live`, `Std@live`).

This is a Ship workspace (`workspace.sexp`). See `.cursor/skills/ship/SKILL.md` and `ship skill` for full live guidance.

## Self-Discovery
- `ship --help`, `ship help <cmd>`, `ship edit --help`
- `ship syntax [section]`, `ship guide [topic]`, `ship skill [topic]`, `ship render '<form>'`

## Core Loop
- **Read**: `ship symbols apps/demo@live --query <name>`, `ship inspect ship:apps/demo@live#App/main --syntax both --paths`, `ship query run apps/demo@live @outline`
- **Branch**: `ship branch new apps/demo@feat --whole`
- **Edit (one-line surgical, auto-formatted)**: `ship edit patch apps/demo@feat App.main '(old)' '(new)' --why "..."`, `ship edit replace`, `ship edit insert`, `ship edit delete`, `ship edit rewrite`, `ship edit def add apps/demo@feat --into App '(fn ...)' --why "..."`, `ship edit def set`
- **Verify**: `ship check apps/demo@feat`, `ship test apps/demo@feat --mode both`, `ship exec apps/demo@feat`
- **Ship**: `ship diff apps/demo@feat`, `ship merge apps/demo@feat --into live --strategy=squash --why "..."` (explicit `--strategy=squash|no-squash` required; back-merge with `ship merge apps/demo@live --into <branch> --strategy=no-squash`), `ship fmt --check .`

## Linking Ship Symbols (`ship:` URIs)
Link symbols with `ship:` URIs instead of `.sexp` line numbers:
- Format: `ship:<scope>[:<library>][@<branch>][#<symbol>]`
- Examples: `ship:apps/demo#App/main`, `ship:apps/demo@feat#App/`, `ship:Std#Wire/Derive/flaw`
- Look up with `ship symbols <scope>@<branch> --query <name>` and inspect with `ship inspect <uri>`.
