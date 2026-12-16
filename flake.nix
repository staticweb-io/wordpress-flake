{
  description = "WordPress flake";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/DeterminateSystems/nixpkgs-weekly/0.1";
  };

  outputs =
    {
      self,
      nixpkgs,
      ...
    }:
    let
      supportedSystems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
      forAllSystems =
        function: nixpkgs.lib.genAttrs supportedSystems (system: function nixpkgs.legacyPackages.${system});
      ourLib = import ./src/lib.nix;
    in
    {
      checks = forAllSystems (
        pkgs:
        let
          packages = self.packages.${pkgs.stdenv.hostPlatform.system};
          # Updates a copy of WordPress, keeping the log, the exit status,
          # and what's left in its TMPDIR. Succeeds even when the update
          # fails, so that Nix caches the result.
          update-result = pkgs.runCommand "update-wordpress-result" { } ''
            mkdir -p "$out" site tmp
            cp -r ${packages.default}/share/wordpress/. site
            chmod -R u+w site
            status=0
            TMPDIR="$PWD/tmp" ${pkgs.lib.getExe packages.update-wordpress} site \
              > "$out/log" 2>&1 || status=$?
            echo "$status" > "$out/status"
            ls -A tmp > "$out/leftover"
          '';
        in
        {
          update-wordpress = pkgs.runCommand "update-wordpress-check" { } ''
            cat ${update-result}/log
            if [ "$(cat ${update-result}/status)" != 0 ]; then
              echo "update-wordpress exited with status $(cat ${update-result}/status)"
              exit 1
            fi
            if [ -s ${update-result}/leftover ]; then
              echo "update-wordpress left these in TMPDIR:"
              cat ${update-result}/leftover
              exit 1
            fi
            touch "$out"
          '';
        }
      );
      devShells = forAllSystems (pkgs: {
        default =
          with pkgs;
          mkShell {
            buildInputs = [
              jq
              jsonfmt
            ];
          };
      });
      lib = ourLib;
      packages = forAllSystems (
        pkgs:
        with pkgs;
        let
          mkWPUpdater =
            wordpress-source:
            (ourLib.mkWPUpdater {
              inherit
                lib
                pkgs
                replaceVarsWith
                wordpress-source
                ;
            });
          versionsJSON = lib.importJSON (self + "/wordpress-versions.json");
          versions = lib.attrsets.mapAttrs (
            name: data:
            (import ./src/wordpress.nix {
              inherit (pkgs) lib stdenv fetchzip;
              version = data.version;
              hash = data.hash;
            })
          ) (removeAttrs versionsJSON [ "latest" ]);
          latest = versions.${versionsJSON.latest};
          updaters = lib.attrsets.mapAttrs' (
            name: wordpress-source: lib.attrsets.nameValuePair ("update-" + name) (mkWPUpdater wordpress-source)
          ) versions;
        in
        versions
        // {
          default = latest;
        }
        // updaters
        // {
          update-wordpress = mkWPUpdater latest;
        }
      );
    };
}
