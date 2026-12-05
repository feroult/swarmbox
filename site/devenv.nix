# recipe: an empty environment; add any nixpkgs package with `swarmbox-stack add NAME`
{ pkgs, ... }: {
  # swarmbox-stack: packages (managed by `swarmbox-stack add/remove`; edit freely outside this block)
  packages = [
    pkgs.python3Packages.fonttools
    pkgs.python3Packages.brotli
  ];
  # swarmbox-stack: end
}
