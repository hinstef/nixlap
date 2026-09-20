{
  asar,
  dpkg,
  electron,
  fetchurl,
  lib,
  makeWrapper,
  stdenv,
}:

let
  release = import ./release.nix;
  mainProgram = "proton-mail";
in
stdenv.mkDerivation {
  pname = "protonmail-desktop-local";
  inherit (release) version;

  src = fetchurl {
    inherit (release) url;
    hash = release.sha256;
  };

  dontConfigure = true;
  dontBuild = true;

  nativeBuildInputs = [
    asar
    dpkg
    makeWrapper
  ];

  preUnpack = ''
    echo "${release.protonSha512}  $src" | sha512sum --check --status
  '';

  # Proton's Electron archive assumes Debian's filesystem layout. Keep the
  # official application code intact apart from making its resources path
  # point at the immutable Nix store output.
  preInstall = ''
    asar extract usr/lib/proton-mail/resources/app.asar tmp
    rm usr/lib/proton-mail/resources/app.asar
    substituteInPlace tmp/.webpack/main/index.js \
      --replace-fail "process.resourcesPath" "'$out/share/proton-mail'"
    asar pack tmp usr/lib/proton-mail/resources/app.asar
    rm -r tmp
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/proton-mail
    cp -r usr/share/ $out/
    cp -r usr/lib/proton-mail/resources/* $out/share/proton-mail/
    install -Dm444 $out/share/pixmaps/proton-mail.png \
      $out/share/icons/hicolor/512x512/apps/proton-mail.png
    substituteInPlace $out/share/applications/proton-mail.desktop \
      --replace-fail "Exec=proton-mail %U" "Exec=$out/bin/${mainProgram} %U"
    runHook postInstall
  '';

  preFixup = ''
    makeWrapper ${lib.getExe electron} $out/bin/${mainProgram} \
      --add-flags $out/share/proton-mail/app.asar \
      --add-flags "--ozone-platform=x11" \
      --set-default ELECTRON_FORCE_IS_PACKAGED 1 \
      --set-default ELECTRON_IS_DEV 0 \
      --inherit-argv0
  '';

  meta = {
    description = "Official Proton Mail and Calendar desktop application";
    homepage = "https://proton.me/mail/download";
    license = lib.licenses.gpl3Plus;
    mainProgram = mainProgram;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
