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
For a portable distribution, install PyInstaller and Pillow into a dedicated, audited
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

The graphical console prepares the annual Company seal and independent named
delegations. Officers use the separate in-game renewal window for routine
register updates; existing GM and Backup keys remain offline. BST remains
disabled until leadership explicitly approves activation. Website sync remains
a separate future application without access to private authorities.

Local tests:

    python tests/test_bst_console.py

The suite generates disposable keys and independently verifies all signatures.
If Lua is available, it also imports the resulting documents into the actual
addon verifier. No production keys are needed.

### Native QA builds

The separate **Console QA packages** workflow builds disposable QA artifacts for
Windows x64, macOS Intel, macOS Apple Silicon and Linux x64. It does not create
a tag, release or CurseForge upload. Each target must pass core tests, desktop
UI tests and a frozen application startup check before producing an archive
and SHA-256 checksum. macOS/Linux archives preserve native bundle permissions
and links. These artifacts are unsigned QA builds, **not approved for real keys**.
Frozen executables open only in fictional practice mode; real credential
operations remain source-only on a trusted offline computer until a signed
production distribution has been reviewed and approved.
Download and extract the complete native archive from a successful Actions run.
For release, review dependencies, sign/notarize when appropriate, and repeat
the offline checks on the actual delivery packages.

Local desktop test: `python tests/test_bst_console_ui.py` (requires a display).
For the local build, after building with `build_console.py`, use
`python tools/package_console_qa.py <build-directory> <new-output-directory>`.

Console uses the static Blacktide black scroll, silver-white Kraken and crimson
quill, with the revised War Council material finish and a close square composition
for readability at desktop icon size. The original artwork remains in
`blacktide-console-art.jpg` as historical reference. The current transparent RGBA
master `blacktide-console-art.png` is used for PNG, ICO and ICNS native builds
without a solid backdrop, and also for the header/window icon in source launches.
The graphic is not a signing certificate.

The desktop palette matches the Blacktide skin. Cinzel and EB Garamond
are loaded process-locally from the bundled OFL fonts (no system installation
or online downloads). Native QA startup checks verify that both fonts load.
Source launches fall back to a system serif if a desktop cannot load them.
Native file dialogs may retain the operating system’s appearance.

For integrated practice, use the generated disposable test kit described in
development/README.md. Open Start-Practice.cmd on Windows (or launch Console
with --practice), select QA-public-anchors.json, and verify the title says
PRACTICE ONLY. The selected public anchors cannot match the production keys.
Never enter real keys into practice or unsigned QA packages.

### Windows real-key candidate (separate from QA)

The `Console Windows real-key candidate` workflow builds an unsigned portable Windows x64 candidate from `release/1.3.0`, runs disposable-key tests, checks native startup, and uploads a ZIP and SHA-256 checksum. No private keys enter the build. Unlike QA, this explicitly separate entry point can start real-key mode; `Start-Practice.cmd` still starts practice. QA builds stay practice-only. The candidate is not approved for real keys until leadership reviews the source, resolved dependencies, provenance and exact archive, tests it offline with disposable keys, and approves/signs the actual distribution. A checksum alone is not code signing. Do not bypass Windows security warnings. No CurseForge upload or release tag is created.

### Protected GM update keys

New Console policies use BST3: the root signs the identity of both guild masters. Each must have a separate GM update public key, selected or generated in Set up / renew. An additional officer is optional in each guild. Use the corresponding private update key only for roster renewal; never put the root or recovery key in WoW. Older BST2 policies remain compatible for migration; replace them with BST3 to obtain GM identity protection. A protected policy cannot be downgraded within its recovery epoch.

The Windows application is named BST (BST.exe). Blacktide may select Rank 0 or Rank 1 as GM update signer; TTR uses Rank 0. The native Rank 0 identity remains separately pinned, and both it and the selected leadership signer must retain their eligible ranks in every protected roster. The root key authorizes all designations.
