# Evidence-scan false positives on public signing fingerprints: decision log

Source: `TODO-c8353981` (Story 4.6 P7 AC-6 follow-up). Standalone plan, no hub.

Investigation facts (P7 clean-clone run `20261203T201201Z-275bfe43-fac6-43b6-b87e-6d45f1840f0b`, redacted report
only): the scanner is `evidence_scan` in `vm/reference/lib/evidence.sh` (qualifier `vm/reference/qualify-install`),
not `prototypes/installation/lib/evidence.sh` as the todo states. The sole finding is rule `generic-api-key` in
`install/engine/configure/sources.tsv`, line 15 (`google-chrome` row), redacted match `signing-subkey=REDACTED\t`.
The rule fires on the `key` keyword in the label followed by a high-entropy value. No other `sources.tsv` row
matches. An exploratory host Gitleaks run flagged `signing-subkey`, `signing-key-fingerprint` and
`subkey-fingerprint`, and passed `signer`, `signing-fingerprint`, `openpgp-signer` and `signed-by`. The synthetic
test fingerprint `FEDCBA98…` triggers the rule with the old label and passes with `signing-fingerprint`.

## DEC-001
- **Question**: Which approach removes the false positive without weakening detection?
- **Context/Nuances**: Options: (A) rename the browser provenance label to one without Gitleaks keywords, keeping
  the full 40-hex fingerprint; (B) exact-value allowlist in a MirrorOS Gitleaks config — a new exception class
  that conflicts with `docs/procedures/repository-validation.md`, needs an ADR per ADR 0001 alternative 2, and
  needs maintenance on each subkey rotation; (C) short key ID or digest — loses provenance required by the
  browser `sources.md` contract; (D) exclude `sources.tsv` from evidence — loses provenance evidence for every
  capability. A depends on Gitleaks' keyword set, which may change across releases.
- **User Response**: Accepted A.
- **Decision**: Rename the label of the browser provenance field and keep the full fingerprint. The evidence scanner
  stays unchanged (no config, allowlist or ignore). No ADR: this is a format change inside ADR 0032's provenance,
  not a new exception class. Keyword dependency is mitigated by a regression contract (DEC-003).
- **Status**: Accepted

## DEC-002
- **Question**: Which label replaces `signing-subkey=`?
- **Context/Nuances**: `signer=` is ambiguous (name or UID); `signed-by=` collides with APT's `signed-by` option.
- **User Response**: Accepted `signing-fingerprint=`.
- **Decision**: The `google-chrome` `ref` field becomes `InRelease=<date>; signing-fingerprint=<40 hex>`. The
  browser `sources.md` prose may keep "signing subkey" and states the recorded label.
- **Status**: Accepted

## DEC-003
- **Question**: Which regression contracts guard the fix and the acceptance criteria?
- **Context/Nuances**: `tests/vm/reference/evidence.contract.bats` uses a Gitleaks double, so it proves status
  wiring, not detection. `tests/image/builder/builder-support.bash` already wraps the real scanner via
  `BUILDER_REAL_GITLEAKS:-/usr/bin/gitleaks`. A lighter browser-only real scan would not exercise
  `evidence_scan`.
- **User Response**: Accepted the full proposal.
- **Decision**: The browser configure contract expects `signing-fingerprint=` and asserts `signing-subkey=` is
  absent from `sources.tsv`. `evidence.contract.bats` adds two contracts that run `evidence_scan` with the real
  scanner (`REFERENCE_REAL_GITLEAKS:-/usr/bin/gitleaks`) over an evidence directory shaped like the real one
  (`install/engine/configure/sources.tsv`): (a) the new-format row with the synthetic fingerprint yields `passed`
  and status `0`; (b) the same row plus a runtime-generated token-shaped synthetic secret (no literal in the
  repository) yields `findings`, status `2`, stage `evidence-scan`, and the value is absent from the redacted
  report. The row is hand-encoded in the test to keep modules decoupled; the exact format is pinned in both tests.
- **Status**: Accepted

## DEC-004
- **Question**: Does this plan run a real clean build and native installation qualification?
- **Context/Nuances**: The todo acceptance asks for a full reference installation with `evidence-scan` `passed`
  and `counted: true`. A P7-style run (clean clone, host build, `vm/reference/qualify-install`) is costly.
- **User Response**: Not needed; do not spend time on it.
- **Decision**: The plan runs no build or `qualify-install`. Validation relies on the real-scanner contracts
  (DEC-003) plus a spot check: a redacted real `gitleaks dir` scan under ignored `build/` of a copy of the
  retained P7 `sources.tsv` row with the label renamed, without exporting the value. The todo acceptance
  "full reference installation yields `counted: true`" stays unproven in this plan, and the summary must state
  it as unverified rather than met.
- **Status**: Accepted

## TODO-001
- **Item**: The first full native qualification run for another reason confirms `evidence-scan` `passed` and
  `counted: true`. Any different finding is handled in a separate follow-up.
- **Status**: Pending

## DEC-005
- **Question**: Which documents change with the fix?
- **Context/Nuances**: `capabilities/desktop/browser/sources.md` line 42 is a historical qualification record.
  `docs/procedures/repository-validation.md` keeps its no-allowlist rule intact. `docs/procedures/browser.md`
  does not mention the label. The fixture `tests/capabilities/desktop/browser/fixtures/session.bash:18` keeps its
  inline `gitleaks:allow` because the variable name still contains `KEY`; it is out of scope and untouched.
- **User Response**: Accepted.
- **Decision**: Update `capabilities/desktop/browser/sources.md` line 18 to state that the signing subkey is
  recorded as `signing-fingerprint=<fingerprint>` in the `ref` field; leave line 42 unchanged. Add a short
  normative sentence to the `sources.tsv` row context in `docs/procedures/configure.md` (evidence content table,
  around line 711): `sources.tsv` field labels must not contain secret-scanner keywords (`key`, `token`, `secret`,
  `password`, `auth`, `credential`, `api`) because retained evidence is scanned without exceptions. No change to
  `repository-validation.md` or `browser.md`.
- **Status**: Accepted

## DEC-006
- **Question**: How is `TODO-c8353981` handled after implementation?
- **Context/Nuances**: Contract and documentation acceptance is met; the counted-installation acceptance stays
  unproven (DEC-004). Options: close with a note, keep open, or close and open a new confirmation todo.
- **User Response**: Accepted closing with a note.
- **Decision**: Close the todo with a final note that links the plan, corrects the scanner path to
  `vm/reference/lib/evidence.sh`, and states that `counted: true` confirmation is pending the next native
  qualification (TODO-001). No new todo is created.
- **Status**: Accepted
