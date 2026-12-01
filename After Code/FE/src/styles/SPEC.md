# Styles and design tokens (FE/src/styles/)

| Item | Detail |
|---|---|
| Module ID | STYLE |
| Path | `FE/src/styles/` (plus `FE/tailwind.config.ts` and `FE/postcss.config.js`) |
| Layer | Frontend |
| Roadmap phase | 0 (foundations). Print stylesheet is finished in phase 5 |
| Suggested skills | Tailwind CSS, CSS custom properties, accessibility (WCAG contrast), print CSS |
| Status | Not started |

## 1. Purpose

STYLE defines how the whole application looks: Tailwind configuration, design tokens (colours, spacing, touch targets, focus ring, typography), the status colour set that carries meaning (Scheduled, Inside, Overdue, Completed, Cancelled, Late, Early, On time) and the print stylesheet used by the daily visitor log.

Everything meets WCAG 2.1 AA. Colour is never the only signal. The UI is built for a busy gate desk, so touch targets and text sizes are generous.

## 2. Traceability

| Reference | How |
|---|---|
| NFR Platform | Responsive layout breakpoints, tested at 360, 768 and 1280 px |
| NFR Usability | 44 px touch targets, large status badges, 16 px base text |
| BR-10, BR-26 | Variance colours (On time, Late, Early) |
| BR-33 | Print stylesheet for the daily visitor log |
| Tech plan 11.2 | Touch targets of 44 px or more, mobile-first, `@media print`, accessibility |
| Tech plan 3 | Tailwind CSS + shadcn/ui |

## 3. Dependencies

- **Needs:** nothing except the Vite scaffold (APP FE-APP-01).
- **Used by:** UI (consumes CSS variables), SHARED (status tokens), every feature, REPORT (print styles), TEST (contrast check script).

## 4. Folder contents

```
FE/
  tailwind.config.ts
  postcss.config.js
  scripts/check-contrast.ts      # WCAG contrast check for every token pair
  src/styles/
    index.css                    # @tailwind layers, imports tokens, base, print
    tokens.css                   # CSS variables (:root) for colours, radius, touch size
    base.css                     # element defaults (html, body, headings, focus, forms)
    print.css                    # @media print rules for the daily log
    README.md                    # short usage notes (token names, how to add a status colour)
```

## 5. Scope

**In scope**

- Tailwind config and the token set below. Status colours. Typography. Focus ring. Reduced motion handling. Print stylesheet.
- A contrast check script that fails CI when a text pair drops below 4.5:1 (3:1 for large text and UI borders).

**Out of scope**

