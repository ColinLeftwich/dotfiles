# CLAUDE.md

Rules for anyone, human or agent, working in this repo. This repo is public: it holds code only.

## Docs live in a private repo

- The docs (decisions, plans, procedures, open questions) are in a separate private repo, checked out beside this one at `../dotfiles-docs`. Read its `CLAUDE.md` and `INDEX.md` before starting work. If it isn't there, ask before doing anything.
- A decision exists only once it's written in the docs repo. Record it there, never only in chat.
- Nothing personal goes in this repo. Code, comments and commit messages say what and how, never why. Reasons, choices and plans go in the docs repo.

@../dotfiles-docs/CLAUDE.md

## Repo rules

- Secrets only through sops, never plain text in Nix or anywhere else in the repo.
- One module per service.
- Plain NixOS modules before containers, and containers before complex tooling.
- Keep the Nix simple enough for the owner to read and review: plain imports, no custom Nix libraries, no custom options, no clever functional tricks. Third-party dependencies are fine when they're well maintained, widely used, free of known security problems and unlikely to be abandoned; check that before adding one, and say what you checked.
- Run `nix flake check` before proposing a change.
- Never delete or move the owner's data without permission, and never run anything that wipes a disk.
- Once they exist: every commit signed; never push to main or run raw git merges, only `just ship` and `just accept`.
