# recipe: Java 21 (Temurin-compatible OpenJDK) with Gradle and Maven
{ pkgs, ... }: {
  # swarmbox-stack: packages (managed by `swarmbox-stack add/remove`; edit freely outside this block)
  packages = [
  ];
  # swarmbox-stack: end

  languages.java = {
    enable = true;
    jdk.package = pkgs.jdk21;
    gradle.enable = true;
    maven.enable = true;
  };
}
