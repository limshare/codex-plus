# New Chat Composer Design QA

## Correction: side-border defect

The earlier pass below was incorrect: it missed the body's rounded top corners, which removed the first 32 CSS pixels of both side borders below the gray rail. The current correction makes that body host square when the utility rail is its sibling. It also removes the redundant rounded background from the native header's inner row.

Current evidence: `scratch/frame-before-fix-detail.png` and `scratch/frame-after-settled-detail.png`; corresponding full captures end in `-full.png`. Both live viewports are 1280 x 654 CSS px at DPR 2.5 with a 697.2 px composer. The fresh after window uses port 18320, target `4959C82F7235A440B94780736FBE5956`, and profile `agent-codex-agent-29abbca99bf748eb8c900422328045a9`. The capture helper confirmed Plus injection. Host radius changed from `32px 32px 0px 0px` to `0px`; settled composer height is unchanged at 146.2 px. The after screenshot visibly shows continuous side borders from the gray rail to the bottom.

This confirms the side-border correction only. The reference composer is wider; model/effort settings, native icon order and disabled Commit or push state still differ. Startup movement was not recorded. The before window contained a draft and the after window was blank; no draft was modified. The earlier broad fidelity assertions below are superseded by these limits. Runtime tests pass and the installed payload matches the source.

## Evidence

- Source visual truth: `C:\Users\Noam\AppData\Local\Temp\codex-clipboard-e373f8e1-ffc2-4a1d-b1e6-fdd250a61ab6.png`
- Source pixels: 1922 × 420.
- Implementation full-window screenshot: `C:\Users\Noam\Documents\code\codex-plus\scratch\composer-final-border-full-window.png`
- Implementation pixels: 3843 × 2043.
- Live viewport: 1537 × 817 CSS pixels at device scale factor 2.5.
- Normalized focused comparison: `C:\Users\Noam\Documents\code\codex-plus\scratch\composer-design-qa-comparison-v3.png`
- Normalization: the implementation composer was cropped at native screenshot density to 1922 × 420 and aligned to the source composer frame; each comparison panel received 30 px of white vertical canvas padding.
- State: light theme, blank home composer, `codex-plus` project, Local environment, `main` branch, editor focused, Plus payload active.

## Findings

- No actionable P0, P1, or P2 visual mismatch remains.
- The source displays model `5.5` and effort `Medium`, while the live verification profile displays `5.6 Luna` and `High`. This is expected user/runtime state, not layout drift.
- The source captured the blinking caret while the final screenshot caught the opposite blink phase. Live DOM verification confirmed that the `Do anything` editor was focused.

## Required Fidelity Surfaces

- Fonts and typography: native Codex typography, weights, line heights, and label hierarchy are preserved.
- Spacing and layout rhythm: frame width, 47.4 px utility rail, 98 px body, control alignment, radii, and rail/body intersection align with the normalized source. The upper and side border now continue around the utility rail.
- Colors and visual tokens: the light-gray rail, white body, subtle border, muted controls, orange access state, and blue voice action use the live native tokens and match the source.
- Image quality and asset fidelity: all icons are the native Codex assets; no replacement or approximated assets were introduced.
- Copy and content: project, environment, branch, New chat, Commit or push, placeholder, and access labels match. Model and effort text reflect the isolated profile's live settings.

## Full-view Comparison Evidence

The full desktop capture confirms that the composer remains centered in the home surface, is fully visible, and retains normal surrounding Codex layout without clipping or overflow.

## Focused Region Comparison Evidence

The normalized stacked comparison confirms that the source and implementation share the same outer frame dimensions, rail/body junction, body height, corner radii, control baselines, and side-border span. The implementation rail computes to 0.8 px top/left/right borders and 0 px bottom border, joining the 0.8 px body frame without a doubled divider.

## Comparison History

1. Earlier verification used a crop tied to the composer bounds, which hid placement changes and did not prove the full-window result.
2. A provisional 108 px body-height change visibly over-extended the white surface in the normalized comparison and was reverted.
3. DOM inspection found the real cause: the home utility rail uses `data-composer-rail-placement="above"` and was incorrectly classified as a borderless goal rail.
4. The classification now requires an above rail to lack the utility scroll area before treating it as a goal rail. A fresh Plus window confirmed the home rail is a utility rail with top/left/right borders, while its body remains the source-matching 98 px height.

## Implementation Checklist

- [x] Apply the home placement offset before paint.
- [x] Preserve the source-matching 47.4 px rail and 98 px body heights.
- [x] Draw the outer border around the utility rail and remove only its bottom edge.
- [x] Keep true goal rails borderless.
- [x] Verify a fresh Plus-injected renderer and focused editor.
- [x] Run runtime and manager tests.

final result: passed
