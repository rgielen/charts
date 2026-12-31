#!/usr/bin/env python3
"""Watch the upstream container image of every chart and bump it.

A chart opts in through annotations in its Chart.yaml:

    annotations:
      charts.rgielen.de/upstream-image: docker.io/example/app
      charts.rgielen.de/upstream-tag-pattern: '^[0-9]+\\.[0-9]+\\.[0-9]+$'
      charts.rgielen.de/upstream-releases: https://github.com/example/app/releases/tag/v{version}
      charts.rgielen.de/upstream-stable-ref: refs/tags/v{version}  # optional

`detect` prints a JSON array of the charts whose image has a newer tag, without
touching anything. `apply` writes the two version lines for one chart.
`branch-state` says what to do with the update branch a chart may already have.

The chart's own `version` has to move together with `appVersion`: the release
workflow packages every chart but only publishes versions that do not exist yet,
so an appVersion bump without a version bump is a green run that ships nothing.
That coupling is the entire reason this script exists instead of a Renovate rule.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

ANNOTATION_IMAGE = "charts.rgielen.de/upstream-image"
ANNOTATION_PATTERN = "charts.rgielen.de/upstream-tag-pattern"
ANNOTATION_RELEASES = "charts.rgielen.de/upstream-releases"
# For an upstream that publishes several channels under the same image tag shape.
# Only a version whose git ref exists under this name is a candidate.
ANNOTATION_STABLE_REF = "charts.rgielen.de/upstream-stable-ref"
SOURCE_LABEL = "org.opencontainers.image.source"

# The author every commit of the nightly run carries. Anything else on an update
# branch is somebody's work.
BOT_EMAIL = "41898282+github-actions[bot]@users.noreply.github.com"

SEMVER = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")


def parse_version(value: str) -> tuple[int, int, int]:
    match = SEMVER.match(value.strip().strip('"').strip("'"))
    if not match:
        raise ValueError(f"not a three-part semantic version: {value!r}")
    return tuple(int(part) for part in match.groups())  # type: ignore[return-value]


def parse_chart(text: str) -> dict:
    """Read the handful of Chart.yaml fields we need out of its text.

    Deliberately line-based rather than a YAML parse: the same code path writes
    the file back, and comments in Chart.yaml carry real information that a
    round-trip through a plain YAML loader would drop. Taking text rather than a
    path is what lets release_notes.py read a Chart.yaml straight out of a git
    object, where there is no file to point at.
    """
    fields: dict[str, str] = {}
    in_annotations = False
    for line in text.splitlines():
        top = re.match(r"^([A-Za-z][\w]*):\s*(.*)$", line)
        if top:
            key, value = top.group(1), top.group(2).strip()
            in_annotations = key == "annotations"
            if value:
                fields[key] = value.strip('"').strip("'")
            continue
        if in_annotations:
            nested = re.match(r"^\s+([^:\s]+):\s*(.+)$", line)
            if nested:
                fields[nested.group(1)] = nested.group(2).strip().strip('"').strip("'")
    return fields


def read_chart(path: Path) -> dict:
    return parse_chart(path.read_text())


def list_tags(image: str) -> list[str]:
    result = subprocess.run(
        ["crane", "ls", image], capture_output=True, text=True, check=True
    )
    return [tag for tag in result.stdout.splitlines() if tag]


def stable_only(tags: list[str], template: str, image: str, known_tag: str) -> list[str]:
    """Drop the image tags that have no matching git ref in the source repository.

    The repository comes from the image's own source label, read from the version
    the chart ships today. One `ls-remote` answers for every tag at once; asking
    per candidate would be a request for each of more than a thousand tags. A
    failure raises, like an unreachable registry does: carrying on without the
    filter would propose exactly the builds it exists to keep out.
    """
    config = subprocess.run(
        ["crane", "config", f"{image}:{known_tag}"], capture_output=True, text=True, check=True
    )
    labels = json.loads(config.stdout).get("config", {}).get("Labels") or {}
    source = labels.get(SOURCE_LABEL, "")
    # An image label is upstream-controlled, and git accepts more than URLs here.
    if not source.startswith("https://"):
        raise ValueError(f"{image}:{known_tag} has no usable {SOURCE_LABEL} label: {source!r}")
    listing = subprocess.run(
        ["git", "ls-remote", "--tags", "--heads", source], capture_output=True, text=True, check=True
    )
    refs = {line.split("\t", 1)[1] for line in listing.stdout.splitlines() if "\t" in line}
    return [tag for tag in tags if template.replace("{version}", tag) in refs]


def bump_chart_version(current: str, kind: str) -> str:
    major, minor, patch = parse_version(current)
    if kind == "major":
        # Charts here start at 1.0.0 by convention, so the second branch should
        # never be reached. It stays as a guard: bumping a 0.x chart to 1.0.0
        # would be a statement about the chart's own stability, not about the
        # software it packages.
        return f"{major + 1}.0.0" if major > 0 else f"{major}.{minor + 1}.0"
    if kind == "minor":
        return f"{major}.{minor + 1}.0"
    return f"{major}.{minor}.{patch + 1}"


def change_kind(current: tuple[int, int, int], latest: tuple[int, int, int]) -> str:
    if latest[0] != current[0]:
        return "major"
    if latest[1] != current[1]:
        return "minor"
    return "patch"


def release_url(template: str, version: str) -> str:
    """Resolve the release-notes link, but only if it actually exists.

    Upstreams do not all tag the way you expect -- the one tracked here uses
    `manifest@6.19.0`, not `v6.19.0`, and skips the release entirely for some
    published image tags. A dead link in every pull request trains you to ignore
    the link, so an unresolvable one is simply omitted.
    """
    if not template:
        return ""
    url = template.replace("{version}", version)
    request = urllib.request.Request(url, method="HEAD", headers={"User-Agent": "rgielen-charts"})
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            return url if response.status == 200 else ""
    except (urllib.error.HTTPError, OSError):
        return ""


def detect(charts_dir: Path, only: str | None) -> list[dict]:
    updates = []
    for chart_yaml in sorted(charts_dir.glob("*/Chart.yaml")):
        directory = chart_yaml.parent
        if only and directory.name != only:
            continue

        chart = read_chart(chart_yaml)
        image = chart.get(ANNOTATION_IMAGE)
        if not image:
            continue

        pattern = re.compile(chart.get(ANNOTATION_PATTERN, r"^\d+\.\d+\.\d+$"))
        current_app = chart["appVersion"]
        candidates = [tag for tag in list_tags(image) if pattern.match(tag)]
        if not candidates:
            print(f"{directory.name}: no tag of {image} matched the pattern", file=sys.stderr)
            continue
        if stable_ref := chart.get(ANNOTATION_STABLE_REF):
            candidates = stable_only(candidates, stable_ref, image, current_app)
            if not candidates:
                print(f"{directory.name}: no tag of {image} has a {stable_ref}", file=sys.stderr)
                continue

        latest = max(candidates, key=parse_version)
        if parse_version(latest) <= parse_version(current_app):
            print(f"{directory.name}: {current_app} is current", file=sys.stderr)
            continue

        kind = change_kind(parse_version(current_app), parse_version(latest))
        new_chart_version = bump_chart_version(chart["version"], kind)
        releases = release_url(chart.get(ANNOTATION_RELEASES, ""), latest)
        updates.append(
            {
                "name": directory.name,
                "dir": str(directory),
                "image": image,
                "currentAppVersion": current_app,
                "appVersion": latest,
                "currentChartVersion": chart["version"],
                "chartVersion": new_chart_version,
                "bumpType": kind,
                # One branch per chart, without the version in its name. With it,
                # every upstream release arriving while a pull request was held
                # opened another one, all computing the same chart version from
                # the same main -- and only the first merged would have shipped.
                "branch": f"upstream/{directory.name}",
                "releasesUrl": releases,
            }
        )
        print(
            f"{directory.name}: {current_app} -> {latest} ({kind}), "
            f"chart {chart['version']} -> {new_chart_version}",
            file=sys.stderr,
        )
    return updates


def git(*args: str) -> str:
    return subprocess.run(["git", *args], capture_output=True, text=True, check=True).stdout


def branch_state(branch: str, base: str, directory: str, app_version: str) -> str:
    """What the nightly run should do with a chart's update branch.

    absent   there is none -- cut it
    current  it already carries this version, and the chart has not moved on
             main since it was cut -- leave it alone
    stale    it carries an older version, or main changed the chart underneath
             it (the version it computed may be published by now) -- recut it
    edited   somebody committed to it -- never overwrite that, whatever its age

    `branch` and `base` are looked up on `origin`, so the caller has to have
    fetched them. A failing git call raises: guessing here would end in either
    a duplicate pull request or a force-push over someone's commits.
    """
    ref = f"refs/remotes/origin/{branch}"
    if not git("for-each-ref", "--format=%(refname)", ref).strip():
        return "absent"

    base_ref = f"refs/remotes/origin/{base}"
    authors = set(git("log", "--format=%ae", f"{base_ref}..{ref}").split())
    if authors - {BOT_EMAIL}:
        return "edited"

    if parse_chart(git("show", f"{ref}:{directory}/Chart.yaml")).get("appVersion") != app_version:
        return "stale"
    fork = git("merge-base", base_ref, ref).strip()
    return "stale" if git("diff", "--name-only", fork, base_ref, "--", directory).strip() else "current"


def apply(chart_yaml: Path, app_version: str, chart_version: str) -> None:
    lines = chart_yaml.read_text().splitlines(keepends=True)
    out = []
    for line in lines:
        if re.match(r"^version:\s", line):
            out.append(f"version: {chart_version}\n")
        elif re.match(r"^appVersion:\s", line):
            # Quoted so a two-segment version stays a string rather than a float.
            out.append(f'appVersion: "{app_version}"\n')
        else:
            out.append(line)
    chart_yaml.write_text("".join(out))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    detect_cmd = sub.add_parser("detect", help="print pending updates as JSON")
    detect_cmd.add_argument("--charts-dir", default="charts", type=Path)
    detect_cmd.add_argument("--chart", default=None, help="limit to a single chart")

    apply_cmd = sub.add_parser("apply", help="write the version lines of one chart")
    apply_cmd.add_argument("chart_yaml", type=Path)
    apply_cmd.add_argument("app_version")
    apply_cmd.add_argument("chart_version")

    state_cmd = sub.add_parser("branch-state", help="print absent, current, stale or edited")
    state_cmd.add_argument("branch")
    state_cmd.add_argument("base")
    state_cmd.add_argument("directory")
    state_cmd.add_argument("app_version")

    args = parser.parse_args()
    if args.command == "detect":
        print(json.dumps(detect(args.charts_dir, args.chart), separators=(",", ":")))
    elif args.command == "branch-state":
        print(branch_state(args.branch, args.base, args.directory, args.app_version))
    else:
        apply(args.chart_yaml, args.app_version, args.chart_version)
    return 0


if __name__ == "__main__":
    sys.exit(main())
