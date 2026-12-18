{
  lib,
  appimageTools,
  codex-acp,
  electron_44,
  fetchurl,
  kirocrew,
  lsof,
  makeWrapper,
  makeDesktopItem,
  stdenvNoCC,
}:

let
  pname = "kirocrew-desktop";
  # Match the Crew backend currently pinned in nixpkgs.
  version = "0.12.2";
  src = fetchurl {
    url = "https://github.com/kirodotdev/KiroCrew/releases/download/v${version}/KiroCrew-${version}-x86_64.AppImage";
    hash = "sha256-EPyQ8NCyOnEpXVryvLg2RquJlUeRpJgOH8P1ICdrS38=";
  };
  contents = appimageTools.extract { inherit pname version src; };
  desktopItem = makeDesktopItem {
    name = "kirocrew";
    desktopName = "Kiro Crew";
    genericName = "AI Development Workspace";
    comment = "Kiro Crew desktop app";
    exec = "kirocrew-desktop %U";
    icon = "kirocrew";
    categories = [ "Development" ];
    keywords = [
      "kiro"
      "crew"
      "codex"
      "AI"
    ];
    mimeTypes = [ "x-scheme-handler/kirocrew" ];
    startupWMClass = "KiroCrew";
    terminal = false;
  };
in
stdenvNoCC.mkDerivation {
  inherit pname version;
  dontUnpack = true;
  nativeBuildInputs = [ makeWrapper ];
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/kirocrew" "$out/bin"
    cp ${contents}/resources/app.asar "$out/share/kirocrew/app.asar"
    # Crew's local-owner check compares namespaces. An FHS/AppImage bubblewrap
    # environment makes host terminals foreign to its gateway, breaking login.
    # Native Electron uses the Nix-packaged gateway from PATH on the host.
    makeWrapper ${lib.getExe electron_44} "$out/bin/kirocrew-desktop" \
      --add-flags "$out/share/kirocrew/app.asar" \
      --prefix PATH : ${
        lib.makeBinPath [
          kirocrew
          codex-acp
          lsof
        ]
      }
    install -Dm644 ${contents}/.DirIcon "$out/share/icons/hicolor/256x256/apps/kirocrew.png"
    install -Dm644 ${desktopItem}/share/applications/kirocrew.desktop "$out/share/applications/kirocrew.desktop"
    runHook postInstall
  '';
  meta = {
    description = "Kiro Crew native desktop app";
    homepage = "https://kiro.dev/crew/";
    license = lib.licenses.asl20;
    mainProgram = "kirocrew-desktop";
    platforms = [ "x86_64-linux" ];
  };
}
