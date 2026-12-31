---
name: open-followups
description: "OPEN: 22 unclassified upstream settings; the single-branch upstream-sync not yet seen moving a real pull request; one unchecked index query on k3s-nuc (2026-12-24)"
metadata:
  type: project
---

Everything built on 2026-09-01 is released and verified except the items below. Each one
is either waiting on somebody else's schedule or was concluded from evidence rather than
observed directly.

**1. ~~The Renovate `ignorePaths` fix is not confirmed.~~ Resolved 2026-09-01.** Renovate
now lists `charts/manifest-llm-gateway/templates/tests/test-health.yaml` under *Detected
Dependencies* and has opened a pull request for `curlimages/curl`. The delay had a second
cause worth remembering: the `_comment_ignorePaths` key added alongside the fix made the
whole configuration invalid and stopped Renovate opening pull requests at all — see
[[renovate-json-has-no-comments]].

**2. ~~The nightly `upstream-sync` run has never happened.~~ Resolved 2026-09-02.** It
fired on schedule at 05:31 UTC, detected 6.19.1 → 6.20.0, and held the pull request because
the configuration surface had changed. The whole chain — detect, drift check, branch, pull
request, verify — ran unattended and correctly.

**3. ~~`gh` here has no `workflow` scope.~~ Resolved 2026-09-02.** The user ran
`gh auth refresh -h github.com -s repo,workflow`; pull requests touching
`.github/workflows/**` now merge through the API, and the local-squash workaround is no
longer needed.

**4. ~~The inotify limits may not be persistent.~~ Resolved 2026-12-24.** They are in
`/etc/sysctl.d/99-inotify.conf` and were still in effect after the reboot of 2026-12-11.
The symptom is worth keeping: with the default 128 `fs.inotify.max_user_instances`,
`kube-proxy` in `kind` dies, and what reaches you is `EAI_AGAIN` on the database hostname.

**5. ~~The drift check cannot see a setting read only in code.~~ Closed 2026-12-31**, by
decision of the user. `upstream_diff.py` scans `upstream-source-roots` at both commits and
answers `review` when the new one reads a variable the old one did not. Replayed against
released versions, it names the new settings of 6.26.1 and 6.29.1 by itself and still lets
6.35.3, the last unattended merge, through as `clean`.

What remains is the backlog: 22 settings of `manifest-llm-gateway` 6.36.5 are in neither
README table. It was 15 until the scan learned Nest's `config.get('NAME')`, which had hidden
the `AUTOFIX_*` and `KIRO_*` groups. `python3 .github/scripts/chart_audit.py
charts/manifest-llm-gateway --skip-image` lists them. `AUTOFIX_GLOBAL_ENABLED` and the
`MODELPARAMS_API_*` pair are candidates for values, because they switch off outbound calls;
the rest look like rows in "Deliberately not modelled".

**6. `upstream-sync` keeps one branch per chart; not yet seen doing it for real.** It used
to open a new `upstream/<chart>-<tag>` pull request every night one was held, all cut from
the same `main` and computing the same `version`, so only the first merged would have
shipped. That happened six times between 2026-09-28 and 2026-12-31 (last: #103 to #105, while
the fix sat unmerged in #100). Since #100 landed on 2026-12-31 the branch is `upstream/<chart>`, recut in place when the
upstream or the chart on `main` moves, and left alone once somebody else commits to it. The
workflow step was run against a throwaway repository with a stubbed `gh`, through every
state; GitHub itself has not moved a pull request yet. **To close this:** the next time a
release arrives while one is held, check that the same pull request was retitled, that its
stale labels are gone, and that verify and review ran against the new version.

**7. One query left from the 6.26.0 index rebuilds.** k3s-nuc went past chart 2.9.0 long ago
(2.15.0 pinned since 2026-12-19) and k3s-ze does not run this chart, so there is no upgrade
left to watch. Nobody checked whether a rebuild left an `INVALID` index behind:
`SELECT indexrelid::regclass FROM pg_index WHERE NOT indisvalid;` on the manifest database
should return nothing.

**A scheduled routine checks this file.** `rgielen/charts — open follow-ups`
(`trig_01GGA4bUnenMByUoaKa6TeYF`, Mondays 07:00 UTC,
<https://claude.ai/code/routines/trig_01GGA4bUnenMByUoaKa6TeYF>) reads this file, verifies
what is verifiable from a cloud sandbox — item 2 above, essentially — and reports the rest
as "you have to run this yourself". It reads the file rather than a copy of these items, so
editing this file is how you steer it. It does not modify the repository.

**How to apply:** work through these at the next session and delete each one as it closes;
delete the file when all are done, and turn the routine off at the link above.
