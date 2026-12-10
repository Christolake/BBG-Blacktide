"""Explicit entry point for the separate Windows real-key candidate. No private keys are bundled."""
import sys
from bst_console import main

if __name__ == "__main__":
    if sys.platform != "win32":
        raise SystemExit("Windows only")
    main(allow_frozen_real=True)
