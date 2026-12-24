"""Offline only. Both DNS and the PostgreSQL driver are replaced in CLI tests."""

import io
import os
import re
import sys
import unittest
from contextlib import redirect_stderr, redirect_stdout
from hashlib import sha256
from unittest.mock import MagicMock, Mock, patch

import beta_init as init
import beta_plan as plan


class PlanTests(unittest.TestCase):
    def test_baseline_and_order(self):
        sql = plan.load_plan()
        self.assertEqual(list(sql), [
            "schema.sql", "beta/plants.sql", "seeds/plant_translations.sql",
            "seeds/plant_traits.sql", "seeds/plant_trait_translations.sql",
            "seeds/plant_trait_value_translations.sql", "beta/plant_trait_values.sql",
        ])
        schema = sql["schema.sql"]
        tables = re.findall(r"CREATE TABLE (\w+)", schema)
        self.assertEqual(len(tables), 14)
        self.assertEqual(len(set(tables)), 14)
        self.assertTrue((set(plan.COUNTS) | set(plan.EMPTY)) <= set(tables))
        seen = set()
        for statement in plan.statements(schema):
            self.assertTrue(statement.startswith(("CREATE TABLE ", "CREATE INDEX ")))
            self.assertTrue(set(re.findall(r"REFERENCES (\w+)", statement)) <= seen)
            if statement.startswith("CREATE TABLE "):
                seen.add(statement.split()[2])
        self.assertEqual(len(plan.MIGRATIONS), 3)
        self.assertEqual(schema.count("CREATE INDEX idx_plant_translations_name"), 1)

    def test_migration_divergence(self):
        schema = plan.read_sql(plan.ROOT, "schema.sql")
        with self.assertRaises(plan.Refused):
            plan.check_baseline(plan.ROOT, schema.replace("idx_plant_translations_name", "other"))

    def test_only_demo_names_and_existing_assignments(self):
        sql = plan.load_plan()
        seeds = "\n".join(list(sql.values())[1:])
        self.assertNotRegex(seeds.lower(), r"sample |test_data|plant_distributions|regions|plant_images")
        self.assertNotRegex(seeds.lower(), r"\b(commit|rollback|truncate|delete|drop|alter)\b")
        self.assertIn("INSERT INTO plants (scientific_name, common_name)", seeds)
        self.assertEqual(re.findall(r"INSERT INTO (\w+)", seeds), list(plan.COUNTS))
        source = plan.read_sql(plan.ROOT, "seeds/sample_plants.sql")
        names = re.findall(r"\(\s*'([^']+)',\s*'([^']+)'", source)
        self.assertEqual(names, re.findall(r"\('([^']+)', '([^']+)'\)", sql["beta/plants.sql"]))
        source = plan.read_sql(plan.ROOT, "seeds/plant_trait_values.sql")
        triples = r"\('([^']+)', '([^']+)', '([^']+)'\)"
        self.assertCountEqual(re.findall(triples, source),
                              re.findall(triples, sql["beta/plant_trait_values.sql"]))

    def test_missing_and_out_of_order(self):
        with self.assertRaises(plan.Refused):
            plan.read_sql(plan.ROOT, "beta/absent.sql")
        items = list(plan.FILES.items())
        for bad in (items[:-1], [items[0], items[2], items[1], *items[3:]]):
            with patch.object(plan, "FILES", dict(bad)), self.assertRaises(plan.Refused):
                plan.load_plan()

    def test_malformed_seed_is_rejected_before_execution(self):
        original = plan.read_sql
        for path in plan.FILES:
            with self.subTest(path=path), patch.object(plan, "read_sql", side_effect=(
                lambda root, name: original(root, name) + ("(" if name == path else "")
            )), self.assertRaisesRegex(plan.Refused, "Unreviewed"):
                plan.load_plan()

    def test_bad_keys_or_labels_even_if_digest_is_updated(self):
        original = plan.read_sql
        for name, old, new in [
            ("seeds/plant_translations.sql", "'ar'", "'en'"),
            ("seeds/plant_trait_translations.sql", "'leaf_shape'", "'missing'"),
            ("beta/plant_trait_values.sql", "'green'", "'unknown'"),
            ("beta/plant_trait_values.sql", "'Calotropis procera'", "'unknown'"),
            ("seeds/plant_trait_value_translations.sql", "'Green'", "''"),
            ("seeds/plant_translations.sql", "'السدر'", "'Sample habitat'"),
            ("seeds/plant_translations.sql", "'السدر'", "'Sample care instructions'"),
            ("seeds/plant_translations.sql", "'السدر'", "'Sample record for testing.'"),
            ("beta/plants.sql", "INTO plants", "INTO plant_distributions"),
            ("beta/plants.sql", "'Sidr'", "'Sidr', 'extra'"),
        ]:
            changed = original(plan.ROOT, name).replace(old, new, 1)
            with (
                self.subTest(name=name, old=old),
                patch.object(plan, "read_sql", side_effect=lambda root, path:
                             changed if path == name else original(root, path)),
                patch.dict(plan.FILES, {name: sha256(changed.encode()).hexdigest()}),
                self.assertRaises(plan.Refused),
            ):
                plan.load_plan()


TARGET = {
    "LAMINA_BETA_DB_HOST": "beta.example.org",
    "LAMINA_BETA_DB_PORT": "5432",
    "LAMINA_BETA_DB_NAME": "lamina_beta",
    "LAMINA_BETA_DB_USER": "beta_setup",
}
APPROVAL = "INITIALIZE beta.example.org:5432/lamina_beta"


