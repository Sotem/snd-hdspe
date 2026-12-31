{
	description = "Audio driver for the RME HDSPe range of cards";
	inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

	outputs = { self, nixpkgs }: 
	let
		lib = nixpkgs.lib;
		systems = [ "x86_64-linux" "aarch64-linux"];
    forAllSystems = lib.genAttrs systems;

    packages = forAllSystems(system:
      let pkgs = nixpkgs.legacyPackages.${system};
      in {
        default = pkgs.linuxPackages.callPackage snd-hdspe {
          pahole = pkgs.pahole;
          kmod = pkgs.kmod;
        };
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
			pahole,
			kmod,
		}:

		let
			warnings =
				lib.optional (!stdenv.hostPlatform.isx86_64)
					"This module has not been tested on ${stdenv.hostPlatform.system}";
		in
		lib.showWarnings warnings (stdenv.mkDerivation {
			pname = "snd-hdspe";
			inherit version;

			src = self;

			nativeBuildInputs = [ pahole kmod ] ++ kernel.moduleBuildDependencies;

			hardeningDisable = [ "all" ];

			makeFlags = [
				"KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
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
				license = licenses.gpl2;
				platforms = platforms.linux;
			};              
		});
	in {

		inherit packages;

		nixosModules.default = { config, lib, pkgs, ... }: {
			
			options.snd-hdspe.enable = lib.mkEnableOption "RME HDSPe snd-hdspe driver";

			config = lib.mkIf config.snd-hdspe.enable {
				boot.extraModulePackages = [
					(config.boot.kernelPackages.callPackage snd-hdspe {
						pahole = pkgs.pahole;
						kmod = pkgs.kmod;
					})
				];

				# The snd-hdspe driver conflicts with snd_hdspm drivers.
				boot.blacklistedKernelModules = [ "snd_hdspm" ];
			};
		};
	};
}
