# Evidence-scan false positives on public signing fingerprints: consolidated plan

Source: `TODO-c8353981`. Decision log: `evidence-scan-public-fingerprints_log.md`. Standalone plan, no hub. Other
Story 4.6 follow-ups are out of scope.

## Problem

Every full reference installation that includes the browser capability fails the native qualifier at
`evidence-scan` with `counted: false`. The redacted Gitleaks evidence scan in `vm/reference/lib/evidence.sh`
flags rule `generic-api-key` on the `google-chrome` row of the retained configure `sources.tsv`, because its label
`signing-subkey=` contains the keyword `key` and precedes the public 40-hex OpenPGP fingerprint. Nothing secret
leaked.

## Approach

MirrorOS keeps the evidence scanner untouched: no Gitleaks configuration, allowlist, baseline or ignore file is
added, so `docs/procedures/repository-validation.md` and ADR 0001 hold as written. Instead, the browser provenance
label is renamed to one without scanner keywords while the full fingerprint is still recorded. Exact-value
allowlisting, short key IDs, digests and excluding `sources.tsv` were rejected because they add an exception
class needing an ADR and rotation maintenance, or lose provenance. No ADR is required, since this is a format
change inside the provenance governed by ADR 0032 [DEC-001].

The `google-chrome` `ref` field becomes `InRelease=<date>; signing-fingerprint=<40 hex>`, written by
`capabilities/desktop/browser/apply`. The browser `sources.md` may keep describing the value as the signing
subkey and states the recorded label [DEC-002].

## Regression guard

Because the fix relies on Gitleaks' keyword set, contracts use the real scanner where detection matters. The
browser configure contract pins the new label and forbids the old one in `sources.tsv`. `evidence.contract.bats`
gains two contracts that run `evidence_scan` against the real scanner, wrapped like the builder tests: a
realistic evidence tree with the new provenance row passes with status `0`, and the same tree plus a
runtime-generated synthetic secret still yields `findings`, status `2` and stage `evidence-scan` without the value
in the redacted report. A future scanner release that flags the new label therefore fails a contract rather than a
qualification [DEC-003].

## Validation scope

This plan does not run a clean build or a native installation qualification. Beyond the contracts, a spot check
runs a redacted real Gitleaks scan under ignored `build/` over a copy of the retained P7 `sources.tsv` row with the
renamed label, without exporting the value. The todo's counted-installation acceptance therefore remains
unverified here and must be reported as such, not as met [DEC-004]. The first full native qualification run for
another reason confirms `passed` and `counted: true`; any different finding becomes a separate follow-up
[TODO-001].

## Documentation

The browser provenance document states that configure records the signing subkey as
`signing-fingerprint=<fingerprint>` in the `ref` field, while its historical qualification record stays as written.
The configure procedure gains a normative sentence next to the `sources.tsv` evidence row: field labels must avoid
secret-scanner keywords such as `key`, `token`, `secret`, `password`, `auth`, `credential` and `api`, because retained
evidence is scanned without exceptions. `repository-validation.md` and `browser.md` stay unchanged. The inline
`gitleaks:allow` on the browser test fixture variable is out of scope [DEC-005].

## Closure

After implementation the todo is closed with a note that links this plan, corrects the scanner path to
`vm/reference/lib/evidence.sh`, and states that counted-installation confirmation awaits the next native
qualification; no new todo is opened [DEC-006, TODO-001].
