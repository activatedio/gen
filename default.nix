with import <nixpkgs> {};

stdenv.mkDerivation {
  name = "gen";
  buildInputs = with pkgs; [
    go
    gnumake
  ];
  shellHook = ''
    export GOPATH=$HOME/go
    export PATH=$PATH:$GOPATH/bin
  '';
  hardeningDisable = [ "fortify" ];
}
