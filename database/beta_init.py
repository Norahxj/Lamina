"""Validate by default. Only an explicitly approved, interactive run may connect."""

import getpass
import os
import re
import socket
import sys
import warnings
from dataclasses import dataclass
from ipaddress import ip_address

from beta_plan import COUNTS, EMPTY, Refused, load_plan


@dataclass(frozen=True, repr=False)
class Target:
    host: str
    port: int
    name: str
    user: str


def read_target(env):
    # Do not inherit routing, authentication or session options from libpq.
    if any(key.upper().startswith("PG") for key in env):
        raise Refused("Use a clean shell without PG* variables.")
    host, port, name, user = (
        env.get("LAMINA_BETA_DB_" + key, "") for key in ("HOST", "PORT", "NAME", "USER")
    )
    labels = host.split(".")
    label = re.compile(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?")
    if (
        len(host) > 253 or len(labels) < 2
        or not all(label.fullmatch(s) for s in labels)
        or not re.fullmatch("[a-z]{2,63}", labels[-1])
        or labels[-1] in {"localhost", "local", "internal", "lan", "localdomain"}
    ):
        raise Refused("A dedicated remote DNS hostname is required.")
    if not re.fullmatch("[1-9][0-9]{0,4}", port) or int(port) > 65535:
        raise Refused("An explicit TCP port is required.")
    if not re.fullmatch(r"lamina_beta(?:_[a-z0-9]+)?", name) or len(name) > 63:
        raise Refused("Only a dedicated Lamina beta database is permitted.")
    if not re.fullmatch("[a-z_][a-z0-9_]{0,62}", user):
        raise Refused("A dedicated initialization role is required.")
    return Target(host, int(port), name, user)


def public_address(target):
    answers = socket.getaddrinfo(target.host, target.port, type=socket.SOCK_STREAM)
    addresses = [ip_address(answer[4][0]) for answer in answers]
    if not addresses or any(
        not addr.is_global or addr.is_multicast or addr.is_reserved for addr in addresses
    ):
        raise Refused("Target must resolve exclusively to public unicast addresses.")
    # Pin the validated address, retaining the DNS name for certificate checks.
    return str(addresses[0])


# Inspect only system catalogs until the target and empty namespace are proven.
PREFLIGHT = """
    SELECT current_database()::text = %s AND current_user::text = %s
       AND current_database() <> 'lamina_db'
       AND current_setting('server_encoding') = 'UTF8'
       AND current_setting('transaction_read_only') = 'off'
       AND to_regprocedure('pg_catalog.gen_random_uuid()') IS NOT NULL
       AND has_schema_privilege('public', 'USAGE')
       AND has_schema_privilege('public', 'CREATE')
       AND NOT EXISTS (
           SELECT 1 FROM pg_namespace
           WHERE nspname NOT IN ('public', 'information_schema')
             AND left(nspname, 3) <> 'pg_'
       )
       AND NOT EXISTS (
           SELECT 1 FROM pg_class WHERE relnamespace = 'public'::regnamespace
       )
       AND NOT EXISTS (
           SELECT 1 FROM pg_depend
           WHERE refclassid = 'pg_namespace'::regclass
             AND refobjid = 'public'::regnamespace
       )
"""


def initialize(conn, target, plan):
    # The connection context owns the single transaction. Never commit a step.
    conn.execute("SET LOCAL search_path = pg_catalog")
    conn.execute("SET LOCAL lock_timeout = '5s'")
    conn.execute("SET LOCAL statement_timeout = '30s'")
    if not conn.execute("SELECT pg_try_advisory_xact_lock(1279348041)").fetchone()[0]:
        raise Refused("Another initialization is in progress.")
    if not conn.execute(PREFLIGHT, (target.name, target.user)).fetchone()[0]:
        raise Refused("Target identity, privileges or fresh database checks failed.")

    conn.execute("SET LOCAL search_path = public")
    for sql in plan.values():
        conn.execute(sql, prepare=False)

    # Only constants from the reviewed plan are interpolated as identifiers.
    for table, expected in (COUNTS | dict.fromkeys(EMPTY, 0)).items():
        if conn.execute(f"SELECT count(*) FROM public.{table}").fetchone()[0] != expected:
            raise Refused(f"Unexpected row count for {table}.")
    if conn.execute("""
        SELECT EXISTS (
            SELECT 1 FROM plants
            WHERE num_nonnulls(family, description, native_habitat,
                               toxicity_information, care_instructions) > 0
            UNION ALL
            SELECT 1 FROM plant_translations
            WHERE num_nonnulls(description, native_habitat,
                               toxicity_information, care_instructions) > 0
        )
    """).fetchone()[0]:
        raise Refused("Unexpected demo content.")


def apply(target, plan):
    if not sys.stdin.isatty() or not sys.stderr.isatty():
        raise Refused("Approval requires an interactive terminal.")
    with warnings.catch_warnings():
        warnings.simplefilter("error", getpass.GetPassWarning)
        approval = getpass.getpass("Type INITIALIZE host:port/database for the approved target: ")
        if approval != f"INITIALIZE {target.host}:{target.port}/{target.name}":
            raise Refused("Initialization not approved.")
        address = public_address(target)
        password = getpass.getpass("Initialization role password: ")
        if not password:
            raise Refused("Authentication input required.")

    import psycopg  # Only the approved path needs the backend dependency.

    with psycopg.connect(
        host=target.host, hostaddr=address, port=target.port,
        dbname=target.name, user=target.user, password=password,
        sslmode="verify-full", sslrootcert="system", gssencmode="disable",
        client_encoding="UTF8", connect_timeout=5, autocommit=False,
    ) as conn:
        initialize(conn, target, plan)


def main(args):
    try:
        if args not in ([], ["--check-target"], ["--apply"]):
            raise Refused("Usage: python database/beta_init.py [--check-target | --apply]")
        plan = load_plan()
        print("Reviewed beta SQL in execution order:")
        for name in plan:
            print(" ", name)
        if args:
            target = read_target(os.environ)
        if args == ["--apply"]:
            apply(target, plan)
            print("Beta initialization committed.")
        else:
            print("Offline validation passed. No database connection attempted.")
        return 0
    except Refused as error:
        print(error, file=sys.stderr)
    except (Exception, KeyboardInterrupt):
        # Driver exceptions can contain private connection information.
        print("Initialization stopped. Verify target state before retrying.", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
