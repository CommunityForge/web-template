# The Supabase CLI at a release new enough for the native stack runtime (`[experimental] stack`,
# `supabase start --runtime native`, `supabase stack install`). nixpkgs still ships an older
# release; drop this file once `pkgs.supabase-cli` reaches the same version.
#
# The release binaries, not a source build: the CLI is a Bun-compiled program built from a Bun/pnpm
# monorepo the Nix sandbox cannot fetch for. The hashes are the release's own published checksums.
# From 3.0.0 a release is the one `supabase` program, with no Go sidecar beside it.
#
# Usage statistics are OFF: `supabase` is a wrapper setting `SUPABASE_TELEMETRY_DISABLED=1`, which the
# CLI honors. Every caller (dev shell, launchers, CI) runs the wrapper.
#
# On macOS the wrapper also puts `/usr/bin` LAST on PATH: the native stack finds the user's home
# with `dscacheutil`, a macOS program with no Nix package, run by name. A caller whose PATH is the
# dev shell's alone, as OpenForge's Preview is, otherwise fails `supabase start` with
# `NotFound: ChildProcess.spawn (dscacheutil …)`. Last, so nothing of the dev shell is shadowed.
#
# NOT stripped and NOT patched: a Bun-compiled binary carries its program as a payload that strip
# and patchelf damage. The Linux build therefore runs on a host with a standard glibc loader (WSL
# Ubuntu, CI's Ubuntu runners), not on bare NixOS.
{ pkgs }:
let
  version = "3.4.0";
  platforms = {
    aarch64-darwin = {
      asset = "darwin_arm64";
      hash = "sha256-Ywzz9Sghwz7WAj5/OV4d6vXMB8Coi34aryWWbB/KmW0=";
    };
    aarch64-linux = {
      asset = "linux_arm64";
      hash = "sha256-NfIR7eO0tq5HnLaq9vMj2/VvcmjatQPPT1SbKXNYBAI=";
    };
    x86_64-linux = {
      asset = "linux_amd64";
      hash = "sha256-2C+PyKFhHEW5QisQN49h32FDJffiViSs2jcEVEUT1qw=";
    };
  };
  platform = platforms.${pkgs.stdenv.hostPlatform.system};
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "supabase-cli";
  inherit version;
  src = pkgs.fetchurl {
    url = "https://github.com/supabase/cli/releases/download/v${version}/supabase_${version}_${platform.asset}.tar.gz";
    inherit (platform) hash;
  };
  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  dontPatchELF = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  installPhase = ''
    runHook preInstall
    install -Dm755 -t $out/bin supabase
    wrapProgram $out/bin/supabase --set SUPABASE_TELEMETRY_DISABLED 1${pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isDarwin " --suffix PATH : /usr/bin"}
    runHook postInstall
  '';
  meta = {
    description = "Supabase CLI";
    homepage = "https://github.com/supabase/cli";
    license = pkgs.lib.licenses.mit;
    mainProgram = "supabase";
    platforms = builtins.attrNames platforms;
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
  };
}
