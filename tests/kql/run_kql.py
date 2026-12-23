"""Runs every detection against made-up events on a real Kusto engine.

Each case becomes an in-memory table (datatable) with the same name as the real one, so
the .kql files are tested exactly as they are deployed.

  python tests/kql/run_kql.py --offline               only check that files and cases match
  python tests/kql/run_kql.py http://localhost:8080   run against the Kusto emulator
"""
import json
import pathlib
import sys
import urllib.error
import urllib.request

import yaml

ROOT = pathlib.Path(__file__).resolve().parents[2]
RULES = yaml.safe_load((ROOT / "detections/rules.yaml").read_text(encoding="utf-8"))
CASES = yaml.safe_load((ROOT / "tests/kql/cases.yaml").read_text(encoding="utf-8"))

# Columns the rules use, with the types from Microsoft's table reference.
TABLES = {
    "AzureActivity": {
        "TimeGenerated": "datetime", "OperationNameValue": "string", "ActivityStatusValue": "string",
        "Caller": "string", "CallerIpAddress": "string", "CorrelationId": "string",
        "Properties": "string", "Properties_d": "dynamic", "_ResourceId": "string",
    },
    "AZKVAuditLogs": {
        "TimeGenerated": "datetime", "OperationName": "string", "HttpStatusCode": "int",
        "CallerIpAddress": "string", "_ResourceId": "string",
    },
}


def literal(value, kind):
    if kind == "datetime":
        return f"datetime({value or '2026-12-23T00:00:00Z'})"
    if kind == "int":
        return f"int({value})"
    if kind == "dynamic":
        return f"dynamic({json.dumps(value)})"
    return json.dumps(value or "")


def build(rule, rows):
    table = RULES[rule]["table"]
    columns = TABLES[table]
    for row in rows:
        unknown = set(row) - set(columns)
        if unknown:
            raise SystemExit(f"{rule}: {table} has no column {unknown}")
    schema = ", ".join(f"{c}:{t}" for c, t in columns.items())
    data = ",\n".join(", ".join(literal(r.get(c), t) for c, t in columns.items()) for r in rows)
    query = (ROOT / f"detections/{rule}.kql").read_text(encoding="utf-8")
    return f"let {table} = datatable({schema})[\n{data}\n];\n{query}"


def rows_returned(url, query):
    body = json.dumps({"db": "NetDefaultDB", "csl": query}).encode()
    request = urllib.request.Request(f"{url}/v1/rest/query", body, {"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return len(json.load(response)["Tables"][0]["Rows"])
    except urllib.error.HTTPError as error:
        return f"query error: {error.read().decode()[:400]}"


def main():
    files = {p.stem for p in (ROOT / "detections").glob("*.kql")}
    if not files == set(RULES) == set(CASES):
        raise SystemExit(f"Files, rules and cases differ: {files ^ set(RULES) | set(RULES) ^ set(CASES)}")
    for rule, cases in CASES.items():
        if not any(c["match"] for c in cases) or all(c["match"] for c in cases):
            raise SystemExit(f"{rule}: needs at least one case that alerts and one that doesn't")

    queries = [(rule, c, build(rule, c["rows"])) for rule, cases in CASES.items() for c in cases]
    if sys.argv[1] == "--offline":
        print(f"{len(files)} rules, {len(queries)} cases, structure OK (queries not run)")
        return

    failed = 0
    for rule, case, query in queries:
        got = rows_returned(sys.argv[1].rstrip("/"), query)
        ok = got == case["match"]
        failed += not ok
        print(f"{'PASS' if ok else 'FAIL'}  {rule}: {case['name']}" + ("" if ok else f" (expected {case['match']}, got {got})"))
    print(f"{len(queries) - failed} passed, {failed} failed")
    sys.exit(bool(failed))


if __name__ == "__main__":
    main()
