"""The contracts at the repository root (contracts/box-v1, m-v1, power-v1) for the box's tests: what the box answers must be
valid against the same schemas the other side's tests read. A JSON Schema (draft 2020-12) validator of the parts those schemas
use, standard library only (tests/README.md); tests/fast/test_contracts.py proves it against every example of each contract.
Without `family`, a name is one of /m/v1's.
"""
import datetime
import json
import os
import re

CONTRACTS = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "contracts"))
ROOT = os.path.join(CONTRACTS, "m-v1")
SCHEMAS = os.path.join(ROOT, "schemas")
EXAMPLES = os.path.join(ROOT, "examples")
VECTORS = os.path.join(ROOT, "vectors")
BASE = "https://swarmbox.dev/contracts/"
FAMILIES = ("box-v1", "m-v1", "power-v1")

_cache = {}


def examples_dir(family="m-v1"):
    return os.path.join(CONTRACTS, family, "examples")


def schema(name, family="m-v1"):
    """The schema of a message (`meta`, `snapshot`, `pair-response`, ...) of the contract `family`."""
    return _load(family + "/" + name + ".schema.json")


def _load(file):
    """`file` is <family>/<name>.schema.json."""
    if file not in _cache:
        family, _, name = file.partition("/")
        with open(os.path.join(CONTRACTS, family, "schemas", name), encoding="utf-8") as f:
            _cache[file] = json.load(f)
    return _cache[file]


def errors(name, value, family="m-v1"):
    """The errors of `value` against the schema `name`, as `path: what`; empty when the contract accepts it."""
    found = []
    _check(schema(name, family), value, "$", family + "/" + name + ".schema.json", found)
    return found


def _resolve(ref, file):
    target, _, pointer = ref.partition("#")
    if target.startswith(BASE):
        file = target[len(BASE):]
    elif target:
        file = file.partition("/")[0] + "/" + target
    node = _load(file)
    for part in [p for p in pointer.split("/") if p]:
        node = node[part.replace("~1", "/").replace("~0", "~")]
    return node, file


_TYPES = {
    "object": lambda v: isinstance(v, dict),
    "array": lambda v: isinstance(v, list),
    "string": lambda v: isinstance(v, str),
    "integer": lambda v: isinstance(v, int) and not isinstance(v, bool),
    "number": lambda v: isinstance(v, (int, float)) and not isinstance(v, bool),
    "boolean": lambda v: isinstance(v, bool),
    "null": lambda v: v is None,
}

_KNOWN = {
    "$schema", "$id", "$defs", "$ref", "$comment", "title", "description", "type", "enum", "const", "pattern", "format",
    "minLength", "maxLength", "minimum", "maximum", "required", "properties", "additionalProperties", "items",
    "minItems", "maxItems", "uniqueItems", "minProperties", "anyOf", "oneOf", "allOf", "not", "if", "then",
}


def _valid(s, v, file):
    out = []
    _check(s, v, "$", file, out)
    return not out


def _check(s, v, path, file, out):
    if s is True:
        return
    if s is False:
        out.append(f"{path}: nothing is allowed here")
        return
    unknown = set(s) - _KNOWN
    if unknown:
        raise ValueError(f"the validator does not know {sorted(unknown)} ({file} at {path})")
    if "$ref" in s:
        target, target_file = _resolve(s["$ref"], file)
        _check(target, v, path, target_file, out)
    t = s.get("type")
    if t is not None:
        types = t if isinstance(t, list) else [t]
        if not any(_TYPES[x](v) for x in types):
            out.append(f"{path}: not {t}")
            return
    if "const" in s and v != s["const"]:
        out.append(f"{path}: not {s['const']!r}")
    if "enum" in s and v not in s["enum"]:
        out.append(f"{path}: {v!r} is not one of {s['enum']}")
    if isinstance(v, str):
        if "pattern" in s and not re.search(s["pattern"], v):
            out.append(f"{path}: {v!r} does not match {s['pattern']}")
        if "minLength" in s and len(v) < s["minLength"]:
            out.append(f"{path}: shorter than {s['minLength']}")
        if "maxLength" in s and len(v) > s["maxLength"]:
            out.append(f"{path}: longer than {s['maxLength']}")
        if s.get("format") == "date-time":
            try:
                datetime.datetime.fromisoformat(v.replace("Z", "+00:00"))
            except ValueError:
                out.append(f"{path}: {v!r} is not a date-time")
    if _TYPES["number"](v):
        if "minimum" in s and v < s["minimum"]:
            out.append(f"{path}: below {s['minimum']}")
        if "maximum" in s and v > s["maximum"]:
            out.append(f"{path}: above {s['maximum']}")
    if isinstance(v, dict):
        for key in s.get("required", []):
            if key not in v:
                out.append(f"{path}: {key} is required")
        if "minProperties" in s and len(v) < s["minProperties"]:
            out.append(f"{path}: fewer than {s['minProperties']} fields")
        props = s.get("properties", {})
        for key, item in v.items():
            if key in props:
                _check(props[key], item, f"{path}.{key}", file, out)
            elif s.get("additionalProperties") is False:
                out.append(f"{path}: {key} is not a field of the contract")
            elif isinstance(s.get("additionalProperties"), dict):
                _check(s["additionalProperties"], item, f"{path}.{key}", file, out)
    if isinstance(v, list):
        if "items" in s:
            for i, item in enumerate(v):
                _check(s["items"], item, f"{path}[{i}]", file, out)
        if "minItems" in s and len(v) < s["minItems"]:
            out.append(f"{path}: fewer than {s['minItems']} items")
        if "maxItems" in s and len(v) > s["maxItems"]:
            out.append(f"{path}: more than {s['maxItems']} items")
        if s.get("uniqueItems") and len({json.dumps(x, sort_keys=True) for x in v}) != len(v):
            out.append(f"{path}: items repeat")
    for sub in s.get("allOf", []):
        _check(sub, v, path, file, out)
    if "anyOf" in s and not any(_valid(sub, v, file) for sub in s["anyOf"]):
        out.append(f"{path}: matches none of anyOf")
    if "oneOf" in s and sum(_valid(sub, v, file) for sub in s["oneOf"]) != 1:
        out.append(f"{path}: does not match exactly one of oneOf")
    if "not" in s and _valid(s["not"], v, file):
        out.append(f"{path}: matches what is not allowed")
    if "if" in s and _valid(s["if"], v, file) and "then" in s:
        _check(s["then"], v, path, file, out)
