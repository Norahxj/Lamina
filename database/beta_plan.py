"""Offline checks for the reviewed beta snapshot. No database client needed."""

import re
from hashlib import sha256
from pathlib import Path

ROOT = Path(__file__).resolve().parent

# Execution order and content allowlist. Hash UTF-8 after universal newline
# conversion so Windows and Linux check the same SQL. Never glob seed files.
FILES = {
    "schema.sql": "f8775e3ceb8d0e5ae38c8c2720702f74db6dccca3dc8c6b30011ceb9c9efbda8",
    "beta/plants.sql": "7b41afee737b997dd71d9b66292d913ec814b4abe6bde2d14047ceb12c83159e",
    "seeds/plant_translations.sql": "dc9fb517546ba32d0b1854e8af4eae336030ba83a575a849b733217065b4e906",
    "seeds/plant_traits.sql": "06a2faf63491045ef8c4de5776ddb9ac064d434c7599bf1acfbd2b070ddd709c",
    "seeds/plant_trait_translations.sql": "94ae0aad423bdb5ee16500d9bc40ba3fc6a123cb60bbaccd66f8cd627464f74a",
    "seeds/plant_trait_value_translations.sql": "c35d215cb1f370f7147964cf20ef2753191426049d4c9a309075a759c113015b",
    "beta/plant_trait_values.sql": "63d2031de746dc1e3b759fb7cf7be5ca41ed846b901a76cdf972a392db8e71b1",
}
MIGRATIONS = {
    "001_create_plant_translations.sql",
    "002_create_plant_trait_translations.sql",
    "003_create_plant_trait_value_translations.sql",
}
COUNTS = {
    "plants": 3,
    "plant_translations": 6,
    "plant_traits": 6,
    "plant_trait_translations": 12,
    "plant_trait_value_translations": 14,
    "plant_trait_values": 12,
}
EMPTY = ("regions", "plant_distributions", "plant_images")


class Refused(Exception):
    """Only messages safe for the operator. Never include supplied settings."""


def read_sql(root, name):
    path = root / name
    if path.resolve() != path or not path.is_file():
        raise Refused(f"Missing or redirected SQL file: {name}")
    return path.read_text(encoding="utf-8")


def statements(sql):
    # Only compare this baseline's simple CREATE statements, never execute
    # or rewrite SQL using the normalized text.
    clean = re.sub(r"--[^\n]*", "", sql)
    return [" ".join(part.split()) for part in clean.split(";") if part.strip()]


def check_baseline(root, sql):
    baseline = statements(sql)
    if {p.name for p in (root / "migrations").glob("*.sql")} != MIGRATIONS:
        raise Refused("Migration list changed. Review baseline coverage.")
    for name in MIGRATIONS:
        history = statements(read_sql(root, "migrations/" + name))
        if not history or any(baseline.count(s) != 1 for s in history):
            raise Refused(f"Historical DDL differs from baseline: {name}")


def check_rows(rows):
    # Check natural keys as well as counts. Inner joins can silently skip a
    # misspelled plant, trait or code even if the INSERT itself succeeds.
    languages = ("ar", "en")
    names = dict(rows["plants"])
    traits = dict(rows["plant_traits"])
    labels = {(p, lang): label for p, lang, label in rows["plant_translations"]}
    if (
        len(names) != 3
        or set(labels) != {(p, lang) for p in names for lang in languages}
        or any(labels[p, "en"] != name for p, name in names.items())
    ):
        raise Refused("Plant names or translations are incomplete.")

    trait_labels = {(t, lang) for t, lang, _ in rows["plant_trait_translations"]}
    if len(traits) != 6 or trait_labels != {(t, lang) for t in traits for lang in languages}:
        raise Refused("Trait labels are incomplete.")

    filters = {"leaf_color", "flower_color", "leaf_shape", "plant_type"}
    assignments = rows["plant_trait_values"]
    if not filters <= traits.keys() or (
        {(p, t) for p, t, _ in assignments} != {(p, t) for p in names for t in filters}
    ):
        raise Refused("Unexpected or missing demo assignment.")
    values = {(t, code, lang) for t, code, lang, _ in rows["plant_trait_value_translations"]}
    if values != {(t, code, lang) for _, t, code in assignments for lang in languages}:
        raise Refused("Trait values and translations do not match.")


def load_plan(root=ROOT):
    """Return the exact validated SQL in memory so it cannot change before use."""
    plan = {}
    rows = {}
    for name, digest in FILES.items():
        sql = read_sql(root, name)
        if sha256(sql.encode("utf-8")).hexdigest() != digest:
            raise Refused(f"Unreviewed SQL change: {name}")
        plan[name] = sql
        if name == "schema.sql":
            check_baseline(root, sql)
            continue
        commands = statements(sql)
        target = re.match(r"INSERT INTO (\w+)", commands[0]) if len(commands) == 1 else None
        if not target or target[1] not in COUNTS or target[1] in rows:
            raise Refused(f"Unexpected insert target: {name}")
        table = target[1]
        if re.search(r"\b(sample|test_data|plant_distributions|regions|plant_images)\b", commands[0], re.I):
            raise Refused(f"Excluded demo content: {name}")
        if not set(re.findall(r"\bJOIN (\w+)", sql)) <= rows.keys():
            raise Refused(f"Missing prerequisite: {name}")
        # All reviewed VALUES rows consist solely of quoted string literals.
        tuples = re.findall(r"\(\s*'[^']*'(?:\s*,\s*'[^']*')+\s*\)", sql)
        rows[table] = [tuple(re.findall(r"'([^']*)'", row)) for row in tuples]
        width = 2 if table in {"plants", "plant_traits"} else 3
        if table == "plant_trait_value_translations":
            width = 4
        if len(rows[table]) != COUNTS[table] or any(
            len(row) != width or not all(value.strip() for value in row)
            for row in rows[table]
        ):
            raise Refused(f"Malformed or incomplete seed: {name}")
    if next(iter(plan), None) != "schema.sql" or list(rows) != list(COUNTS):
        raise Refused("Missing or out-of-order initialization step.")
    check_rows(rows)
    return plan
