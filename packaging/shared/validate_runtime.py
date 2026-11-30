"""Verify that the private runtime contains the ROBERT version built into setup."""

from importlib import import_module
from importlib.metadata import PackageNotFoundError, version
import sys


def main() -> None:
    expected_version, launcher_module = sys.argv[1:]
    try:
        installed_version = version("robert")
    except PackageNotFoundError:
        raise SystemExit(f"Expected ROBERT {expected_version}, but ROBERT is not installed.") from None
    if installed_version != expected_version:
        raise SystemExit(f"Version mismatch: expected ROBERT {expected_version}, found {installed_version}.")

    try:
        launcher = import_module(launcher_module)
    except ImportError as error:
        raise SystemExit(f"Could not import the ROBERT launcher {launcher_module}: {error}") from error
    if not callable(getattr(launcher, "main", None)):
        raise SystemExit(f"The ROBERT launcher {launcher_module} has no callable main function.")


if __name__ == "__main__":
    main()
