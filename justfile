set dotenv-load

rebuild machine="$MACHINE": fmt
	sudo nixos-rebuild switch --flake ~/dotfiles#{{machine}}

test machine="$MACHINE": fmt
	sudo nixos-rebuild test --flake ~/dotfiles#{{machine}}

fmt:
	alejandra . &>/dev/null

# Use the repo's git hooks (pre-push: flake check and secret scan). Once per clone.
hooks:
	git config core.hooksPath .githooks

# Land the current branch on main: every commit signed, CI green, fast-forward only.
ship:
	#!/usr/bin/env bash
	set -euo pipefail
	branch=$(git branch --show-current)
	[ "$branch" != main ] || { echo "ship from a branch, not main"; exit 1; }
	git fetch -q origin main
	git merge-base --is-ancestor origin/main HEAD || { echo "main moved: rebase onto origin/main first"; exit 1; }
	bad=$(git log --format='%h %G?' origin/main..HEAD | awk '$2 != "G"')
	[ -z "$bad" ] || { echo "unsigned or unverified commits:"; echo "$bad"; exit 1; }
	sha=$(git rev-parse HEAD)
	git push -q origin "$branch"
	just _wait-ci "$sha"
	git push origin "$sha:refs/heads/main"
	echo "shipped $sha to main"

# Turn a bot PR (e.g. the lock bump) into one signed commit of yours, then ship it.
accept pr:
	#!/usr/bin/env bash
	set -euo pipefail
	[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "commit or stash your changes first"; exit 1; }
	git fetch -q origin main "pull/{{pr}}/head:refs/remotes/pr/{{pr}}"
	title=$(gh pr view {{pr}} --json title -q .title)
	git switch -q -C "accept/{{pr}}" origin/main
	git merge -q --squash "pr/{{pr}}"
	git commit -q -S -m "$title" -m "Accepted from #{{pr}}."
	just ship
	gh pr close {{pr}} --comment "Landed on main as $(git rev-parse --short HEAD)."

# Wait for the CI run on a commit; fail unless it succeeds.
_wait-ci sha:
	#!/usr/bin/env bash
	set -euo pipefail
	for _ in $(seq 30); do
	  id=$(gh run list --commit {{sha}} --workflow build.yml --json databaseId -q '.[0].databaseId')
	  [ -n "$id" ] && break; sleep 10
	done
	[ -n "${id:-}" ] || { echo "no CI run found for {{sha}}"; exit 1; }
	gh run watch "$id" --exit-status
