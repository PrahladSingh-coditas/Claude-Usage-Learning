# UI primitives, shadcn/ui (FE/src/components/ui/)

| Item | Detail |
|---|---|
| Module ID | UI |
| Path | `FE/src/components/ui/` (plus `FE/components.json` and `FE/src/lib/utils.ts`) |
| Layer | Frontend |
| Roadmap phase | 0 (foundations). Extended as features need more primitives |
| Suggested skills | React, Radix UI, Tailwind, accessibility testing |
| Status | Not started |

## 1. Purpose

UI holds the low-level, unstyled-to-styled building blocks: the shadcn/ui components (copied into the repo, built on Radix primitives), adjusted so that they meet the project's touch-target, focus and accessibility rules. These components know nothing about appointments, visits or alerts. Application-specific components live in `components/shared`.

## 2. Traceability

| Reference | How |
|---|---|
| NFR Usability | 44 px touch targets, large controls suitable for a gate desk |
| NFR Platform | Components work on phone, tablet and desktop |
| Tech plan 3 and 11.2 | shadcn/ui (Radix) for keyboard and screen-reader support, WCAG 2.1 AA, `axe` checks |
| BR-06 | `Input` supports a read-only and disabled look for the calculated expected departure |
| BR-22 | Disabled controls (locked fields after check-in) show a visible disabled state and support a reason hint |

## 3. Dependencies

- **Needs:** STYLE (tokens, `min-h-touch`, focus ring), APP scaffold (alias, ESLint rules).
- **Used by:** SHARED and every feature. No UI component imports from `features/` or from `components/shared`.

## 4. Folder contents

```
FE/components.json            # shadcn config: style, tailwind css path, aliases
FE/src/lib/utils.ts           # cn() = clsx + tailwind-merge (required by shadcn)
FE/src/components/ui/
  button.tsx          input.tsx          textarea.tsx       label.tsx
  checkbox.tsx        switch.tsx         badge.tsx          skeleton.tsx
  select.tsx          form.tsx           time-input.tsx     date-picker.tsx
  calendar.tsx        dialog.tsx         alert-dialog.tsx   sheet.tsx
  popover.tsx         tooltip.tsx        dropdown-menu.tsx  tabs.tsx
  table.tsx           toast.tsx / sonner.tsx (Toaster)
  __tests__/          # one a11y and behaviour test per component
```

## 5. Scope

**In scope**

- The primitives in the list from `FE/MODULE-INTERFACES.md` Section 4: Button, Input, Select, Dialog, Sheet, Tabs, Table, Badge, Toast, Tooltip, Calendar, DatePicker, Form, Skeleton, Switch, Checkbox, Textarea, DropdownMenu, AlertDialog, Popover. Plus `Label` (needed by Form) and `TimeInput` (see 12).
- Touch-target, focus ring, disabled and error styling. Responsive dialog behaviour. Accessibility tests.

**Out of scope**

