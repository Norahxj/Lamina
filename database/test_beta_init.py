"""Offline only. Both DNS and the PostgreSQL driver are replaced in CLI tests."""

import io
import json
import os
import re
import socket
import sys
import unittest
from contextlib import redirect_stderr, redirect_stdout
from hashlib import sha256
from pathlib import Path
from unittest.mock import MagicMock, Mock, patch

import beta_init as init
import beta_plan as plan


class PlanTests(unittest.TestCase):
    def test_optional_certifi_pin_matches_initializer(self):
        requirements = (plan.ROOT / "requirements-certifi.txt").read_text(encoding="utf-8")
        self.assertIn(f"certifi=={init.CERTIFI_VERSION} ", requirements)
        self.assertRegex(requirements, r"--hash=sha256:[0-9a-f]{64}\s*$")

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

    def test_photo_rows_match_plants_and_files(self):
        sql = plan.read_sql(plan.ROOT, "beta/plant_images.sql")
        rows = re.findall(r"\('([^']+)', '/photos/([^']+)', '\w+',\s*'([^']+)'\)", sql)
        plants = re.findall(r"\('([^']+)', '[^']+'\)", plan.read_sql(plan.ROOT, "beta/plants.sql"))
        self.assertCountEqual([name for name, _, _ in rows], plants)
        photos = plan.ROOT.parent / "frontend/web/photos"
        catalog = json.loads((plan.ROOT / "catalog/plants.json").read_text(encoding="utf-8"))
        files = {Path(plant["image"]["image_url"]).name for plant in catalog["plants"]}
        self.assertEqual(files, {p.name for p in photos.glob("*.webp")})
        self.assertEqual(files, {p.name for p in photos.glob("small/*.webp")})
        self.assertLessEqual({file for _, file, _ in rows}, files)
        for _, _, credit in rows:
            self.assertRegex(credit, r"^Photo: © .+, CC BY(-SA)? 4\.0 \(https://.+ via iNaturalist")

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
        self.distribution = self.enterContext(patch.object(init, "distribution"))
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

    def assert_dns_refused(self, *addresses, error=None):
        self.dns.reset_mock()
        self.dns.return_value = [(None, None, None, None, (addr, 5432)) for addr in addresses]
        self.dns.side_effect = error
        self.prompt.reset_mock()
        self.prompt.side_effect = [APPROVAL]
        start = self.output.tell()
        stderr = io.StringIO()
        stderr.isatty = lambda: True
        with redirect_stderr(stderr):
            self.assertEqual(init.main(["--apply"]), 1)

        self.dns.assert_called_once_with(
            TARGET["LAMINA_BETA_DB_HOST"], 5432, type=socket.SOCK_STREAM
        )
        self.prompt.assert_called_once_with(
            "Type INITIALIZE host:port/database for the approved target: "
        )
        self.driver.connect.assert_not_called()
        stdout = self.output.getvalue()[start:]
        self.assertNotIn("DNS", stdout)
        self.assertNotIn("public unicast", stdout)
        message = stderr.getvalue()
        canonical = [str(init.ip_address(addr)) for addr in addresses]
        for value in (
            *addresses, *canonical, TARGET["LAMINA_BETA_DB_HOST"], TARGET["LAMINA_BETA_DB_USER"],
            "hidden-input", "private diagnostics", "Traceback",
        ):
            self.assertNotIn(value, stdout + message)
        return message

    def test_valid_dns_answers_preserve_first_address(self):
        target = init.read_target(TARGET)
        v4, v6 = "1.1.1.1", "2606:4700:4700::1111"
        for addresses in ((v4,), (v6,), (v6, v4), (v4, v6)):
            with self.subTest(addresses=addresses):
                self.dns.reset_mock()
                self.dns.return_value = [(None, None, None, None, (a, 5432)) for a in addresses]
                self.assertEqual(init.public_address(target), addresses[0])
                self.dns.assert_called_once_with(target.host, target.port, type=socket.SOCK_STREAM)
        self.assertEqual(self.output.getvalue(), "")

    def test_empty_dns_answers_are_distinct(self):
        self.assertEqual(
            self.assert_dns_refused(),
            "Target must resolve exclusively to public unicast addresses. DNS returned no addresses.\n",
        )

    def test_mixed_dns_answers_are_rejected(self):
        message = self.assert_dns_refused("1.1.1.1", "::1")
        self.assertIn("IPv4 total=1 rejected=0 | IPv6 total=1 rejected=1", message)
        self.assertIn("IPv6_loopback=1", message)

    def test_mixed_ipv4_counts_include_each_rejected_record(self):
        self.assertEqual(
            self.assert_dns_refused("1.1.1.1", "10.0.0.9", "10.0.0.9"),
            "Target must resolve exclusively to public unicast addresses. "
            "IPv4 total=3 rejected=2 | IPv4_non_global=2 | IPv4_private=2 | "
            "IPv6 total=0 rejected=0\n",
        )

    def test_rejections_are_counted_separately_by_family(self):
        message = self.assert_dns_refused("224.0.0.1", "1.1.1.1", "fe80::1234")
        self.assertIn("IPv4 total=2 rejected=1", message)
        self.assertIn("IPv4_multicast=1", message)
        self.assertIn("IPv6 total=1 rejected=1", message)
        self.assertIn("IPv6_link_local=1", message)
        self.assertNotIn("IPv4_link_local", message)
        self.assertNotIn("IPv6_multicast", message)

    def test_dns_rejection_categories(self):
        for addr, label in (
            ("127.0.0.1", "IPv4_loopback"),
            ("169.254.0.1", "IPv4_link_local"),
            ("fe80::1234", "IPv6_link_local"),
            ("224.0.0.1", "IPv4_multicast"),
            ("240.0.0.1", "IPv4_reserved"),
            ("0.0.0.0", "IPv4_unspecified"),
            ("::ffff:10.0.0.9", "IPv6_ipv4_mapped"),
        ):
            with self.subTest(category=label):
                self.assertIn(f"{label}=1", self.assert_dns_refused(addr))

    def test_dns_resolver_error_stays_generic(self):
        error = socket.gaierror("private diagnostics " + TARGET["LAMINA_BETA_DB_HOST"])
        self.assertEqual(
            self.assert_dns_refused(error=error),
            "Initialization stopped. Verify target state before retrying.\n",
        )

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
        self.assertEqual(kwargs["sslrootcert"], "system")
        self.assertEqual(kwargs["gssencmode"], "disable")
        self.assertNotIn("sslcertmode", kwargs)
        self.assertNotIn("ssl_min_protocol_version", kwargs)
        self.distribution.assert_not_called()
        self.assertIn("current_database()", init.PREFLIGHT)
        self.assertIn("pg_class", init.PREFLIGHT)

    def test_explicit_system_needs_no_certifi(self):
        os.environ["LAMINA_BETA_DB_CA"] = "system"
        self.simulate()
        self.assertEqual(self.driver.connect.call_args.kwargs["sslrootcert"], "system")
        self.distribution.assert_not_called()

    def use_certifi(self):
        # Use a known local file as a stand-in for the PEM without writing a fixture.
        os.environ["LAMINA_BETA_DB_CA"] = "certifi"
        bundle = Path(__file__).resolve()
        package = self.distribution.return_value
        package.version = init.CERTIFI_VERSION
        package.locate_file.return_value = bundle
        self.enterContext(patch.object(sys, "prefix", str(bundle.parent)))
        digest = sha256(bundle.read_bytes()).hexdigest()
        self.enterContext(patch.object(init, "CERTIFI_PEM_SHA256", digest))
        return bundle

    def assert_ca_refused(self, message):
        start = self.output.tell()
        self.assertEqual(init.main(["--apply"]), 1)
        self.assertIn(message, self.output.getvalue()[start:])
        self.assertNotRegex(self.output.getvalue(), "private-path|hidden-input|beta.example.org")
        self.prompt.assert_not_called()
        self.dns.assert_not_called()
        self.driver.connect.assert_not_called()

    def test_invalid_ca_sources_refused_before_prompt(self):
        for source in ("", "auto", "CERTIFI", "system ", "disable", "/private-path/ca.pem"):
            with self.subTest(source=source):
                os.environ["LAMINA_BETA_DB_CA"] = source
                self.assert_ca_refused("Unsupported CA trust source")
        self.distribution.assert_not_called()

    def test_certifi_check_target_is_offline(self):
        self.use_certifi()
        self.assertEqual(init.main(["--check-target"]), 0)
        self.distribution.assert_called_once_with("certifi")
        self.distribution.return_value.locate_file.assert_called_once_with("certifi/cacert.pem")
        self.prompt.assert_not_called()
        self.dns.assert_not_called()
        self.driver.connect.assert_not_called()

    def test_certifi_rejects_libpq_override(self):
        self.use_certifi()
        os.environ["PGSSLROOTCERT"] = "/private-path/ca.pem"
        self.assert_ca_refused("Use a clean shell without PG* variables.")

    def test_certifi_connection_preserves_verification_and_plan(self):
        bundle = self.use_certifi()
        self.assertEqual(self.simulate(), list(plan.load_plan().values()))
        kwargs = self.driver.connect.call_args.kwargs
        self.assertEqual(kwargs["host"], TARGET["LAMINA_BETA_DB_HOST"])
        self.assertEqual(kwargs["hostaddr"], "1.1.1.1")
        self.assertEqual(kwargs["sslmode"], "verify-full")
        self.assertEqual(kwargs["sslrootcert"], str(bundle))
        self.assertEqual(kwargs["ssl_min_protocol_version"], "TLSv1.2")
        self.assertEqual(kwargs["sslcertmode"], "disable")
        self.assertEqual(kwargs["gssencmode"], "disable")
        self.assertFalse(kwargs["autocommit"])
        self.assertNotIn(str(bundle), self.output.getvalue())

    def test_certifi_seed_failure_aborts_transaction(self):
        self.use_certifi()
        self.assertEqual(self.simulate("seed"), list(plan.load_plan().values())[:2])

    def test_missing_certifi_has_no_fallback(self):
        os.environ["LAMINA_BETA_DB_CA"] = "certifi"
        self.distribution.side_effect = init.PackageNotFoundError("private-path")
        self.assertEqual(init.main(["--check-target"]), 1)
        self.assert_ca_refused("Reviewed Certifi dependency is missing")

    def test_unreviewed_certifi_version(self):
        self.use_certifi()
        self.distribution.return_value.version = "0.0.0"
        self.assert_ca_refused("Unreviewed Certifi version")

    def test_missing_or_unreadable_certifi_file(self):
        bundle = self.use_certifi()
        with patch.object(Path, "read_bytes", side_effect=PermissionError("private-path")):
            self.assert_ca_refused("CA bundle verification failed")
        self.distribution.return_value.locate_file.return_value = bundle / "private-path"
        self.assert_ca_refused("CA bundle verification failed")

    def test_redirected_certifi_file(self):
        self.use_certifi()
        with patch.object(Path, "is_symlink", return_value=True):
            self.assert_ca_refused("Redirected CA bundle refused")

    def test_certifi_outside_environment(self):
        bundle = self.use_certifi()
        with patch.object(sys, "prefix", str(bundle.parent / "private-path")):
            self.assert_ca_refused("Unexpected CA bundle location")

    def test_changed_certifi_digest(self):
        self.use_certifi()
        with patch.object(Path, "read_bytes", return_value=b"modified"):
            self.assert_ca_refused("CA bundle integrity check failed")

    def test_certifi_rechecked_after_approval(self):
        bundle = self.use_certifi()
        with patch.object(Path, "read_bytes", side_effect=[bundle.read_bytes(), b"modified"]):
            self.assertEqual(init.main(["--apply"]), 1)
        self.assertEqual(self.prompt.call_count, 2)
        self.assertIn("CA bundle integrity check failed", self.output.getvalue())
        self.driver.connect.assert_not_called()

    def test_certifi_connection_error_never_retries_or_exposes_details(self):
        bundle = self.use_certifi()
        self.driver.connect.side_effect = RuntimeError(f"private-path {bundle} hidden-input")
        self.assertEqual(init.main(["--apply"]), 1)
        self.driver.connect.assert_called_once()
        self.assertEqual(self.driver.connect.call_args.kwargs["sslrootcert"], str(bundle))
        self.assertNotRegex(self.output.getvalue(), "private-path|hidden-input|beta.example.org")
        self.assertNotIn(str(bundle), self.output.getvalue())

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
