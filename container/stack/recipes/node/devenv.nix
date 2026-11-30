# recipe: Node.js 22 with npm
{ pkgs, ... }: {
  # swarmbox-stack: packages (managed by `swarmbox-stack add/remove`; edit freely outside this block)
  packages = [
  ];
  # swarmbox-stack: end

  languages.javascript = {
    enable = true;
    package = pkgs.nodejs_22;
    npm.enable = true;
  };
}
