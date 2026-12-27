{ pkgs, perSystem, ... }:
let
  piTypes = perSystem.llm-agents.pi.overrideAttrs {
    pname = "pi-types";
    preInstall = "";
    postInstall = "";
    dontFixup = true;
    doInstallCheck = false;
    installPhase = ''
      mkdir -p $out/@earendil-works/pi-coding-agent
      cp -r node_modules/. $out/
      cp -r package.json dist $out/@earendil-works/pi-coding-agent/
    '';
  };
  src = pkgs.lib.fileset.toSource {
    root = ../../pi;
    fileset = pkgs.lib.fileset.unions [
      ../../pi/extensions
      ../../pi/tsconfig.json
    ];
  };
in
pkgs.runCommand "pi-extensions-check"
  {
    nativeBuildInputs = [
      pkgs.typescript
      pkgs.prettier
    ];
  }
  ''
    cp -r ${src}/. .
    ln -s ${piTypes} node_modules
    tsc -p .
    prettier --check extensions tsconfig.json
    touch $out
  ''
