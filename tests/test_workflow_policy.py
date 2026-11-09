#!/usr/bin/env python3
"""Adversarial CLI contracts for the real workflow guard.

Run with: python3 tests/test_workflow_policy.py -v
BREAKWATER_POLICY_GUARD may point to a scratch copy for mutation verification.
No workflow runner, parser, or policy implementation is mocked.
"""

import copy
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import yaml

GUARD = Path(
    os.environ.get(
        "BREAKWATER_POLICY_GUARD",
        str(Path(__file__).resolve().parents[1] / "tools/workflow_check.py"),
    )
)


def workflow(forge="github"):
    """Return an independently valid workflow, including both timeout edges."""
    github = forge == "github"
    return {
        "on": {
            "push": {"branches": ["main"] if github else ["main", "release/1.2"]},
            **(
                {"pull_request": None}
                if github
                else {"schedule": [{"cron": "0 0 * * *"}]}
            ),
            "workflow_dispatch": None,
        },
        "concurrency": {
            "group": f"${{{{ {forge}.workflow }}}}-${{{{ {forge}.ref }}}}",
            "cancel-in-progress": (
                "${{ github.event_name == 'pull_request' }}"
                if github
                else "${{ gitea.event_name == 'push' && gitea.ref != 'refs/heads/main' }}"
            ),
        },
        "jobs": {
            "light": {
                "runs-on": "ubuntu-24.04" if github else "ci-build",
                "timeout-minutes": 10 if github else 179,
                "steps": [{"run": "true"}],
            }
        },
    }


class WorkflowPolicyCliTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="workflow-policy-")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.write(workflow())

    def write(self, data, forge="github", name="ci.yml"):
        path = self.root / f".{forge}/workflows" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(yaml.safe_dump(data, sort_keys=False))
        return path

    def invoke(self):
        return subprocess.run(
            [sys.executable, str(GUARD), "--root", str(self.root)],
            capture_output=True,
            text=True,
            check=False,
        )

    def rejected(self, fragment, path=".github/workflows/ci.yml"):
        result = self.invoke()
        # An exception traceback, silent failure, wrong file, or success message
        # must not satisfy the rejection contract.
        self.assertEqual(
            (
                result.returncode,
                fragment in result.stderr,
                path in result.stderr,
                result.stdout,
                "Traceback" in result.stderr,
            ),
            (1, True, True, "", False),
            result.stdout + result.stderr,
        )

    def accepted(self, count):
        result = self.invoke()
        self.assertEqual(
            (result.returncode, result.stdout, result.stderr),
            (0, f"workflow: {count} workflow(s) satisfy policy\n", ""),
        )

    def test_safe_github_timeout_edges_and_yaml_extension(self):
        for suffix in ("yml", "yaml"):
            for timeout in (1, 10):
                with self.subTest(suffix=suffix, timeout=timeout):
                    for path in (self.root / ".github/workflows").iterdir():
                        path.unlink()
                    data = workflow()
                    data["jobs"]["light"]["timeout-minutes"] = timeout
                    self.write(data, name=f"ci.{suffix}")
                    self.accepted(1)

    def test_safe_gitea_runners_and_timeout_edges(self):
        for runner in ("ci-kind", "ci-build", "ci-light"):
            for timeout in (1, 179):
                with self.subTest(runner=runner, timeout=timeout):
                    data = workflow("gitea")
                    data["jobs"]["light"].update(
                        {"runs-on": runner, "timeout-minutes": timeout}
                    )
                    self.write(data, "gitea")
                    self.accepted(2)

    def test_duplicate_keys_in_otherwise_valid_workflow(self):
        original = yaml.safe_dump(workflow(), sort_keys=False)
        for text in (
            original + "concurrency: {}\n",
            original.replace(
                "    timeout-minutes: 10",
                "    timeout-minutes: 179\n    timeout-minutes: 10",
            ),
            original.replace("    branches:", "    branches: [feature]\n    branches:"),
        ):
            with self.subTest(text=text):
                self.write(workflow()).write_text(text)
                self.rejected("invalid or duplicate mapping key")

    def test_malformed_documents_fail_with_diagnostic(self):
        for text, diagnostic in (
            ("jobs: [", "expected the node content"),
            ("- workflow\n", "workflow must be a mapping"),
            ("", "workflow must be a mapping"),
            ("null\n", "workflow must be a mapping"),
            ("jobs:\n  ? [a, b]\n  : value\n", "invalid or duplicate mapping key"),
        ):
            with self.subTest(text=text):
                self.write(workflow()).write_text(text)
                self.rejected(diagnostic)

    def test_missing_concurrency(self):
        data = workflow()
        del data["concurrency"]
        self.write(data)
        self.rejected("concurrency group is required")

    def test_concurrency_must_be_mapping(self):
        for value in (None, "shared", [], ["shared"]):
            with self.subTest(value=value):
                data = workflow()
                data["concurrency"] = value
                self.write(data)
                self.rejected("concurrency must be a mapping")

    def test_group_must_be_present_and_nonblank(self):
        for group in (None, "", " \t", [], {}):
            with self.subTest(group=group):
                data = workflow()
                data["concurrency"]["group"] = group
                self.write(data)
                # BaseLoader preserves a YAML null scalar as the string "null";
                # that nonblank group must still fail the isolation check.
                diagnostic = (
                    "concurrency group must isolate workflow and ref"
                    if group is None
                    else "concurrency group is required"
                )
                self.rejected(diagnostic)

    def test_group_must_isolate_both_workflow_and_ref_for_each_forge(self):
        for forge in ("github", "gitea"):
            for group in (
                "shared",
                f"${{{{ {forge}.workflow }}}}",
                f"${{{{ {forge}.ref }}}}",
                "${{ other.workflow }}-${{ other.ref }}",
            ):
                with self.subTest(forge=forge, group=group):
                    data = workflow(forge)
                    data["concurrency"]["group"] = group
                    self.write(data, forge)
                    self.rejected(
                        "concurrency group must isolate workflow and ref",
                        f".{forge}/workflows/ci.yml",
                    )

    def test_cancellation_preserves_main_and_manual_for_each_forge(self):
        for forge in ("github", "gitea"):
            for value in (
                None,
                True,
                False,
                "${{ github.ref != 'refs/heads/main' }}",
                "${{ gitea.ref != 'refs/heads/main' }}",
            ):
                with self.subTest(forge=forge, value=value):
                    data = workflow(forge)
                    data["concurrency"]["cancel-in-progress"] = value
                    self.write(data, forge)
                    self.rejected(
                        "cancel-in-progress must be", f".{forge}/workflows/ci.yml"
                    )

    def test_events_must_explicitly_map_triggers(self):
        for value in (None, "", "pull_request", ["pull_request"], {}):
            with self.subTest(value=value):
                data = workflow()
                data["on"] = value
                self.write(data)
                self.rejected("on must explicitly map allowed triggers")

    def test_unsupported_triggers_for_each_forge(self):
        for forge, trigger in (
            ("github", "schedule"),
            ("github", "pull_request_target"),
            ("gitea", "pull_request"),
        ):
            with self.subTest(forge=forge, trigger=trigger):
                data = workflow(forge)
                data["on"][trigger] = None
                self.write(data, forge)
                self.rejected("unsupported trigger", f".{forge}/workflows/ci.yml")

    def test_github_cannot_omit_pull_request(self):
        data = workflow()
        del data["on"]["pull_request"]
        self.write(data)
        self.rejected("GitHub light check must run on pull_request")

    def test_push_requires_nonempty_literal_branches(self):
        for branches in (
            None,
            [],
            "main",
            [""],
            ["  "],
            [None],
            ["*"],
            ["release?"],
            ["release+"],
            ["!main"],
            ["branch[12]"],
            ["branch\\name"],
        ):
            with self.subTest(branches=branches):
                data = workflow("gitea")
                data["on"]["push"] = {"branches": branches}
                self.write(data, "gitea")
                self.rejected(
                    "push requires named branches without globs",
                    ".gitea/workflows/ci.yml",
                )

    def test_implicit_push_is_rejected(self):
        for value in (None, {}, "main", ["main"]):
            with self.subTest(value=value):
                data = workflow()
                data["on"]["push"] = value
                self.write(data)
                self.rejected("push requires named branches without globs")

    def test_github_push_is_exactly_main(self):
        for branches in (["feature"], ["main", "feature"], ["main", "main"]):
            with self.subTest(branches=branches):
                data = workflow()
                data["on"]["push"]["branches"] = branches
                self.write(data)
                self.rejected("GitHub push branches must be exactly [main]")

    def test_tag_and_negative_branch_filters_forbidden_for_each_forge(self):
        for forge in ("github", "gitea"):
            for key in ("tags", "tags-ignore", "branches-ignore"):
                with self.subTest(forge=forge, key=key):
                    data = workflow(forge)
                    data["on"]["push"][key] = ["v1"]
                    self.write(data, forge)
                    self.rejected(
                        "push tags and negative branch filters are forbidden",
                        f".{forge}/workflows/ci.yml",
                    )

    def test_jobs_must_be_nonempty_mapping(self):
        for jobs in (None, {}, [], "light"):
            with self.subTest(jobs=jobs):
                data = workflow()
                data["jobs"] = jobs
                self.write(data)
                self.rejected("jobs must be a nonempty mapping")

    def test_github_rejects_second_otherwise_valid_job(self):
        data = workflow()
        data["jobs"]["heavy"] = copy.deepcopy(data["jobs"]["light"])
        self.write(data)
        self.rejected("GitHub must keep exactly one light job")

    def test_job_must_be_mapping(self):
        for job in (None, [], "steps"):
            with self.subTest(job=job):
                data = workflow()
                data["jobs"]["light"] = job
                self.write(data)
                self.rejected("job light must be a mapping")

    def test_timeouts_reject_missing_zero_out_of_range_and_nonintegers(self):
        for forge, maximum in (("github", 10), ("gitea", 179)):
            for value in (
                None,
                0,
                -1,
                maximum + 1,
                1.5,
                True,
                "1e1",
                "${{ inputs.timeout }}",
            ):
                with self.subTest(forge=forge, value=value):
                    data = workflow(forge)
                    data["jobs"]["light"]["timeout-minutes"] = value
                    self.write(data, forge)
                    self.rejected(
                        f"job light: timeout must be 1..{maximum} minutes",
                        f".{forge}/workflows/ci.yml",
                    )
            with self.subTest(forge=forge, missing=True):
                data = workflow(forge)
                del data["jobs"]["light"]["timeout-minutes"]
                self.write(data, forge)
                self.rejected(
                    f"job light: timeout must be 1..{maximum} minutes",
                    f".{forge}/workflows/ci.yml",
                )

    def test_gitea_rejects_foreign_unknown_or_structured_runner(self):
        for runner in (
            None,
            "ubuntu-latest",
            "ci-unknown",
            ["ci-build"],
            {"group": "ci-build"},
        ):
            with self.subTest(runner=runner):
                data = workflow("gitea")
                data["jobs"]["light"]["runs-on"] = runner
                self.write(data, "gitea")
                self.rejected(
                    "job light: unsupported runner", ".gitea/workflows/ci.yml"
                )

    def test_job_scope_concurrency_is_forbidden_for_each_forge(self):
        for forge in ("github", "gitea"):
            with self.subTest(forge=forge):
                data = workflow(forge)
                data["jobs"]["light"]["concurrency"] = copy.deepcopy(
                    data["concurrency"]
                )
                self.write(data, forge)
                self.rejected(
                    "job light: keep concurrency at workflow scope",
                    f".{forge}/workflows/ci.yml",
                )

    def test_missing_workflows_fail_closed(self):
        (self.root / ".github/workflows/ci.yml").unlink()
        self.rejected(
            "GitHub must contain exactly one light workflow", path="workflow:"
        )

    def test_extra_valid_workflow_is_rejected(self):
        self.write(workflow(), name="extra.yaml")
        self.rejected(
            "GitHub must contain exactly one light workflow", path="workflow:"
        )


if __name__ == "__main__":
    unittest.main()
