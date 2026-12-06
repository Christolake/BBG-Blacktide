# Offline BST administration

The existing public GM and backup keys are retained. The shared Officer key
is not a BST trust issuer. Daily actions use real game ranks and fresh trust.
Use `python tools/bst_admin.py --help` on a trusted offline computer to create
signed public documents. Enter a matching existing private exponent only
at the hidden local prompt; never send it through the addon or through chat.
The output is public and can be imported inside the enabled addon via
`/bt bst`. Policy/roster validity and leadership approval must be reviewed
before enabling BST. Use separate local copies and a secure offline vault.

## Blacktide Security Console (desktop, offline)

The graphical console is an independent, offline companion to the existing RC1
signer. It is excluded from the CurseForge addon package. Supported source
targets are Windows, macOS and Linux; native binaries must be built and tested
on their target OS/architecture.

Developer/QA setup: Python 3.10+ with Tkinter and the `cryptography` package.
For a portable distribution, install PyInstaller into a dedicated, audited
build environment on each target platform. Use:

    python tools/bst_console.py
    python tools/build_console.py /path/to/new-output-directory

On Windows, use an appropriate absolute Windows path. On Linux, Tcl/Tk may
require the distribution's Python Tk package. The portable build is a directory
(or macOS application bundle); keep its dependencies together. Native signing
and notarization, checksums, and OS-specific smoke tests are release gates.

The console is not a network helper. Do not run it on an untrusted computer,
while streaming, or while screen sharing. No legacy private exponent is saved;
new replacement key files are encrypted and saved only on explicit request.
Keep the latest signed public policy and recovery documents for subsequent
operations. Only import public signed documents into WoW.

This version does not change the current trust protocol, validity limits, or
activation status. The annual renewal and scoped in-game delegation design
requires a separate implementation and review. Website synchronization is a
future, separate process with no access to the security console or its keys.

Local tests:

    python tests/test_bst_console.py

The suite generates disposable keys and independently verifies all signatures.
If Lua is available, it also imports the resulting documents into the actual
addon verifier. No production keys are needed.