- Dark mode. **Decision: not in scope for this release** (`darkMode` is not configured, tokens are light only). Tokens are CSS variables, so a later dark theme only adds a second set of values.
- Component styling (UI and SHARED own it, using these tokens).
- Server-side PDF layout (backend WeasyPrint template). The print stylesheet and the PDF should look alike, but they are separate assets.
- Web fonts. System font stack only (no CDN, works offline on the LAN, CSP friendly).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| FE-STYLE-01 | Tailwind and PostCSS setup | Install Tailwind with PostCSS and autoprefixer. `tailwind.config.ts`: `content: ['./index.html', './src/**/*.{ts,tsx}']`, theme extends colours from CSS variables (shadcn convention `hsl(var(--x))` or direct hex variables, pick one and document), `borderRadius` from `--radius`, `minHeight.touch` and `minWidth.touch` = `var(--touch-min)`, `screens` left at Tailwind defaults (`sm` 640, `md` 768, `lg` 1024, `xl` 1280) with a custom `xs` of 360 px. `src/styles/index.css` imports Tailwind layers, tokens, base and print. `prettier-plugin-tailwindcss` for class order | A page using `bg-background text-foreground` renders with the token colours. Production CSS contains only used classes. `min-h-touch` resolves to 44 px | FE-APP-01 | S |
| FE-STYLE-02 | Colour tokens (neutral, brand, feedback) | Define in `tokens.css` (light only): `--background #ffffff`, `--foreground #111827` (17.7:1), `--muted #f3f4f6`, `--muted-foreground #4b5563` (7.6:1 on white), `--border #d1d5db`, `--input #6b7280` (form control border, 4.8:1 so it meets 3:1 for UI components), `--primary #1d4ed8` with `--primary-foreground #ffffff` (6.7:1), `--destructive #b91c1c` with `--destructive-foreground #ffffff` (6.5:1), `--ring #1d4ed8`, `--radius 0.5rem`. Add `--warning-solid #f59e0b` with `--warning-solid-foreground #451a03` (7.0:1) | Tokens exist and are used by Tailwind. `check-contrast` (FE-STYLE-04) passes for each foreground and background pair | FE-STYLE-01 | S |
| FE-STYLE-03 | Status and variance colour tokens | Define a pair per status (text on tinted background, both AA). Values (contrast computed with the WCAG formula): **scheduled** text `#1e3a8a` on `#dbeafe` (8.5:1); **inside** `#14532d` on `#dcfce7` (8.3:1); **overdue** `#7f1d1d` on `#fee2e2` (8.2:1), plus a solid variant white on `#b91c1c` (6.5:1) for the large, attention-seeking badge and the alert banner; **completed** `#374151` on `#f3f4f6` (9.4:1); **cancelled** `#4b5563` on `#f3f4f6` (6.9:1); variance **on_time** `#14532d` on `#dcfce7` (8.3:1); **late** `#78350f` on `#fef3c7` (8.2:1); **early** `#1e3a8a` on `#dbeafe` (8.5:1). Token names: `--status-<name>-fg`, `--status-<name>-bg`, `--variance-<kind>-fg`, `--variance-<kind>-bg`, `--alert-solid-bg`, `--alert-solid-fg`. Tailwind classes `bg-status-overdue`, `text-status-overdue-fg` and so on. Document the rule: **every status also has an icon and a text label** (the components in SHARED add them, STYLE only supplies colour) | All pairs listed pass 4.5:1. A Storybook-free test page (`/__styles` in dev only, optional) lists swatches for visual review | FE-STYLE-02 | S |
| FE-STYLE-04 | Contrast check script | `scripts/check-contrast.ts` parses `tokens.css`, reads a small manifest of `[fg, bg, minRatio]` pairs (4.5 for text, 3 for UI borders and large text), computes WCAG 2.1 relative luminance contrast and exits non-zero on failure. Run as an npm script `check:contrast` and as a Vitest test | Changing `--muted-foreground` to `#9ca3af` makes the script fail and print the pair and the ratio. Runs in CI lint stage | FE-STYLE-03 | S |
| FE-STYLE-05 | Spacing, touch targets and layout tokens | `--touch-min: 44px`. Utility classes `.touch-target` (min 44 by 44 with the hit area extended by padding for icon-only controls). Page gutter 16 px on mobile (`px-4`), 24 px on `md`, content max width 1280 px for TA screens. Gate screens use full width on phones. Spacing scale is Tailwind default (4 px base). Document a rule: interactive controls on `/gate/*` and in the shell use `min-h-touch`; dense TA tables may use 36 px rows but keep a 44 px hit area for row actions | `min-h-touch` and `.touch-target` exist. Pages at 360 px have a 16 px gutter and no horizontal scroll | FE-STYLE-01 | S |
| FE-STYLE-06 | Typography | System font stack: `ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif`. Base size **16 px** (prevents iOS zoom on input focus; inputs must be at least 16 px). Scale: `text-sm` 14, base 16, `text-lg` 18, `text-xl` 20, `text-2xl` 24, `text-3xl` 30. Line height 1.5 body, 1.25 headings. Tabular numerals (`font-variant-numeric: tabular-nums`) utility for times and counts. Monospace stack for the masked Aadhaar. Headings h1 to h3 styles in `base.css` | No web font requests in the network log. Inputs render at 16 px or more. `tabular-nums` aligns time columns | FE-STYLE-01 | S |
| FE-STYLE-07 | Focus ring, motion and base element styles | `base.css`: `:focus-visible` outline 2 px solid `--ring` with 2 px offset (3:1 or better against adjacent colours), never removed. `@media (prefers-reduced-motion: reduce)` disables transitions and animations except essential ones (the alert banner pulse is replaced by a static border). `html { -webkit-text-size-adjust: 100%; }`. `body` background `--background`. Skip link style (visible on focus). `.sr-only` utility is Tailwind's | Tab key shows a clear ring on every control. With reduced motion on, no animation runs | FE-STYLE-02 | S |
| FE-STYLE-08 | Print stylesheet for the daily log | `print.css` with `@media print`. `@page { size: A4 landscape; margin: 12mm; }`. Hide with `.no-print` (shell header, nav, banner, buttons, filters, toasts). `.print-only` elements are shown only in print (report title "Daily Visitor Log", the IST date, generated-at time, page footer text). Force black text on white, `font-size: 10pt`, remove shadows and backgrounds, keep borders on table cells. Table: `thead { display: table-header-group }` so the header repeats on each page, `tr { break-inside: avoid }`. Status badges print as text with a border (no colour dependence); keep the icon. Links print without URLs. Page margins and the A4 landscape width fit all columns of `DailyLogRow` (interviewee, interviewer, expected and actual arrival, delay, expected and actual departure, status) without truncation | Browser print preview of the REPORT daily-log page shows only the title block and the table, repeats the header row on page 2, and has no cut-off columns at A4 landscape. A fixture with 60 rows paginates cleanly. Checked in Chromium and Firefox | FE-STYLE-03, REPORT (page markup uses `.no-print` and `.print-only`) | M |
| FE-STYLE-09 | Style usage notes | `src/styles/README.md`: token list, how to add a status colour (token, Tailwind mapping, contrast manifest entry, SHARED mapping), print classes, the "no colour-only signal" rule, the touch-target rule | A new developer can add a status colour by following the README. | FE-STYLE-03 | S |

