# recipe: Rust stable with cargo, clippy and rustfmt
{ pkgs, ... }: {
  # swarmbox-stack: packages (managed by `swarmbox-stack add/remove`; edit freely outside this block)
  packages = [
  ];
  # swarmbox-stack: end

  languages.rust.enable = true;
}
