# Local-only development edition

Run `python development/build_sandbox.py <outside-directory>` from a checkout.
Copy the resulting BlacktideDev directory into AddOns, disable live Blacktide,
and use `/btdev dev` in Artissanus Gherræ. The builder creates a private
temporary local credential; store it in your vault. It is not a production
or recovery key. The sandbox uses independent saved data and does not
transmit addon messages or join shared channels. This is a local UI preview,
not an override of real game-server permissions; use the automated fixtures
for synthetic trust and cross-guild scenarios.

Do not package or distribute the sandbox. No developer authorization is
available in the normal addon.

## Security Test Center

After authenticating locally, open `/btdev security`. The development-only
window includes a rank inspector, isolated synthetic scenarios and a redacted
copyable report. Run each group or all groups; use Export report and Ctrl+C.
Closing the local session removes access. Test results are not persisted.

The inspector models configured ranks, not a grant of actual game permissions.
Synthetic clients exercise the same trust/authorization modules with test
fixtures. A pass is not approval for a live release or a substitute for
authorized in-game testing. Existing production credentials are unchanged.
