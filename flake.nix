{
	description = "Audio driver for the RME HDSPe range of cards";
	inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

	outputs = { self, nixpkgs }: 
	let
		inherit (nixpkgs) lib;
		testedSystems = [ "x86_64-linux" ];
		linuxSystems = lib.filter (lib.hasSuffix "-linux") lib.systems.flakeExposed;
    forAllSystems = lib.genAttrs linuxSystems;

    packages = forAllSystems(system:
      let pkgs = nixpkgs.legacyPackages.${system};
      in {
        default = pkgs.linuxPackages.callPackage snd-hdspe { };
      }
    );

		# Extract PACKAGE_VERSION from Makefile
		version =
			let
				lines = lib.splitString "\n" (builtins.readFile ./Makefile);
				versionLine = lib.findFirst
					(line: lib.hasPrefix "PACKAGE_VERSION" line)
					(throw "PACKAGE_VERSION not found in Makefile")
					lines;
			in
			lib.removePrefix "PACKAGE_VERSION := " versionLine;

		snd-hdspe = {
			lib,
			stdenv,
			kernel,
			kmod,
		}:
		lib.warnIf (!lib.any (x: x == stdenv.hostPlatform.system) testedSystems) "This module has not been tested on '${stdenv.hostPlatform.system}'."
    (stdenv.mkDerivation {
			pname = "snd-hdspe";
			inherit version;

			src = self;

			nativeBuildInputs = [ kmod ] ++ kernel.moduleBuildDependencies;

			hardeningDisable = [ "all" ];

			makeFlags = [
				"KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
				"GIT_HASH=${self.shortRev or self.dirtyShortRev or "unknown"}"
				"GIT_DESCRIBE=${version}"
			] ++ kernel.commonMakeFlags;

			installTargets = [ "modules_install" ];
			installFlags = [
				"-C" "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
				"M=$(PWD)"
				"INSTALL_MOD_PATH=${placeholder "out"}"
				"INSTALL_MOD_DIR=extra"
			] ++ kernel.commonMakeFlags;

			postInstall = ''
				rm -f "$out/lib/modules/${kernel.modDirVersion}"/modules.*
			'';

			meta = with lib; {
				description = "ALSA driver for RME HDSPe MADI/AES/RayDAT/AIO/AIO Pro cards";
				homepage = "https://github.com/Schroedingers-Cat/snd-hdspe";
				license = licenses.gpl2Plus;
				platforms = platforms.linux;
			};              
		});
	in {

		inherit packages;

		nixosModules.default = { config, lib, ... }: {
			
			options.snd-hdspe.enable = lib.mkEnableOption "RME HDSPe snd-hdspe driver";

			config = lib.mkIf config.snd-hdspe.enable {
				boot.extraModulePackages = [
					(config.boot.kernelPackages.callPackage snd-hdspe { })
				];

				# The snd-hdspe driver conflicts with snd_hdspm drivers.
				boot.blacklistedKernelModules = [ "snd_hdspm" ];
			};
		};
	};
}