## 7. Interfaces

| Item | Consumer | Meaning |
|---|---|---|
| CSS variables in `tokens.css` | UI, SHARED, features | Single source of colour and sizing |
| Tailwind utilities `bg-status-*`, `text-status-*-fg`, `bg-variance-*`, `text-variance-*-fg`, `bg-alert-solid`, `min-h-touch`, `min-w-touch`, `tabular-nums` | UI, SHARED, features | As named |
| Classes `.no-print`, `.print-only`, `.touch-target` | REPORT, shell, UI | As named |
| `npm run check:contrast` | CI | Fails the pipeline on a contrast regression |

## 8. Rules, validation and edge cases

- Text on tinted backgrounds uses the dark shade from the same hue (the pairs in FE-STYLE-03). Do not put `text-muted-foreground` on a tinted background without a contrast check.
- Never use red and green alone to separate states. Always add text and an icon (done in SHARED).
- Touch targets: 44 by 44 CSS px minimum for buttons, inputs, selects, switches and list row actions on gate screens. Adjacent targets are at least 8 px apart.
- Input font size at least 16 px. Otherwise iOS Safari zooms the page on focus.
- Print: the browser may drop background colours (the user's "background graphics" setting). The print layout must remain readable without them.
- The overdue (solid red) and alert banner colours must work on white and on `--muted`.
- No dark mode. Do not add `dark:` classes.

## 9. Security, privacy and audit

No data handling. CSP: no external stylesheets or fonts. All CSS ships in the bundle. The print page must not print API tokens or URLs with query strings (`a[href]::after` content is disabled).

## 10. Testing requirements

1. `check-contrast` unit test: passes for the committed tokens, fails for a deliberately bad pair (fixture).
2. Visual snapshot (Playwright screenshot) of the status swatch page at 360 and 1280 px, reviewed manually once.
3. Print test (Playwright `page.pdf()` or `emulateMedia({ media: 'print' })`): `.no-print` elements are not visible; the table header is `table-header-group`; computed text colour is black.
4. Reduced-motion test: with `prefers-reduced-motion: reduce` emulated, the banner has no running animation.
5. Manual check on a real phone (iOS Safari and Android Chrome): no zoom on input focus, touch targets comfortable.
6. `axe` colour-contrast rule passes on the swatch page and on three main screens (when features exist).

## 11. Definition of Done

- [ ] Global DoD in `FE/SPEC.md` Section 6.
- [ ] Tokens documented, contrast script in CI, all pairs at or above AA.
- [ ] No web font or CDN requests.
- [ ] Print stylesheet verified in two browsers with a multi-page fixture.
- [ ] README updated.

## 12. Open items and assumptions

1. **Brand colours.** No brand palette was given. The values above are a neutral blue primary. Replace the token values if the company has a brand guide. The contrast check will validate the new values.
2. **Dark mode** is out of scope by decision (see Scope). Not required by the BRD.
3. **System fonts only** is an assumption (no corporate font supplied).
4. **Print paper size** A4 landscape is an assumption for an India office. Confirm with TA and Security.
5. **PDF vs print look.** The server-rendered PDF (WeasyPrint, tech plan 11.2) has its own template. Align its look with this stylesheet when the BE REPORT module is built.
6. **Inline styles and CSP.** See APP section 12, item 1. CSS variables set through inline `style` attributes by Radix depend on that answer.
