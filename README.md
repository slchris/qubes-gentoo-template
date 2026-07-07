# qubes-gentoo-template

Build configuration and scripts for producing a **Gentoo TemplateVM** for
[Qubes OS](https://www.qubes-os.org) **R4.3**, using
[qubes-builderv2](https://github.com/QubesOS/qubes-builderv2).

> **Status:** early / experimental. No published binary template yet — this repo
> is about *building* one from source.

## What this is

Qubes does not ship a ready-to-clone Gentoo template for R4.3 (the last stable
community Gentoo template was R4.1; R4.2 only ever had a single testing build).
Gentoo is a source distribution, so the template must be **built from a stage3
tarball and compiled**. This repo holds the pieces to do that on R4.3:

- the **builderv2 config** for the Gentoo targets (`gentoo`, `gentoo-minimal`,
  `gentoo-xfce`), pinned to `qubes-release: r4.3`;
- the **chroot/build scripts** (stage3 bootstrap, Portage sync, per-flavor
  package lists) — a maintained fork of the stale upstream
  [QubesOS/qubes-builder-gentoo](https://github.com/QubesOS/qubes-builder-gentoo);
- the wiring to the [qubes-gentoo](https://github.com/slchris/qubes-gentoo)
  overlay, which supplies the Qubes guest ebuilds.

## Why it exists

The upstream Gentoo build path is unmaintained (~2023) and R4.2-pinned, with
known blockers on a current system — an expired Gentoo release signing key, the
deprecated 17.1 Portage profile, and a missing `release4.3` overlay branch. This
repo carries the R4.3-oriented fixes so the template can actually be built today.

## How it works (high level)

```
stage3 tarball (distfiles.gentoo.org, GPG + SHA512 verified)
        │
        ▼
  chroot + Portage sync
        │
        ├─ gentoo overlay (github.com/slchris/qubes-gentoo)  ← Qubes ebuilds
        │
        ▼
  emerge per-flavor package lists  (minimal / xfce)
        │
        ▼
  qubes-template-gentoo-*.rpm  →  install in dom0
```

## Building

Run in a **Fedora or Debian build qube** (not dom0), with a ≥30 GB private
volume. Building compiles from source and can take **many hours** per flavor.

```sh
git clone https://github.com/QubesOS/qubes-builderv2.git
cd qubes-builderv2
git submodule update --init
sudo dnf install -y $(cat dependencies-fedora.txt)
sudo dnf install -y $(cat dependencies-fedora-qubes-executor.txt)

# Use the R4.3 builder config from this repo, then build gentoo-minimal first:
./qb --builder-conf <this-repo>/builder-r4.3.yml package fetch
./qb --builder-conf <this-repo>/builder-r4.3.yml -t gentoo-minimal template fetch prep build

# Resulting RPM lands under artifacts/templates/. Install in dom0:
#   sudo qubes-dom0-update --action=install /path/to/qubes-template-gentoo-minimal-*.rpm
```

See [BUILD.md](BUILD.md) for the full, step-by-step procedure and known fixes
(this file will be added as the build config lands).

## Related

- [qubes-gentoo](https://github.com/slchris/qubes-gentoo) — the ebuild overlay this build consumes
- [qubes-salt-config](https://github.com/slchris/qubes-salt-config) — Salt formulas that use the installed template (`salt/gentoo`, `salt/templates/gentoo-dev`)

## License

SPDX-License-Identifier: MIT
