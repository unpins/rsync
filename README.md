# rsync

[rsync](https://rsync.samba.org/) as a single self-contained binary, built natively for Linux, macOS, and Windows.

[![CI](https://github.com/unpins/rsync/actions/workflows/rsync.yml/badge.svg)](https://github.com/unpins/rsync/actions)
![Linux](https://img.shields.io/badge/Linux-✓-success?logo=linux&logoColor=white)
![macOS](https://img.shields.io/badge/macOS-✓-success?logo=apple&logoColor=white)
![Windows](https://img.shields.io/badge/Windows-✓-success?logo=windows&logoColor=white)

Part of the [unpins](https://unpins.org) catalog; install it with [`unpin`](https://github.com/unpins/unpin): `unpin install rsync`.

## Usage

Run `rsync` with [unpin](https://github.com/unpins/unpin):

```bash
unpin rsync -av src/ dst/
```

To install it onto your PATH:

```bash
unpin install rsync
```

## Man pages

`rsync.1` and `rsyncd.conf.5` are embedded in the binary — read them with `unpin man rsync` and `unpin man rsync rsyncd.conf`.

## Build locally

```bash
nix build github:unpins/rsync
./result/bin/rsync --version
```

Or run directly:

```bash
nix run github:unpins/rsync
```

The first invocation will offer to add the [unpins.cachix.org](https://unpins.cachix.org) substituter so most pulls come pre-built.

## Manual download

The [Releases](https://github.com/unpins/rsync/releases) page has standalone binaries for manual download.

## Build notes

- **Windows** uses [Cosmopolitan](https://justine.lol/cosmopolitan/), not mingw: rsync runs its sender, receiver and generator as separate `fork`ed processes and `exec`s the remote shell — primitives mingw's msvcrt lacks.
- `rsync --version` lists the same capabilities a distribution build does on Linux and macOS (socketpairs, hardlink-specials, hardlink-symlinks), and `-H` preserves hard-linked symlinks and hard-linked FIFOs instead of copying them.
- **Windows** lacks four of them: hardlink-specials (Cosmopolitan has no FIFOs or device nodes to link), ACLs (`-A`), extended attributes (`-X`) and `--preallocate`, which Cosmopolitan does not provide.
- One upstream optimization is off: the SIMD rolling checksum on Linux x86_64, which needs `ifunc`, and musl doesn't have it. Upstream only offers it on x86_64 Linux anyway.
- **Not included:** `rsync-ssl`, a `/bin/sh` script that runs an external `openssl` or `stunnel`.
- **Tests:** rsync's test suite runs on native builds (0 failures under static-musl) and is skipped on cross targets the build host can't execute. Besides the tests nixpkgs leaves out, three that change a file's group to one the build sandbox does not map are left out.
