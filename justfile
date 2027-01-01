set dotenv-load

rebuild machine="$MACHINE": fmt
	sudo nixos-rebuild switch --flake ~/dotfiles#{{machine}}

test machine="$MACHINE": fmt
	sudo nixos-rebuild test --flake ~/dotfiles#{{machine}}

check:
	nix flake check

fmt:
	alejandra . &>/dev/null
