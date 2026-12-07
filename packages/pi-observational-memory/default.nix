{
  lib,
  stdenvNoCC,
  fetchurl,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "pi-observational-memory";
  version = "3.1.4";

  src = fetchurl {
    url = "https://registry.npmjs.org/pi-observational-memory/-/pi-observational-memory-${finalAttrs.version}.tgz";
    hash = "sha256-uf8OMMmvtaqSPLYOqNE9YEpSEma1nfWhq7vNkb3NMbE=";
  };

  # npm tarballs unpack into a top-level `package/` directory.
  sourceRoot = "package";
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r . $out/
    runHook postInstall
  '';

  meta = {
    description = "Observational memory extension for pi: cache-friendly tiered compaction with observations and reflections";
    homepage = "https://github.com/elpapi42/pi-observational-memory";
    license = lib.licenses.mit;
  };
})