- Domain components (StatusBadge, ReasonDialog and so on). Those are in SHARED.
- Storybook (not required). A dev-only gallery page is optional (FE-UI-08).
- Dark theme (see STYLE).
- Data tables with sorting and paging logic (features build their own on top of `Table`).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| FE-UI-01 | Initialise shadcn/ui | Run `shadcn init` (style "default" or "new-york", pick one), `components.json` pointing to `src/components/ui`, `src/styles/index.css`, alias `@/components`, `@/lib/utils`. Create `src/lib/utils.ts` with `cn()`. Install `lucide-react` for icons, `class-variance-authority`, `clsx`, `tailwind-merge`. Pin exact Radix package versions in the lock file. Add the ESLint rule that only `src/components/ui/` may import `@radix-ui/*` (config is in FE-APP-02) | `cn('p-2', 'p-4')` returns `p-4`. A trial Button renders with token colours. Lint fails if a feature imports `@radix-ui/react-dialog` directly | FE-APP-01, FE-STYLE-01 | S |
| FE-UI-02 | Base controls: Button, Input, Textarea, Label, Checkbox, Switch, Badge, Skeleton | **Button** variants `default`, `secondary`, `outline`, `ghost`, `destructive`, `link`; sizes `default` (h-11, 44 px), `lg` (h-12, for gate primary actions such as Check in), `sm` (h-9, only for dense TA tables, hit area padded to 44 px via `.touch-target`), `icon` (44 by 44). `loading` prop shows a spinner, sets `aria-busy` and disables the button (prevents double submit). **Input** and **Textarea**: h-11, `text-base` (16 px), border `--input`, visible `aria-invalid` style (red border plus icon is added by Form message, not by colour alone), read-only style differs from disabled. **Checkbox** and **Switch**: 44 px hit area around a 20 to 24 px control. **Badge**: variants map to status tokens, always rendered with children text. **Skeleton**: `aria-hidden`, respects reduced motion | Every control is at least 44 px high in `default` size (asserted by a test on `getBoundingClientRect` in jsdom with Tailwind mocked, or by a Playwright check). Button with `loading` cannot be clicked twice. Tab order and focus ring are visible. `axe` passes | FE-UI-01, FE-STYLE-05 | M |
| FE-UI-03 | Overlays: Dialog, AlertDialog, Sheet, Popover, Tooltip, DropdownMenu | Radix based. **Dialog**: focus trap, Esc closes, focus returns to the trigger, title (`DialogTitle`) and description required (dev-time warning if missing), close button 44 px. Below `sm` (640 px) the dialog is full width, anchored to the bottom or full screen with safe-area padding, so it is usable one-handed on a phone. **AlertDialog**: for destructive confirmations, default focus on the Cancel action. **Sheet**: left side for mobile nav, right side for filters. **Tooltip**: never the only source of essential information (touch devices have no hover). **Popover** and **DropdownMenu**: keyboard navigable, items 44 px high. Scroll lock while open | Dialog opens, traps focus, closes on Esc and returns focus. At 360 px the dialog fits and its primary action is reachable without scrolling when content is short. `axe` passes with a dialog open | FE-UI-02 | M |
| FE-UI-04 | Form primitives: Form, Select | **Form** = shadcn wrapper for React Hook Form: `Form`, `FormField`, `FormItem`, `FormLabel`, `FormControl`, `FormDescription`, `FormMessage`. Wires `id`, `aria-describedby`, `aria-invalid` automatically. `FormMessage` shows the error with an icon and text, `role="alert"` only for submit-time errors (avoid noisy live regions while typing). Required fields show "(required)" text in the label, not only an asterisk. Optional fields say "(optional)". **Select**: Radix select, trigger h-11, items 44 px, keyboard type-ahead; supports `name` and a hidden native input so it works with RHF `Controller` | A form with a required field and a server error shows the message linked to the input (`aria-describedby`). Screen reader reads label, required state and error. Select can be operated by keyboard only | FE-UI-02 | M |
| FE-UI-05 | Calendar and DatePicker | `calendar.tsx` wraps `react-day-picker` using `date-fns` for labels. `date-picker.tsx`: a button that opens a Popover with the Calendar. **The value is a string `YYYY-MM-DD` (an IST calendar date), not a `Date` object**, in both `value` and `onChange`, so the browser time zone cannot shift the date. Props: `value`, `onChange`, `min`, `max` (strings), `disabled`, `id`, `aria-invalid`. Week starts on Monday (assumption, 12). Input is by calendar selection only, with a visible formatted label (`01 Dec 2026` through `lib/time`). Typed dates are not accepted, which keeps a single input path. Month navigation buttons 44 px. Keyboard: arrow keys move days, PageUp and PageDown move months | Selecting 1 Dec in a browser set to `America/New_York` still yields `2026-12-01`. `min` and `max` disable out-of-range days with `aria-disabled`. Keyboard only selection works. `axe` passes | FE-UI-03, TIME (for the label) | M |
| FE-UI-06 | TimeInput | `time-input.tsx`: wraps a native `<input type="time" step="60">`, h-11, 16 px, value is a string `HH:mm` (24 hour, IST wall time, no conversion). Native pickers give the best phone experience. Shows the format hint "24 hour, IST" in the description slot of the Form | Typing or picking 09:05 returns `09:05`. Works in Chromium, Firefox and Safari mobile. Empty value returns `''` | FE-UI-02 | S |
| FE-UI-07 | Display primitives: Table, Tabs, Toast (Toaster) | **Table**: semantic `table`, `thead`, `th scope`, caption slot; wrapper `overflow-x-auto` with a visible focus ring so wide tables scroll on a phone and the scroll area is keyboard reachable (`tabIndex=0`, `role="region"`, `aria-label`). **Tabs**: Radix, 44 px triggers, arrow key navigation. **Toast**: use `sonner` through shadcn's Sonner component, mounted once as `<Toaster/>` in APP. Success and info toasts are polite (`aria-live=polite`), errors assertive. Duration 5 s for success, errors stay until dismissed. Toasts never contain PII (documented rule). Position bottom-center on phones, top-right on desktop | Table at 360 px scrolls horizontally inside its wrapper without scrolling the page. Tabs switch with arrow keys. An error toast is announced by a screen reader (test with `getByRole('alert')` or `status`) | FE-UI-02 | M |
| FE-UI-08 | Accessibility test harness and optional gallery | Add `vitest-axe` (or `jest-axe`) setup to the shared test setup (coordinate with TEST). One test file per component in `components/ui/__tests__/` covering: renders, keyboard operation, `axe` clean, disabled and invalid states. Optional dev-only gallery `src/dev/UiGallery.tsx` available at `/__ui` only when `import.meta.env.DEV`, excluded from production builds, so designers and testers can see all states at 360 and 1280 px | `npm test` runs one `axe` assertion per component. The production bundle has no `UiGallery` code (grep of `dist`) | FE-UI-02 to FE-UI-07, TEST | S |

## 7. Interfaces

Public API of this module: the shadcn component exports, imported by path (`@/components/ui/button`). No barrel file (keeps tree shaking and matches shadcn convention).