class SafetyTests(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.dict(os.environ, TARGET, clear=True))
        self.driver = MagicMock()
        self.enterContext(patch.dict(sys.modules, {"psycopg": self.driver}))
        self.dns = self.enterContext(patch("socket.getaddrinfo"))
        self.dns.return_value = [(None, None, None, None, ("1.1.1.1", 5432))]
        self.prompt = self.enterContext(patch("getpass.getpass", side_effect=[APPROVAL, "hidden-input"]))
        self.stdin = self.enterContext(patch("sys.stdin"))
        self.stdin.isatty.return_value = True
        self.output = io.StringIO()
        self.output.isatty = lambda: True
        self.enterContext(redirect_stdout(self.output))
        self.enterContext(redirect_stderr(self.output))

    def test_offline_modes_and_unknown_flags_never_connect(self):
        self.assertEqual(init.main([]), 0)
        self.assertEqual(init.main(["--check-target"]), 0)
        self.assertEqual(init.main(["--apply", "--yes"]), 1)
        self.prompt.assert_not_called()
        self.dns.assert_not_called()
        self.driver.connect.assert_not_called()

    def test_missing_configuration_never_uses_backend_defaults(self):
        for key in TARGET:
            env = {**TARGET, "DB_NAME": "lamina_db"}
            del env[key]
            with patch.dict(os.environ, env, clear=True):
                self.assertEqual(init.main(["--apply"]), 1)
        self.prompt.assert_not_called()
        self.driver.connect.assert_not_called()

    def test_invalid_plan_blocks_even_an_approved_target(self):
        with patch.object(init, "load_plan", side_effect=plan.Refused("Invalid plan")):
            self.assertEqual(init.main(["--apply"]), 1)
        self.prompt.assert_not_called()
        self.dns.assert_not_called()
        self.driver.connect.assert_not_called()

    def test_no_password_fallback(self):
        self.prompt.side_effect = [APPROVAL, ""]
        self.assertEqual(init.main(["--apply"]), 1)
        self.driver.connect.assert_not_called()

    def test_unsafe_targets(self):
        for field, values in {
            "HOST": ["localhost", "app.localhost", "127.0.0.1", "::1", "db.local",
                     "db1,db2", "db.example.org:5432", "/tmp", "user@db.example.org"],
            "NAME": ["lamina_db", "LAMINA_DB", "postgres", "lamina_beta ", "dbname=lamina_db"],
            "PORT": ["", "65536", "0", "5432,5433"],
            "USER": ["", "user@example.org"],
        }.items():
            for value in values:
                with self.subTest(field=field, value=value), self.assertRaises(plan.Refused):
                    init.read_target({**TARGET, "LAMINA_BETA_DB_" + field: value})
        with self.assertRaises(plan.Refused):
            init.read_target({**TARGET, "PGHOSTADDR": "127.0.0.1"})

    def test_approval_must_be_interactive_and_exact(self):
        self.stdin.isatty.return_value = False
        self.assertEqual(init.main(["--apply"]), 1)
        self.prompt.assert_not_called()
        self.stdin.isatty.return_value = True
        self.prompt.side_effect = ["INITIALIZE beta.example.org:5432/lamina_db"]
        self.assertEqual(init.main(["--apply"]), 1)
        self.dns.assert_not_called()
        self.driver.connect.assert_not_called()

    def test_mixed_dns_answers_are_rejected(self):
        self.dns.return_value.append((None, None, None, None, ("::1", 5432)))
        self.assertEqual(init.main(["--apply"]), 1)
        self.driver.connect.assert_not_called()

    def simulate(self, failure=None):
        context = self.driver.connect.return_value
        conn = context.__enter__.return_value
        checks = [True, True, *plan.COUNTS.values(), 0, 0, 0, False]
        if failure == "busy":
            checks[0] = False
        if failure == "wrong_or_nonempty":
            checks[1] = False
        if failure == "empty":
            checks[2] = 0
        if failure == "distribution":
            checks[-3] = 1
        if failure == "placeholder":
            checks[-1] = True
        files = []

        def execute(sql, *args, **kwargs):
            if "prepare" in kwargs:
                files.append(sql)
                if failure == "seed" and len(files) == 2:
                    raise RuntimeError("private diagnostics")
            elif not sql.startswith("SET LOCAL"):
                return Mock(fetchone=lambda: (checks.pop(0),))

        conn.execute.side_effect = execute
        self.assertEqual(init.main(["--apply"]), int(failure is not None))
        self.driver.connect.assert_called_once()
        self.assertEqual(context.__exit__.call_args.args[0] is None, failure is None)
        self.assertNotRegex(self.output.getvalue(), "private diagnostics|beta.example.org|hidden-input")
        return files

    def test_single_transaction_and_tls(self):
        self.assertEqual(self.simulate(), list(plan.load_plan().values()))
        kwargs = self.driver.connect.call_args.kwargs
        self.assertFalse(kwargs["autocommit"])
        self.assertEqual(kwargs["hostaddr"], "1.1.1.1")
        self.assertEqual(kwargs["sslmode"], "verify-full")
        self.assertIn("current_database()", init.PREFLIGHT)
        self.assertIn("pg_class", init.PREFLIGHT)

    def test_busy(self):
        self.assertEqual(self.simulate("busy"), [])

    def test_identity_or_freshness_mismatch(self):
        self.assertEqual(self.simulate("wrong_or_nonempty"), [])

    def test_first_error_stops_and_propagates_to_transaction(self):
        self.assertEqual(len(self.simulate("seed")), 2)

    def test_missing_plant_aborts(self):
        self.simulate("empty")

    def test_distribution_aborts(self):
        self.simulate("distribution")

    def test_unexpected_content_aborts(self):
        self.simulate("placeholder")
