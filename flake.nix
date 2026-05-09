{
  description = "NixOS in MicroVMs";

  nixConfig = {
    extra-substituters = [ "https://microvm.cachix.org" ];
    extra-trusted-public-keys = [ "microvm.cachix.org-1:oXnBc6hRE3eX5rSYdRyMYXnfzcCxC7yKPTbZXALsqys=" ];
  };

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  inputs.microvm = {
    url = "github:microvm-nix/microvm.nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, microvm }@inputs:
    let
      system = "x86_64-linux";
    in {
      packages.${system} = {
        default = self.packages.${system}.my-microvm;
        my-microvm = self.nixosConfigurations.my-microvm.config.microvm.declaredRunner;
      };

      nixosConfigurations = {
        my-microvm = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs; };
          modules = [
            microvm.nixosModules.microvm
            {
              networking.hostName = "my-microvm";
              networking.interfaces.eth0.useDHCP = true;
              networking.nameservers = [ "8.8.8.8" "1.1.1.1" ];

              users.users.root.password = "root";

              # Enable SSH
              services.openssh = {
                enable = true;
                settings = {
                  PermitRootLogin = "yes";
                  PasswordAuthentication = true;
                };
              };

              # Open SSH port
              networking.firewall.allowedTCPPorts = [ 22 ];

              microvm = {
                mem = 4024;

                volumes = [
                  {
                    mountPoint = "/var";
                    image = "var.img";
                    size = 256;
                  }
                  {
                    image = "nix-store-overlay.img";
                    mountPoint = "/nix/.rw-store";
                    size = 20960;
                  }
                ];

                writableStoreOverlay = "/nix/.rw-store";

                shares = [
                  {
                    proto = "9p";
                    tag = "ro-store";
                    source = "/nix/store";
                    mountPoint = "/nix/.ro-store";
                    readOnly = false;
                  }
                ];

                interfaces = [
                  {
                    type = "user";
                    id = "usernet";
                    mac = "02:00:00:01:01:01";
                  }
                ];

                # Forward host port 2222 -> guest port 22 for SSH
                qemu.extraArgs = [
                  "-netdev" "user,id=usernetdev,hostfwd=tcp::2222-:22"
                ];

                hypervisor = "qemu";
                socket = "control.socket";
              };

              nix = {
                settings = {
                  experimental-features = [ "nix-command" "flakes" ];
                  sandbox = false;
                  build-dir = "/nix/.rw-store/nix-build";
                  trusted-users = [ "root" "@wheel" ];
                };
                registry.nixpkgs.flake = inputs.nixpkgs;
              };
            }
          ];
        };
      };
    };
}