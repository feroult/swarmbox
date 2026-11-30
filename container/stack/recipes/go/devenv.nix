# recipe: Go (the release of the pinned nixpkgs) with gopls and the standard Go programs
{ pkgs, ... }: {
  # swarmbox-stack: packages (managed by `swarmbox-stack add/remove`; edit freely outside this block)
  packages = [
  ];
  # swarmbox-stack: end

  languages.go.enable = true;
}
