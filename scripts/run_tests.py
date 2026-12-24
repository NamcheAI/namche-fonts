#!/usr/bin/env python3
"""Run the unittest suite in one process per core.

The geometry tests use one core each and take minutes one after the other.
Tests of a class with setUpClass stay together, all others are handed out one
by one. Exits non-zero if a test fails, errors, or if nothing was collected.
"""

from __future__ import annotations

import argparse
from concurrent.futures import ProcessPoolExecutor, as_completed
import io
from multiprocessing import get_context
import os
from pathlib import Path
import sys
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]


def _cases(suite):
    for item in suite:
        if isinstance(item, unittest.TestSuite):
            yield from _cases(item)
        else:
            yield item


def collect(directory: str, pattern: str) -> list[list[str]]:
    """Return groups of test ids that must share one process."""
    loader = unittest.TestLoader()
    groups: dict[str, list[str]] = {}
    for case in _cases(loader.discover(directory, pattern)):
        cls = type(case)
        shared = 'setUpClass' in vars(cls) or hasattr(sys.modules[cls.__module__], 'setUpModule')
        key = f'{cls.__module__}.{cls.__qualname__}' if shared else case.id()
        groups.setdefault(key, []).append(case.id())
    if loader.errors:
        raise SystemExit('\n'.join(loader.errors))
    return list(groups.values())


def run(names: list[str]) -> tuple[str, int, bool, str, float]:
    started = time.monotonic()
    stream = io.StringIO()
    suite = unittest.defaultTestLoader.loadTestsFromNames(names)
    result = unittest.TextTestRunner(stream, verbosity=2).run(suite)
    return names[0], result.testsRun, result.wasSuccessful(), stream.getvalue(), time.monotonic() - started


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('-s', '--start-directory', default='tests')
    parser.add_argument('-p', '--pattern', default='test_*.py')
    parser.add_argument('-j', '--jobs', type=int, default=os.cpu_count() or 1)
    args = parser.parse_args()

    os.chdir(ROOT)
    sys.path.insert(0, str(ROOT))
    groups = collect(args.start_directory, args.pattern)
    expected = sum(map(len, groups))
    if not expected:
        raise SystemExit('no tests found')

    started, count, failed, durations = time.monotonic(), 0, [], []
    # Workers inherit the import path and the modules collected above.
    with ProcessPoolExecutor(args.jobs, mp_context=get_context('fork')) as pool:
        for future in as_completed([pool.submit(run, group) for group in groups]):
            name, tests, passed, output, seconds = future.result()
            count += tests
            durations.append((seconds, name))
            if not passed:
                failed.append(name)
                print(output, flush=True)
    for seconds, name in sorted(durations, reverse=True)[:5]:
        print(f'{seconds:6.1f}s {name}')
    print(f'Ran {count} of {expected} tests in {time.monotonic() - started:.1f}s')
    if failed or count != expected:
        print(f'FAILED: {", ".join(failed) or "not every test ran"}', file=sys.stderr)
        return 1
    print('OK')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
