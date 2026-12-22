# Lamina — Flutter Design & Implementation Specification v1.0

Status: **Approved design direction**, not a statement that the screens are implemented.

## 1. Project context

Lamina is a bilingual Arabic-first botanical exploration and educational app with a Saudi-local discovery focus. Flutter frontend is planned; an existing FastAPI + PostgreSQL backend is operational. Do not change `backend/`, `database/`, secrets, migrations, or Git history as part of the first UI task.

**Primary visual reference:** `docs/design/lamina_home_reference.webp` (the user's chosen home screen screenshot). Reproduce its underlying visual language rather than decorative alternative concepts. This screenshot is a visual reference, **not** a source of verified plant photos or scientific facts.

## 2. Brand and typography

- Character: modern/minimal, friendly, educational, calm, grounded in Saudi nature.
- Suggested tagline: **اكتشف الطبيعة من حولك** / **Discover nature around you**.
- Arabic is the default UI language. Support runtime Arabic/English switch and correct RTL/LTR behavior, including navigation, alignment and mixed Arabic/scientific Latin names.
- Suggested fonts: IBM Plex Sans Arabic and Inter, with suitable openly licensed assets; if not available, use Flutter system fallback without blocking the first build. Do not copy restricted font files into the repository.
- Use meaningful semantics, min 44–48 logical-pixel hit targets, responsive type scaling, sufficient foreground/background contrast, and reduce-motion-friendly interactions.

### Color tokens

| Token | Hex | Purpose |
|---|---|---|
| primaryGreen | `#35765B` | brand, primary buttons, active states |
| softSage | `#DCE9DD` | trait cards and secondary panels |
| sunflowerYellow | `#F4C430` | accent, active markers, select CTA |
| warmYellow | `#F8EAB8` | light yellow educational backgrounds |
| warmIvory | `#F8F9F4` | page background |
| deepText | `#24352E` | main readable text |
| mutedText | `#62776A` | supportive text (verify contrast) |
| surfaceWhite | `#FFFFFF` | cards and inputs |

Use sunflower yellow sparingly with dark text, not white text; the large cards in the screenshot are **pastel yellow**, not saturated yellow. Avoid shadows and illustrations that overpower actual plant photos.

### Layout tokens

- Spacing scale: 4, 8, 12, 16, 24, 32 logical px; page gutters ~16–20 mobile and roomy desktop max-width.
- Radius: 16–20 cards; 12–16 controls; 24+ pills where appropriate.
- Material 3 as foundation, with a consistent theme rather than per-screen styling hacks.
- **Hybrid density:** airy and spacious **Home** and **Plant Details**; practical/balanced **Explore, Trait Search, Search Results**.
- Mobile-first; responsive desktop web layout, including max-width content or adaptable grids; prevent over-wide stretched cards.

## 3. Navigation

Bottom navigation for the first milestone, RTL order visually from right to left: **الرئيسية**, **استكشف**, **الخصائص**, **تعلّم**. Highlight the selected destination subtly using light yellow/sage. Use consistent navigation on primary screens; on detail screens, a back action can take precedence rather than displaying extra nav clutter. For larger widths use an appropriate rail or constrained responsive navigation.

## 4. Screen requirements

### A. Home — airy/spacious, highest priority

Match the screenshot's content hierarchy and restrained visual style:
1. Simple top row: language toggle and Lamina wordmark with small plant icon on yellow disc.
2. Friendly heading **ماذا تود أن تكتشف اليوم؟ 🌻** and concise supporting text.
3. White rounded plant-name search field (opens the Explore/search screen).
4. Two large pastel shortcut tiles: **نباتات السعودية** and **البحث بالخصائص**.
5. **استكشف النباتات** preview: two-column plant cards with photo area, Arabic/English display name and Latin scientific name, and **عرض الكل**.
6. Pale-yellow **معلومة اليوم** panel with clear title, short fact, and **اكتشف المزيد**.
7. Four-item bottom navigation.

**Do not** add a large hero banner that changes the chosen screenshot's layout. The screen should feel spacious through generous gutters and breathing room, without losing the two-column card structure that the user explicitly liked.

### B. Explore — balanced

Search by plant name, optional type chips only when supported by the data, responsive plant-card grid, loading/empty/error states and tap-through to plant details. No fake result counts; use actual API count. On absent images use an elegant leaf placeholder rather than an unrelated plant picture.

### C. Trait Search — balanced

Show user-friendly selections generated from `GET /plants/traits/options?lang=ar|en`. Currently supported option categories in live data include leaf color, flower color, leaf shape and plant type. The examples `habitat` and other trait options in concept artwork are **future ideas**, not guaranteed API fields. Allow unspecified values, reset all, and submit selection to the trait-search endpoint. Explain if no matches. Show results from the backend, not manually invented matches.

### D. Results — balanced

Show selected filters as removable chips; actual matching count; two-column image cards on normal mobile widths (adapt on small screens); clear empty/loading/error states; navigate to details. Sorting and bookmarking are future functionality unless genuinely implemented.

### E. Plant Details — airy/spacious

Large photo area / verified placeholder; Arabic/English common name and italic Latin scientific name; plant family; concise description; collapsible sections for botanical traits, region distribution, habitat, care, and toxicity **only when data exists and is usable**. Label missing information respectfully. Do not assert Saudi native/endemic or regional occurrence on the basis of `TEST_DATA` sample records. Avoid fake image galleries if `images: []`.

### F. Learn — educational design, planned

Topical modules (botany basics, care, Saudi environments), short verified articles. Show a polished but unmistakable **coming soon** state until content endpoints and reviewed articles are available; do not fabricate facts and cite scientific content when added.

### G. Saudi Plants — local discovery, planned

Can initially use a filtered/curated verified subset only if data supports it. Region-based distribution, maps, and counts require validated occurrence records; otherwise keep a planned-state screen and a route back to catalog.

### H. Daily Plant Fact — planned API-backed feature

Warm yellow informational panel on Home and a dedicated detail view. Use verified bilingual facts, a source link/citation and consistent daily rotation based on `Asia/Riyadh` calendar date once a backend endpoint exists. Avoid changing the fact on every rebuild. **Backend endpoint does not yet exist**; first UI milestone may display a clearly labeled development preview or a non-misleading empty/coming-soon state.

### I. Natural-language description and photo identification — later

These are desired future features, not active. Do not display a functioning search CTA without a working backend. No simulated AI identification or confidence scores.

## 5. Existing API contracts to inspect, not assume

Existing FastAPI base URL is configurable (web local default can be `http://127.0.0.1:8000`; on Android emulator/real devices it differs). Do not hardcode one address for all platforms.

- `GET /plants/?lang=ar|en` — plant catalog and name search parameters; **inspect actual OpenAPI schema** before coding query params.
- `GET /plants/search/by-traits?lang=ar|en&...` — trait filter search; inspect accepted filters.
- `GET /plants/traits/options?lang=ar|en` — translated filter choices.
- `GET /plants/{plant_id}?lang=ar|en` — plant detail; images and distributions may be empty/test-only.
- `GET /plants/{plant_id}/traits?lang=ar|en` — translated traits.
- `GET /health` — backend health check.

The current sample database has only a few development plants. Make network code type-safe, tolerant of missing optional fields, and easily testable with mocked responses. Avoid adding mock botanical data as if live. Use a configurable `--dart-define=API_BASE_URL=...` or equivalent.

CORS is opt-in on the existing backend via `LAMINA_CORS_ORIGINS`; only configure allowed local web origin as needed when actually testing in browser. Keep secrets in existing ignored environment files; never commit them.

## 6. Implement in stages

**Milestone 1: UI foundation and Home**
- Confirm Flutter SDK, inspect repository, create `frontend/` only if absent.
- Theme tokens, localization (ARB), reusable components and responsive shell.
- Home matching chosen reference, with routing to minimal truthful destination states where functionality is not connected.
- Widget tests, `flutter analyze`, `flutter test`, and a README documenting startup.
- Do not modify backend/database; do not commit/push without instruction.

**Milestone 2: API-connected discovery**
- Actual Explore/search, Trait Search, Results, Plant Details; integrate endpoints; error/empty/loading states; no scientific fabrications.

**Milestone 3: Educational features**
- Once curated bilingual content and API are ready: Daily Fact, Learn, Saudi Plants. Extend to image/text identification later when validated services exist.

## 7. Definition of done for Milestone 1

- Arabic launches by default; English toggles correctly.
- Home appears visually close to approved screenshot; responsive without overflow at narrow and wide sizes.
- Color and typography theme tokens centralized.
- Navigation works and labels aren't deceptive.
- No missing placeholder photos disguised as real catalog photos; test data clearly identified in developer-only examples.
- `flutter analyze` + `flutter test` pass if SDK available; disclose blockers otherwise.
- Codex reports files created, test results, how to run, and outstanding API connections.

## 8. Approved reference materials

`docs/design/lamina_home_reference.webp` is the highest-priority design reference. Other generated page concepts are inspiration only; respect the chosen home style, not decorative gradients, excessive leaf ornaments, fake images or questionable botanical captions.
