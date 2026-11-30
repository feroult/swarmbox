# recipe: Python 3.13 with uv
{ pkgs, ... }: {
  # swarmbox-stack: packages (managed by `swarmbox-stack add/remove`; edit freely outside this block)
  packages = [
  ];
  # swarmbox-stack: end

  languages.python = {
    enable = true;
    package = pkgs.python313;
    uv.enable = true;
  };
}