| Component | Notable props added or fixed by this project |
|---|---|
| `Button` | `variant`, `size` (`default`, `lg`, `sm`, `icon`), `loading` (disables and sets `aria-busy`), `asChild` |
| `Input`, `Textarea` | Standard attributes. 16 px text. `aria-invalid` styling |
| `DatePicker` | `{ value: string \| undefined; onChange(value: string \| undefined): void; min?: string; max?: string; disabled?: boolean; id?: string; 'aria-invalid'?: boolean }`. Strings are `YYYY-MM-DD` |
| `TimeInput` | `{ value: string; onChange(value: string): void; id?; disabled?; 'aria-invalid'? }`. `HH:mm` |
| `Dialog`, `AlertDialog`, `Sheet` | Standard Radix parts. Title and description required |
| `Form*` | RHF wiring as in shadcn |
| `Toaster` | Mounted once in APP. Calls through `toast.success`, `toast.error`, `toast.info` from `sonner` |
| `Table*` | `Table`, `TableHeader`, `TableBody`, `TableRow`, `TableHead`, `TableCell`, `TableCaption` plus the scroll wrapper |
| `Badge`, `Skeleton`, `Switch`, `Checkbox`, `Select*`, `Tabs*`, `Tooltip*`, `DropdownMenu*`, `Popover*`, `Label` | As in shadcn |

## 8. Rules, validation and edge cases

1. **Touch targets**: default control height 44 px. Anything smaller needs the `.touch-target` hit area.
2. **Focus**: the global `:focus-visible` ring from STYLE is never overridden with `outline-none` unless a replacement ring is applied.
3. **Dialogs on phones**: full width, scrollable body, sticky footer with the primary action. Virtual keyboard must not hide the focused textarea (use `dvh` units, test on iOS Safari).
4. **Dates are strings**: DatePicker and TimeInput exchange plain strings. Conversion to ISO with offset happens only through `lib/time` (`fromISTInput`).
5. **Tooltips** hold only supplementary text. Anything essential (such as why a field is locked) is visible text.
6. **No domain wording** in UI components. Labels come from the caller.
7. **No `dangerouslySetInnerHTML`**, no inline event strings.
8. Upgrading a shadcn component: re-copy, then re-apply the project changes listed in the component's header comment (`// PROJECT CHANGE: ...`). Every customisation carries that comment.

## 9. Security, privacy and audit

- No data handling and no network calls.
- Toast and dialog helpers must not be passed PII by callers (rule enforced by review and documented in the file header).
- No external assets (icons are bundled from `lucide-react`).

## 10. Testing requirements

1. Per component: renders with default props, forwards `ref` and `className`, `axe` clean.
2. Button: `loading` blocks a second click. Keyboard Enter and Space activate. Height at default size is 44 px.
3. Dialog: focus trap, Esc closes, focus restored, title required warning in dev.
4. AlertDialog: initial focus on Cancel.
5. Form: label association, `aria-describedby` points to the message, error announced after submit.
6. Select: open with Enter, choose by type-ahead, value reaches RHF.
7. DatePicker: returns `YYYY-MM-DD` with `TZ=America/New_York` and `TZ=UTC`. `min` and `max` respected. Keyboard navigation. Month boundary (31 Dec to 1 Jan).
8. TimeInput: returns `HH:mm`, clears to `''`.
9. Table: scroll wrapper is focusable and labelled.
10. Toast: error toast is announced and persists until dismissed.
11. Playwright (TEST): dialog at 360 px with virtual keyboard emulation.

## 11. Definition of Done

- [ ] Global DoD in `FE/SPEC.md` Section 6.
- [ ] Every component in the interfaces list exists, is at least 44 px at default size where interactive, and has an `axe` test.
- [ ] Radix imports exist only inside this folder (lint-enforced).
- [ ] All project customisations are marked with `// PROJECT CHANGE:` comments.
- [ ] Gallery (if built) is absent from the production bundle.

## 12. Open items and assumptions

1. **`TimeInput` is an addition.** The interfaces file lists `DatePicker` but no time control, while the appointment form needs date and time fields for interview time and expected arrival (BR-05). Native `type="time"` wrapped as `TimeInput`. Please add it to `FE/MODULE-INTERFACES.md` Section 4. The `Label` and `lib/utils.ts` (`cn`) are also needed by shadcn and are added here.
2. **CSP vs Radix inline styles.** See APP section 12, item 1. Floating components (Popover, Select, Tooltip, Dialog) use inline `style` for positioning.
3. **Toast library**: `sonner` via shadcn is assumed (the interfaces list says "Toast"). The older shadcn `toast` hook is also acceptable if the team prefers; keep the `Toaster` export name.
4. **Week start Monday** and the en-GB style label are assumptions for an India office. Confirm.
5. **Typed date entry** is intentionally not offered (single input path) to avoid ambiguous `DD/MM` versus `MM/DD`. Revisit if TA finds picking far-future dates slow.
6. **Radix `Select` on mobile** is custom (not the native picker). If usability testing on phones shows problems, switch Security-facing selects to native `<select>`.
7. **Storybook** is not used. The optional dev gallery in FE-UI-08 is a lightweight substitute.
