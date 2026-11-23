# Story 4.5 — Viewers and Emoji Picker: Decision Log

## DEC-001
- **Question**: What should the final Story 4.5 plan deliver?
- **Context/Nuances**: Area 7 identifies missing viewers and an emoji picker. The browser plan deliberately left these out, and the final brainstorming update deferred LocalSend. The portal capability already owns the system MIME defaults for Strata and Chrome.
- **User Response**: Approved the scope and asked to register the decision without open TODOs.
- **Decision**: Include imv for images, Papers for PDFs, mpv for video, and a shell emoji picker. Keep `/etc/xdg/mimeapps.list` as the single system association file and preserve the Strata and Chrome associations. Defer LocalSend, including its service and sharing plugins.
- **Status**: Accepted

## DEC-002
- **Question**: Where should the LocalSend deferral remain visible after Story 4.5?
- **Context/Nuances**: The brainstorming and interview capture the deferral; `docs/mvp-scope.md` is the project's scope reference and already lists post-MVP candidates.
- **User Response**: Approved and asked to add the decision directly to the interview artifacts.
- **Decision**: The final Story 4.5 plan will record LocalSend under “Deferred and post-MVP candidates” in `docs/mvp-scope.md`, without approving adoption or committing to a date. If revisited through Story 6.5, review package provenance, LAN listener lifecycle, firewall implications, and sharing entry points. Leave the scope document unchanged during the interview.
- **Status**: Accepted

## DEC-003
- **Question**: Should MirrorOS set a default handler for `mailto:`?
- **Context/Nuances**: The current system MIME defaults do not declare a mail handler. Selecting Chrome with Gmail would impose a mail provider beyond the viewer scope.
- **User Response**: Approved and asked to register the decision directly in the interview artifacts.
- **Decision**: Preserve the current behavior: do not declare a system `mailto:` default, configure Gmail as a handler in Chrome, or modify user mail preferences. New system defaults are limited to images, PDFs, and video.
- **Status**: Accepted

## DEC-004
- **Question**: How should the user open and select from the emoji picker?
- **Context/Nuances**: The existing clipboard picker establishes a copy-only interaction. `SUPER+CTRL+E` is available and distinct from the world clock binding.
- **User Response**: Approved and asked to register the decision directly in the interview artifacts.
- **Decision**: Open the shell emoji picker with `SUPER+CTRL+E`, focusing search. Enter copies the selected emoji to the regular clipboard and closes the picker; the user pastes it manually. Escape closes without changing the clipboard. Do not synthesize keystrokes or add a daemon.
- **Status**: Accepted

## DEC-005
- **Question**: Where should the emoji picker get its catalog?
- **Context/Nuances**: Omarchy's local JSON contains Unicode emoji sequences and English search keywords. The commit that introduced it does not document the dataset's origin or generation. Maintaining a separately generated or translated catalog is not worth the added scope.
- **User Response**: Requested reusing Omarchy's catalog rather than creating a new one, then approved this registration.
- **Decision**: Reuse Omarchy's `shell/plugins/emojis/emojis.json` unchanged from commit `2eb7eb320`. Document the pinned commit and verify the license and applicable notices before copying; return for review if licensing cannot be established. Preserve the English search keywords and the MirrorOS copy-only behavior.
- **Status**: Accepted

## DEC-006
- **Question**: Which file types should MirrorOS assign to the selected viewers by default?
- **Context/Nuances**: Omarchy v4.5.0 covered more common image and video types than the initial proposal. Use an explicit list rather than adopting all types advertised by each application or copying Omarchy's entire table.
- **User Response**: Confirmed retaining imv and mpv, approved the explicit list, and asked to register it directly in the interview artifacts.
- **Decision**: Map JPEG, PNG, GIF, WebP, BMP, and TIFF to imv; PDF to Papers; and MP4, WebM, Matroska (MKV), QuickTime (MOV), AVI, and MPEG video to mpv. Verify the selected MIME types against Arch's packaged desktop entries during implementation. Do not change audio defaults or `application/ogg`, which can contain audio or video. Preserve user override precedence.
- **Status**: Accepted

## DEC-007
- **Question**: What attended validation should gate the final Story 4.5 plan?
- **Context/Nuances**: The browser delivery was accepted with explicit verification limits. This plan should validate its own integrations without claiming that unperformed browser checks passed.
- **User Response**: Approved and asked to register the decision directly in the interview artifacts.
- **Decision**: On the reference VM, verify that Strata opens an image, a PDF, and a video with the selected viewers; Omasnap's Open action launches imv; and the emoji picker supports copying and manual pasting. Document the remaining browser checks as open without making them acceptance gates for this plan.
- **Status**: Accepted
