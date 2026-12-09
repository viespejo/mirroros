# ADR 0044: Attended recovery exception for one installed attempt

## Status

Accepted. This is a one-attempt exception to the qualification order in [ADR 0043](0043-attested-single-attempt-maintenance-recovery.md), not an operator procedure, a trusted release, or permission to run privileged code.

## Context

An installed attempt completed the coordinated Arch upgrade and Limine action, then failed normally at configure. The retained catalog matched the approved hashes, and an isolated print-only check resolved every package named by the configure validation error. The maintainer requested a live, attended recovery instead of first rehearsing the complete attempt in a VM. The exact attempt, plan and initial recovery-point evidence are retained in the maintainer's local maintenance evidence, not in the repository.

Automated tests cover the code paths and the private read-only file mount was exercised on temporary files. They do not prove full configure, boot, or recovery. A live test may leave partial configure changes even if the candidate is not activated.

## Decision

1. Permit this single attempt to proceed without the prior end-to-end VM rehearsal only after the remaining prerequisites below are independently verified and the maintainer explicitly accepts the live-test risk. All other ADR 0043 boundaries remain. Do not turn this exception into publication guidance or a standing release channel.
2. Before asking for execution approval, freeze and independently review the launcher and replacement library, bind both exact digests to the proposed recovery, and prepare the signed ADR 0043 manifest for this attempt only. Establish a dedicated recovery signing key fingerprint independently of the release and provision only its public key for this operation. No test key, self-authenticating download, checkout run under sudo, persistent replacement of the installed library, or change to Arch package trust is permitted. If independent review, key establishment, or artifact provenance cannot be demonstrated, stop.
3. Recheck the approved plan, active revision, operator and exact recorded failure; both completed package actions; the original launcher and library hashes; and the ownership, uniqueness, and hashes of the retained catalog. Verify an actionable recovery point, including snapshot and boot/recovery-media availability and the disposition of user data and the ESP. A listed snapshot alone is insufficient. Verify the recovery process with no maintenance writer running. No prerequisite may be silently waived.
4. Present the exact release and launcher digests, signing fingerprint, provisioning, invocation and cleanup commands, and recovery point for separate attended approval. Use the installed launcher and a private read-only file overlay, preserve the original journal and plan, and run only the bound configure resume. Abort on any unexpected state, input, package action or prompt. Do not replay Arch or Limine, automatically retry, or reboot. Remove temporary delivery material after closure without changing the existing revision contents.
5. On success, check the journal and active revision. If boot verification is pending, obtain separate reboot approval, verify the approved checks, and use the installed confirmation flow. On failure, stop and retain evidence; do not assume that changes were rolled back. If the activated candidate predates the fix, plan a separate ordinary upgrade after this attempt has closed.

## Scope and exit criteria

The exception expires when this attempt reaches a terminal decision or its approved inputs change. It does not qualify the launcher for other installations. An unsuccessful prerequisite check or lack of a separately approved command leaves the attempt unchanged. Record the observed results without claiming validation of any path that was not exercised.

## Superseded by

None.
