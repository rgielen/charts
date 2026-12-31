---
name: hermes-webui-chart
description: "hermes-webui 1.0.0 released 2026-12-31; not deployed to a cluster yet; general findings on release channels and watch paths"
metadata:
  type: project
---

`charts/hermes-webui` 1.0.0 was published on 2026-12-31 and verified from both sources without
credentials; the GHCR package was public right away, as in [[publishing-is-verified]]. The
measurements and the reasons behind its shape are in `.claude/plans/hermes-webui.md`.

Still open, and the reason <https://github.com/rgielen/charts/issues/41> is too: whether
k3s-nuc or k3s-ze should run it. The user has not decided; ask.

The user accepted that updates of this chart merge and publish unattended. The first nightly
one has not been seen yet.

Two findings generalise past this upstream:

- **A registry tag pattern is not a release channel.** This upstream tags `v*` and `exp-v*`
  in git, and both become a bare `X.Y.Z` in the registry; `latest` has pointed at an
  experimental build. The git tag is the only thing that tells them apart, which is what the
  `upstream-stable-ref` annotation checks.
- **Watch paths are the image contract, not the config surface.** A file that changes daily
  in `-watch-paths` makes every drift check a `review` and the automation pointless. What
  the application reads belongs in `-source-roots`, see [[upstream-drift-layer-2-planned]].
