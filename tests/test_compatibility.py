"""Structural tests for the U2 workflow-compatibility contract."""

from __future__ import annotations

import copy
import importlib.util
import json
import shutil
import tempfile
import unittest
from datetime import timedelta
from importlib.machinery import SourceFileLoader
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def load_script(name, path):
    loader = SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    if spec is None or spec.loader is None:
        raise RuntimeError("could not load " + str(path))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


SYNC = load_script("test_sync_references", ROOT / "scripts" / "sync-references")
CHECK = load_script("test_check_compatibility", ROOT / "scripts" / "check-compatibility")


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


class ReferenceContractTests(unittest.TestCase):
    def test_repository_references_are_canonical_and_in_sync(self):
        self.assertEqual([], SYNC.layout_errors(ROOT))
        self.assertEqual(16, len(SYNC.REFERENCE_DESTINATIONS))
        for destination, source in SYNC.expected_destinations(ROOT).items():
            self.assertEqual(source.read_bytes(), destination.read_bytes(), str(destination))
        self.assertEqual(0, SYNC.sync(ROOT))

    def test_sync_is_deterministic_and_repairs_generated_drift(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            for name in SYNC.REFERENCE_DESTINATIONS:
                source = root / "shared" / "references" / name
                source.parent.mkdir(parents=True, exist_ok=True)
                source.write_bytes(("canonical:" + name + "\n").encode("utf-8"))
            for skill in {skill for skills in SYNC.REFERENCE_DESTINATIONS.values() for skill in skills}:
                skill_dir = root / skill
                (skill_dir / "references").mkdir(parents=True, exist_ok=True)
                (skill_dir / "SKILL.md").write_text("# fixture\n", encoding="utf-8")

            expected_count = len(SYNC.expected_destinations(root))
            self.assertEqual(expected_count, SYNC.sync(root))
            self.assertEqual(0, SYNC.sync(root))

            destination, source = next(iter(SYNC.expected_destinations(root).items()))
            destination.write_bytes(b"drift\n")
            self.assertTrue(any("generated reference drift" in error for error in SYNC.layout_errors(root)))
            self.assertEqual(1, SYNC.sync(root))
            self.assertEqual(source.read_bytes(), destination.read_bytes())

            destination.unlink()
            self.assertTrue(any("missing generated reference" in error for error in SYNC.layout_errors(root)))
            self.assertEqual(1, SYNC.sync(root))
            self.assertEqual([], SYNC.layout_errors(root))

            source.unlink()
            self.assertTrue(any("missing canonical reference" in error for error in SYNC.layout_errors(root)))

    def test_foreign_skill_reference_paths_are_not_local_dependencies(self):
        with tempfile.TemporaryDirectory() as temporary:
            skill_dir = Path(temporary) / "mega-build"
            (skill_dir / "references").mkdir(parents=True)
            (skill_dir / "SKILL.md").write_text(
                "Read `references/roles.md` and `./references/preflight.md`.\n"
                "references/worktree.md starts a line.\n"
                "Workers follow `model-routing/references/exec-workers.md`, "
                "`~/.codex/skills/model-routing/references/routing.md` and "
                "`../other/references/sibling.md`.\n",
                encoding="utf-8",
            )
            self.assertEqual(
                ["preflight.md", "roles.md", "worktree.md"], SYNC.referenced_names(skill_dir)
            )

    def test_own_skill_prefixed_reference_paths_are_local_dependencies(self):
        with tempfile.TemporaryDirectory() as temporary:
            skill_dir = Path(temporary) / "mega-build"
            (skill_dir / "references").mkdir(parents=True)
            (skill_dir / "SKILL.md").write_text(
                "See `mega-build/references/finalize.md` and "
                "`~/.claude/skills/mega-build/references/roles.md`, but not "
                "`mega-auto/references/setup.md`.\n",
                encoding="utf-8",
            )
            self.assertEqual(["finalize.md", "roles.md"], SYNC.referenced_names(skill_dir))

    def test_unresolved_references_are_reported_per_file(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            shutil.copytree(ROOT / "shared", root / "shared")
            for skill in ("mega-auto", "mega-build", "mega-mind", "mega-plan", "mega-review"):
                shutil.copytree(ROOT / skill, root / skill)
            target = root / "mega-plan" / "SKILL.md"
            target.write_text(
                target.read_text(encoding="utf-8")
                + "\nRead `references/absent-one.md` and `references/absent-two.md`.\n",
                encoding="utf-8",
            )
            errors = [e for e in SYNC.layout_errors(root) if e.startswith("unresolved local reference")]
            self.assertEqual(
                [
                    "unresolved local reference: mega-plan/SKILL.md -> references/absent-one.md",
                    "unresolved local reference: mega-plan/SKILL.md -> references/absent-two.md",
                ],
                errors,
            )

    def test_unregistered_generated_reference_is_reported(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            for name in SYNC.REFERENCE_DESTINATIONS:
                source = root / "shared" / "references" / name
                source.parent.mkdir(parents=True, exist_ok=True)
                source.write_text("canonical\n", encoding="utf-8")
            for skill in {skill for skills in SYNC.REFERENCE_DESTINATIONS.values() for skill in skills}:
                skill_dir = root / skill
                (skill_dir / "references").mkdir(parents=True, exist_ok=True)
                (skill_dir / "SKILL.md").write_text("# fixture\n", encoding="utf-8")
            SYNC.sync(root)
            extra = root / "mega-auto" / "references" / "not-registered.md"
            extra.write_text("extra\n", encoding="utf-8")
            errors = SYNC.layout_errors(root)
            self.assertTrue(any("unregistered generated reference" in error for error in errors))

    def test_every_entrypoint_declares_one_orchestration_owner(self):
        for skill in ("mega-plan", "mega-build", "mega-review", "mega-auto", "mega-mind"):
            entrypoint = (ROOT / skill / "SKILL.md").read_text(encoding="utf-8")
            self.assertEqual(1, entrypoint.count("## Orchestration owner"), skill)
            self.assertIn("references/orchestration-owner.md", entrypoint, skill)

        owner = (ROOT / "shared" / "references" / "orchestration-owner.md").read_text(encoding="utf-8")
        self.assertIn("Prism alone resolves role bindings", owner)
        self.assertIn("Never launch a controller", owner)
        self.assertIn("typed assignment request", owner)

    def test_caller_owned_manifest_is_fail_closed(self):
        manifest = read_json(ROOT / "compatibility" / "manifest.json")
        orchestration = manifest["orchestration"]
        self.assertEqual(["standalone", "caller_owned"], orchestration["modes"])
        self.assertEqual("prism", orchestration["caller_owned_owner"])
        self.assertEqual("capability_unavailable", orchestration["mega_mind_caller_owned"])

        mega_mind = (ROOT / "mega-mind" / "SKILL.md").read_text(encoding="utf-8")
        self.assertIn("capability_unavailable", mega_mind)


class CacheContractTests(unittest.TestCase):
    def setUp(self):
        self.manifest = read_json(ROOT / "compatibility" / "manifest.json")
        self.cache = read_json(ROOT / "tests" / "fixtures" / "preflight-cache.json")
        self.manifest_fingerprint = CHECK.sha256_bytes((ROOT / "compatibility" / "manifest.json").read_bytes())
        self.probe = CHECK.parse_probe_time(self.cache["probe_time"])
        self.assertIsNotNone(self.probe)
        self.now = self.probe + timedelta(days=1)

    def reasons(self, cache=None, **kwargs):
        options = {
            "expected_hostname": self.cache["hostname"],
            "expected_arch": self.cache["arch"],
            "requested_capabilities": ["ce.plan"],
            "requested_providers": ["claude"],
            "now": self.now,
        }
        options.update(kwargs)
        manifest_fingerprint = options.pop("manifest_fingerprint", self.manifest_fingerprint)
        return CHECK.cache_reasons(
            cache or self.cache,
            self.manifest,
            manifest_fingerprint,
            **options
        )

    def test_fresh_selected_evidence_is_valid(self):
        self.assertEqual([], self.reasons())

    def test_manifest_and_dependency_drift_invalidate_cache(self):
        reasons = self.reasons(manifest_fingerprint="sha256:changed")
        self.assertIn("cache:manifest_fingerprint", reasons)
        reasons = self.reasons(observed_dependencies={"compound-engineering": "3.24.0", "gstack": "1.69.0.0"})
        self.assertIn("cache:dependency_revision", reasons)
        self.assertIn("cache:dependency_fingerprint", reasons)

    def test_dependency_version_status_distinguishes_above_tested(self):
        requirement = self.manifest["dependencies"]["compound-engineering"]
        self.assertEqual("certified", CHECK.dependency_status("3.23.4", requirement))
        self.assertEqual("above-tested", CHECK.dependency_status("3.24.0", requirement))
        self.assertEqual("below-minimum", CHECK.dependency_status("3.0.0", requirement))

    def test_selected_capability_missing_or_stale_invalidates(self):
        cache = copy.deepcopy(self.cache)
        del cache["capabilities"]["ce.plan"]
        self.assertIn("capability:ce.plan:missing", self.reasons(cache))

        cache = copy.deepcopy(self.cache)
        cache["capabilities"]["ce.plan"]["probe_time"] = "2026-08-01T00:00:00Z"
        self.assertIn("capability:ce.plan:probe_time", self.reasons(cache))

    def test_unselected_capabilities_and_providers_are_not_probed(self):
        cache = copy.deepcopy(self.cache)
        del cache["capabilities"]["browser.headless"]
        cache["providers"]["unused"] = {"state": "not-a-state"}
        reasons = self.reasons(cache)
        self.assertFalse(any("browser.headless" in reason for reason in reasons))
        self.assertFalse(any("unused" in reason for reason in reasons))

        reasons = self.reasons(requested_providers=["unused"])
        self.assertIn("provider:unused:missing", reasons)

    def test_provider_fingerprint_and_schema_are_checked_when_selected(self):
        cache = copy.deepcopy(self.cache)
        reasons = self.reasons(cache, provider_fingerprints={"claude": "sha256:changed"})
        self.assertIn("provider:claude:fingerprint", reasons)

        cache["schema"] = "mega-skills.preflight-cache/v1"
        self.assertIn("cache:schema", self.reasons(cache))

    def test_demand_driven_provider_selection(self):
        self.assertEqual(["codex"], CHECK.selected_probe_keys(["codex"], ["codex", "claude"]))
        self.assertEqual([], CHECK.selected_probe_keys([], ["codex", "claude"]))
        self.assertEqual([], CHECK.selected_probe_keys(["unknown"], ["codex", "claude"]))

    def test_cache_fixture_and_protocol_fixtures_pass(self):
        self.assertEqual([], CHECK.validate_manifest(ROOT / "compatibility" / "manifest.json"))
        self.assertEqual([], CHECK.validate_protocol_files(ROOT))
        self.assertEqual([], CHECK.check_cache_fixture(ROOT))


if __name__ == "__main__":
    unittest.main()
