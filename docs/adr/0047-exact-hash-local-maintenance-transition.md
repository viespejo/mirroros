# ADR 0047: Exact-hash local maintenance transition for one workstation

## Status

Proposed. This authorizes no workstation command. It does not accept ADR 0046 or establish a production release channel.

## Context

The workstation's installed runner cannot apply an ordinary Arch upgrade that adds a dependency. Activation of a compatible candidate happens after the Arch action, so publishing the candidate cannot update that runner in time. ADR 0046 demonstrated signed delivery in the lab, but its production trust path is not available, and its executable bridge refuses the workstation's previous failed attempt. ADR 0045 is precedent for direct maintainer review and exact-hash local approval; its authorization applied to a different attempt.

Read-only workstation checks found a database refresh without a package transaction in the Pacman log. All 111 official targets in the failed plan still matched their pre-upgrade versions, the new dependency was absent, the active revision was unchanged, and the package database check passed. The journal still records the failure with no completed actions and `safe_retry: false`. These observations justify qualifying a narrow reconciliation path, not relaxing the general journal guard. The workstation reported Limine as its current boot loader and both MirrorOS Limine helper packages are installed. The successful systemd-boot lab run did not exercise that boot path.

## Proposed decision

1. Authorize at most one fresh apply for the named workstation and original operator. Direct maintainer review of the exact local command and files, followed by separate approval of their SHA-256 digests, replaces signature delivery only for this invocation. Hashes pin reviewed content; they do not prove authorship. Do not fetch a release, enroll a key, install a permanent launcher, or edit the active revision. Do not run the mutable checkout as root.
2. Bind the approved inputs to the installed revision and runner, the prior attempt, its journal and retained plan, the exact candidate and the fresh plan path and SHA-256. The fresh plan must include the complete official transaction, with dependency additions and reasons, and the confirmed boot layout. Review the recovery point and a practical rescue path before approval. A boot layout or action not qualified by the lab is not implicitly authorized.
3. Import only the reviewed inputs into protected temporary storage and recheck them before loading code. Under the existing maintenance writer lock, keep the old failure intact and record why this exact refusal is eligible for a new attempt. Require agreement between the retained failure, the evidence of a refresh without a package transaction, the installed package baseline, and the active revision. Missing, changed or inconclusive evidence must refuse apply. Do not count the old attempt as successful, clear the journal, or resume its plan. Record a durable single-use claim and the previous attempt reference before package changes; cancellation or interruption after the claim must not authorize replay.
4. Use the reviewed compatibility implementation for the fresh transaction. Preserve exact-target and removal checks, configure-before-activation, and normal follow-up verification. The temporary delivery must not survive the invocation. Keep private evidence and exact approvals outside source control. Reboot requires separate approval. Later updates use the activated runner's ordinary installed path.

## Required evidence before workstation use

- Exercise the exact temporary entry and its reconciliation check on a disposable installed lab with a pre-fix runner and a recorded refusal before package installation. Demonstrate that changed packages, changed or missing evidence, a changed plan, lock contention, interruption after claiming and replay are refused without unintended package changes. Preserve the previous attempt record.
- Demonstrate a fresh, exact full transaction, successful configure and activation, followed by appropriate reboot and verification. For this workstation, demonstrate the kernel upgrade, applicable Limine hooks, reboot and recovery entry on a representative Limine installation. If the plan proposes a separate Limine action, qualify that complete transaction as well.
- Review and separately approve the one-time workstation command, reviewed input digests, and exact new plan. The workstation's earlier evidence is not a standing authorization; recheck it at execution time.

## Superseded by

None.
