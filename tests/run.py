"""Runs the offline Lua tests under Lua 5.1 via lupa (pip install lupa).

    python tests/run.py

Each spec (and each election scenario) runs in a fresh Lua state.
"""
import os
import sys

from lupa.lua51 import LuaRuntime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ELECTION = [
    "consumers_newer_second", "consumers_newer_first", "consumers_tie_first_wins",
    "single_consumer", "standalone_only", "standalone_older", "standalone_newer",
    "late_copy_inert", "late_copy_elects", "broken_newest_falls_back", "ready_before_and_after",
    "realm_key_forever", "realm_key_id", "saved_theme",
]
SPECS = [("tests/load_spec.lua", None)] + [("tests/election_spec.lua", s) for s in ELECTION]


def main():
    failed = 0
    for spec, scenario in SPECS:
        path = os.path.join(ROOT, spec).replace("\\", "/")
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.execute("arg = { [0] = ... }", path)
        if scenario:
            lua.globals().SCENARIO = scenario
        try:
            result = lua.execute("return dofile(arg[0])")
        except Exception as e:  # spec raised
            print(f"{spec} {scenario or ''}: ERROR {e}")
            failed += 1
            continue
        if result:
            failed += int(result)
    print("ALL PASSED" if not failed else f"{failed} FAILED")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
