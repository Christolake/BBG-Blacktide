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
