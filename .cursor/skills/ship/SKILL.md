---
name: ship
description: Self-describing Ship compiler entrypoint (`ship skill`). Use whenever reading, searching, branching, creating, editing, testing, or linking Ship code.
---

# Ship

## Non-Negotiable CAD Rules (Read First)

1. **NEVER `Read`, `Grep`, or raw-edit `.sexp` files.** ALWAYS read, search, and edit Ship code through `ship` over `ship-serve` (`ship symbols`, `ship inspect`, `ship query`, `ship edit`) with explicit `<scope>@<branch>` targets (e.g. `apps/myapp@live`, `apps/myapp@feat`).
2. **NEVER resend whole modules/files or hand-indent giant heredocs.** Formatting is automatic — compact one-liners are parsed into canonical CAD AST and auto-formatted on save. Send small, surgical one-line edits (`ship edit patch`, `replace`, `insert`, `delete`, `rewrite`, small `def add --into` / `def set`).
3. **NEVER use `git worktree`.** ALWAYS use native CAD branches (`ship branch new`, `ship diff`, `ship merge` with explicit `--strategy=squash` or `--strategy=no-squash`; back-merge `@live` with `ship merge <scope>@live --into <branch> --strategy=no-squash`).

## Surgical Read & Edit Examples

```sh
ship symbols apps/myapp@live --query main
ship inspect 'apps/myapp@live#App/main' --syntax both --paths
ship query run apps/myapp@live @outline
ship edit patch apps/myapp@feat App.main '(old-expr)' '(new-expr)' --why "Update expression"
ship edit replace apps/myapp@feat @<id>/body '(+ x 1)' --why "Replace body"
ship edit def add apps/myapp@feat --into App '(fn inc ((x Int)) (returns Int) (+ x 1))' --why "Add inc"
```

## Live Compiler Introspection

The `ship` binary is the live source of truth — run it instead of guessing:

```sh
ship skill                      # overview, rules, and available skill topics
ship skill <topic>              # workflow | edit | syntax | modules | style | queries | uris | batches | workspace
ship --help                     # every command (`ship help <cmd>`, `ship edit --help`)
ship syntax [section]           # Surface <-> Tree grammar (`ship render '<form>'`)
```

Details: `ship skill workflow`.