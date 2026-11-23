# Story 4.5 — Viewers and Emoji Picker: Consolidated Plan

The final Story 4.5 plan adds imv for images, Papers for PDFs, mpv for video, and an emoji picker in the shell. Viewer defaults extend the existing `/etc/xdg/mimeapps.list` without changing the Strata or Chrome associations. LocalSend, its service, and sharing plugins are deferred. [DEC-001]

As part of execution, record LocalSend under “Deferred and post-MVP candidates” in `docs/mvp-scope.md`. This is not an adoption decision or a schedule commitment. If the candidate is revisited through Story 6.5, review package provenance, when it listens on the LAN, firewall implications, and sharing entry points. [DEC-002]

Viewer defaults are limited to images, PDFs, and video. MirrorOS does not declare a system `mailto:` handler, configure Gmail as a handler in Chrome, or change the user's mail preferences. [DEC-003]

`SUPER+CTRL+E` opens the shell emoji picker with focus in search. Enter copies the selected emoji to the regular clipboard and closes the picker; the user pastes manually. Escape closes without changing the clipboard. The picker neither synthesizes keystrokes nor adds a daemon. [DEC-004]

Reuse Omarchy's offline `shell/plugins/emojis/emojis.json` unchanged from pinned commit `2eb7eb320`. Document the source commit and verify the license and applicable notices before copying; return for review if licensing cannot be established. Do not generate or translate a separate catalog. Search uses the original English keywords, and selection still copies without automatically pasting. [DEC-005]

Declare imv for JPEG, PNG, GIF, WebP, BMP, and TIFF; Papers for PDF; and mpv for MP4, WebM, Matroska (MKV), QuickTime (MOV), AVI, and MPEG video. Verify the selected MIME types against Arch's packaged desktop entries before publishing the defaults. Leave audio defaults and the ambiguous `application/ogg` untouched; user associations retain precedence. [DEC-006]

On the reference VM, verify that Strata opens image, PDF, and video samples in the selected viewers, that Omasnap's Open action launches imv, and that an emoji copied from the shell can be pasted manually. Record the prior browser verification gaps as open; neither credit them as passed nor make them gates for this plan. [DEC-007]
