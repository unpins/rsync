{
  description = "rsync as a single self-contained binary";

  nixConfig = {
    extra-substituters = [ "https://unpins.cachix.org" ];
    extra-trusted-public-keys = [ "unpins.cachix.org-1:DDaShjbZ8VvcqxeTcAU3kV9vxZQBlyb7V/uLBHfTynI=" ];
  };

  inputs.unpins-lib.url = "github:unpins/nix-lib";

  # Native Linux/macOS comes from pkgsStatic.rsync with three overrides: the
  # build machine's python3 for the test scripts' shebangs, the answers to four
  # run-time configure probes (runProbeAnswers), and no rsync-ssl man page
  # (dropRsyncSslMan). The upstream test suite runs where the build can execute
  # the target.
  #
  # Windows goes through Cosmopolitan (not mingw — rsync forks the
  # sender/receiver/generator and execs the remote shell, which msvcrt can't
  # do). See ./cosmo.nix for the recipe and the one dependency quirk.
  outputs = { self, unpins-lib }:
    let
      # Four capabilities rsync settles with AC_RUN_IFELSE, which a cross build
      # never runs -- so autoconf took the "no" branch on all four and the
      # binary came out weaker than any distro's. Not cosmetic: with `-H`,
      # hard-linked symlinks and FIFOs were copied as separate files instead of
      # preserved, `--link-dest` refused to link them, and `do_mkstemp()` fell
      # back to `mktemp()` + `open(O_EXCL|O_CREAT)`.
      #
      # The answers belong to the target's kernel and libc, so they were
      # measured by running the upstream probe bodies on the real targets
      # (windows' differ and live in ./cosmo.nix):
      #
      #                        linux-musl   darwin   windows (cosmo)
      #   hardlink-symlink        yes        yes          yes
      #   hardlink-special        yes        yes          no
      #   socketpair              yes        yes          yes
      #   secure-mkstemp          yes        yes          no  (mode 0664)
      #
      # Copy the probe body from configure.ac rather than writing one: it uses
      # `linkat(…, 0)` when HAVE_LINKAT, which is what `do_link()` calls, and on
      # darwin the two disagree -- plain `link()` follows the symlink and fails
      # on a dangling one, so probing with it mis-answers darwin `no`.
      #
      # Also HAVE_C99_VSNPRINTF (musl and darwin both are): the "no" branch
      # renames snprintf to rsync's lib/snprintf.c, which 3.5's t_acl does not
      # link.
      runProbeAnswers = {
        rsync_cv_HAVE_C99_VSNPRINTF = "yes";
        rsync_cv_can_hardlink_symlink = "yes";
        rsync_cv_can_hardlink_special = "yes";
        rsync_cv_HAVE_SOCKETPAIR = "yes";
        rsync_cv_HAVE_SECURE_MKSTEMP = "yes";
      };

      # `rsync-ssl` is a /bin/sh helper that shells out to `openssl s_client`
      # or stunnel; it is not a program this binary can hold, and it is not
      # shipped. Its man page is, though: the man harvest takes the package's
      # whole `man` output, so `unpin man rsync-ssl` answered for a command the
      # user has no way to run. Drop the page. (`rsyncd.conf.5` stays — it
      # documents the config file `rsync --daemon` reads, and the daemon is
      # right here.)
      dropRsyncSslMan = old: {
        postInstall = (old.postInstall or "") + ''
          rm -f $out/share/man/man1/rsync-ssl.1*
        '';
      };
    in
    unpins-lib.lib.mkStandaloneFlake {
      inherit self;
      dnsFallback = true; # resolves hostnames; opt into the Android DNS fallback
      name = "rsync";
      smoke = [ "--version" ];
      smokePattern = "^rsync +version [0-9]+\\.[0-9]+";

      # Build via the unpin-llvm engine + emit a bitcode multicall module.
      engine = "unpin-llvm";
      multicall = {
        programs = [{ name = "rsync"; }];
      };
      # rsync 3.5.0's recipe writes `${python3}/bin/python3` into the shebangs
      # of its test scripts. That is text in `preBuild`, never a program the
      # build runs on the target, yet it names the HOST python: here that is
      # a whole static CPython (sqlite, gdbm, readline, …) built with the
      # engine, and on darwin and cosmo one nixpkgs refuses to evaluate, so
      # the build failed before it started. The build machine's python is the
      # right one for a shebang anyway: the tests run there.
      build = pkgs: ((pkgs.pkgsStatic.rsync.override {
        python3 = pkgs.pkgsStatic.buildPackages.python3;
      }).overrideAttrs
        (old: {
          doCheck = pkgs.stdenv.buildPlatform.canExecute pkgs.stdenv.hostPlatform;
          # rsync 3.5 links libidn2 by bare -lidn2; the static archive needs
          # its Libs.private too.
          LIBS = "-lunistring";
          # On top of nixpkgs' exclusions: three tests chgrp to a group the
          # build's user namespace does not map, which fails with EINVAL (the
          # test's own os.chown included); hardlinks-emlink-recovery injects
          # EMLINK by LD_PRELOAD, which a static binary never loads;
          # output-control-chars runs `locale -a`, absent from the sandbox.
          preCheck = (old.preCheck or "") + ''
            export RSYNC_EXCLUDE="''${RSYNC_EXCLUDE:+$RSYNC_EXCLUDE,}chgrp,daemon-groupmap-wild,ownership-depth,hardlinks-emlink-recovery,output-control-chars"
          '';
        } // runProbeAnswers))
        .overrideAttrs dropRsyncSslMan;
      # The cosmo build's man output happens not to carry the page today (only
      # `rsync.1` and `rsyncd.conf.5` reach the .exe), but the prune goes on
      # this path too so the two cannot drift: `windowsBuild` does not go
      # through `build`, so a wrapper on `build` alone never touches the .exe.
      windowsBuild = pkgs:
        (import ./cosmo.nix { inherit unpins-lib; } pkgs).overrideAttrs dropRsyncSslMan;
    };
}
