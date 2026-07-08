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
stage3 tarball (China mirror, GPG + SHA512 verified)
        │
        ▼
  chroot  ── /etc/portage/{make.conf,repos.conf,binrepos.conf}  (rendered, China mirrors)
        │
        ├─ Qubes overlay  ← unpacked from a LOCAL tarball (no GitHub on the builder)
        │                    packaged + signature-verified on the dev box
        ▼
  emerge per-flavor package lists  (minimal / xfce / gnome)
        │
        ▼
  qubes-template-gentoo-*.rpm  →  install in dom0
```

## Repo layout

```
config/build.conf              central config — every tunable is a variable here
                               (mirrors, profile, overlay source, signing key)
portage-config/*.in            make.conf / repos.conf / binrepos.conf templates
                               with @VAR@ placeholders (China mirrors by default)
scripts/render-config.sh       fill the templates from build.conf
scripts/deploy-to-builder.sh   verify overlay signature → tar it → render config
                               → scp both into the build qube
builder-gentoo/                qubes-builder-gentoo fork with the PR#13 fixes
                               (fresh Gentoo key .20250806, 23.0 profile, and a
                               local-tarball overlay path — see distribution.sh)
```

## Design choices (why it's set up this way)

- **Everything is a variable in `config/build.conf`.** Mirrors, Gentoo profile,
  overlay source, and signing key are all tunables; scripts source that file and
  env vars override it. No mirror URL is hard-coded in a script.
- **China mirrors by default** (TUNA): `GENTOO_MIRRORS`, the Portage rsync tree,
  the stage3 source, and the binhost all point at `mirrors.tuna.tsinghua.edu.cn`.
- **The overlay is delivered as a local tarball, not git-cloned.** The build
  machine can't reach GitHub, so `deploy-to-builder.sh` packages the overlay on
  the dev box (where the GPG signing key lives), verifies its commit signature,
  and copies the tar in; `distribution.sh` (`OVERLAY_SOURCE=local`) just unpacks
  it. A `git` mode remains for machines that do have GitHub access.
- **Overlay trust is via commit signature.** Overlay commits are signed with the
  maintainer's key (`CCA190F75CEA7FAB8A49F00045D10727855239D3`); the deploy step
  verifies it before packaging. Manifests are regenerated in the chroot.

## Building (outline)

Run in a **Fedora or Debian build qube** (not dom0), ≥30 GB private volume;
compiling from source takes **many hours** per flavor (the binhost helps a lot).

```sh
# 1) On the dev box: package overlay + config and copy into the build qube
./scripts/deploy-to-builder.sh ~/git/slchris/qubes-gentoo user@<builder>:<port>

# 2) On the builder: run qubes-builderv2 with the R4.3 community config,
#    build gentoo-minimal first (OVERLAY_SOURCE=local picks up the tarball).
#    Resulting RPM installs in dom0 via qubes-dom0-update --action=install.
```

Full step-by-step (with the expected first-failure at the old key, now fixed by
PR#13) is being validated on a real R4.3 builder — see the build task.
(this file will be added as the build config lands).

## Related

- [qubes-gentoo](https://github.com/slchris/qubes-gentoo) — the ebuild overlay this build consumes
- [qubes-salt-config](https://github.com/slchris/qubes-salt-config) — Salt formulas that use the installed template (`salt/gentoo`, `salt/templates/gentoo-dev`)

## License

SPDX-License-Identifier: MIT
