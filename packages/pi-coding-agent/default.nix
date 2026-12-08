{
  lib,
  buildNpmPackage,
  fetchurl,
  python3,
  runCommand,
}:

let
  version = "1.8.0";
  upstream = fetchurl {
    url = "https://registry.npmjs.org/@earendil-works/pi-coding-agent/-/pi-coding-agent-${version}.tgz";
    hash = "sha256-MrC6bcFRpMo+9GOE56YoNd9aeF90+BugzxHXvipdtrw=";
  };
  # Published tarballs no longer ship a lockfile; upstream publishes this
  # install lock instead. See make-shrinkwrap.py.
  installLock = fetchurl {
    url = "https://raw.githubusercontent.com/earendil-works/pi/v${version}/packages/coding-agent/install-lock/package-lock.json";
    hash = "sha256-miTr/Ry0ecjTovwlXi362Q9/iS1eXpKCADhoGOcFmo8=";
  };
  src =
    runCommand "pi-coding-agent-${version}-patched.tar.gz"
      {
        nativeBuildInputs = [ python3 ];
      }
      ''
        mkdir -p work
        tar xzf ${upstream} -C work
        cd work/package

        python3 ${./make-shrinkwrap.py} ${installLock} package.json npm-shrinkwrap.json

        cd ..
        tar czf $out package
      '';
in
buildNpmPackage {
  pname = "pi-coding-agent";
  inherit version src;
  sourceRoot = "package";
  npmDepsFetcherVersion = 2;
  npmDepsHash = "sha256-UIHJIcwtvx/PLdvfy9j0VQVJ7FDYfByB/wnSG3N4HZI=";
  dontNpmBuild = true;
  meta = {
    description = "Coding agent CLI with read, bash, edit, write tools and session management";
    homepage = "https://pi.dev";
    license = lib.licenses.mit;
    mainProgram = "pi";
  };
}
