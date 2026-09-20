{
  alsa-lib,
  cups,
  dbus,
  dpkg,
  fetchurl,
  fontconfig,
  freetype,
  glib,
  gnupg,
  krb5,
  lib,
  libdrm,
  libfido2,
  libglvnd,
  libsecret,
  libice,
  libsm,
  libx11,
  libxcomposite,
  libxcursor,
  libxdamage,
  libxext,
  libxfixes,
  libxi,
  libxrandr,
  libxrender,
  libxcb,
  libxkbcommon,
  makeWrapper,
  mesa,
  nspr,
  nss,
  stdenv,
  systemd,
}:

let
  release = import ./release.nix;
  appDir = "$out/lib/protonmail/bridge";
  runtimeLibraries = [
    alsa-lib
    cups
    dbus
    fontconfig
    freetype
    glib
    krb5
    libdrm
    libfido2
    libglvnd
    libsecret
    libxkbcommon
    mesa
    nspr
    nss
    stdenv.cc.cc.lib
    systemd
    libice
    libsm
    libx11
    libxcomposite
    libxcursor
    libxdamage
    libxext
    libxfixes
    libxi
    libxrandr
    libxrender
    libxcb
  ];
  signature = fetchurl {
    url = release.signatureUrl;
    hash = release.signatureSha256;
  };
  signingKey = fetchurl {
    url = release.keyUrl;
    hash = release.keySha256;
  };
in
stdenv.mkDerivation {
  pname = "protonmail-bridge-official";
  inherit (release) version;

  src = fetchurl {
    inherit (release) url;
    hash = release.sha256;
  };

  nativeBuildInputs = [
    dpkg
    gnupg
    makeWrapper
  ];

  unpackPhase = ''
    runHook preUnpack

    export GNUPGHOME="$TMPDIR/gnupg"
    mkdir -m 700 "$GNUPGHOME"
    fingerprint=$(gpg --batch --show-keys --with-colons ${signingKey} \
      | awk -F: '$1 == "fpr" { print $10; exit }')
    test "$fingerprint" = "D51E64D3E63EDC3EEF7864CEE2C75D68E6234B07"
    gpg --batch --quiet --import ${signingKey}
    gpg --batch --verify ${signature} "$src"

    dpkg-deb -x "$src" source
    cd source
    runHook postUnpack
  '';

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r usr/lib usr/share "$out/"
    rm -f "$out/bin/protonmail-bridge"
    mkdir -p "$out/bin"

    patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} \
      "$out/lib/protonmail/bridge/bridge" \
      "$out/lib/protonmail/bridge/proton-bridge"

    makeWrapper "$out/lib/protonmail/bridge/proton-bridge" \
      "$out/bin/protonmail-bridge" \
      --prefix LD_LIBRARY_PATH : "${appDir}/lib:${lib.makeLibraryPath runtimeLibraries}" \
      --set-default QT_PLUGIN_PATH "${appDir}/plugins" \
      --set-default QML2_IMPORT_PATH "${appDir}/qml"

    substituteInPlace "$out/share/applications/protonmail-bridge.desktop" \
      --replace-fail "Exec=protonmail-bridge" "Exec=$out/bin/protonmail-bridge"
    runHook postInstall
  '';

  meta = {
    description = "Official Proton Mail Bridge binary, verified with Proton's signing key";
    homepage = "https://proton.me/mail/bridge";
    license = lib.licenses.gpl3Plus;
    mainProgram = "protonmail-bridge";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
