# Lamina — Flutter Design & Implementation Specification v1.0

Status: **Approved design direction**, not a statement that the screens are implemented.

## 1. Project context

Lamina is a bilingual Arabic-first botanical exploration and educational app with a Saudi-local discovery focus. Flutter frontend is planned; an existing FastAPI + PostgreSQL backend is operational. Do not change `backend/`, `database/`, secrets, migrations, or Git history as part of the first UI task.

**Visual reference:** `docs/design/lamina_home_reference.webp` (the first chosen home screen). It still guides color and type; the pages now follow section 4.A. Reproduce its underlying visual language rather than decorative alternative concepts. This screenshot is a visual reference, **not** a source of verified plant photos or scientific facts.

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
| photoShade | `#14160F` | dark shade behind text on photos |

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

### A. Home — a walk across Saudi lands

Home is a vertical walk through five full-screen lands, from east to west: sands, plains, valleys, mountains, coasts. This replaces the first Home design and its "no hero banner" rule.

1. Top row over the photo: Lamina wordmark, account menu when signed in, language toggle.
2. The first land also holds the heading **ماذا تود أن تكتشف اليوم؟**, the plant-name search field and the photo-identification button.
3. Each land shows its photo, name, a short line about where it is, the photo credit, a row of its plants and **عرض الكل**, which opens the full list for that land.
4. While scrolling, the next land slides over the current one behind a ridge line drawn from its own terrain.
5. A fixed strip at the bottom shows the terrain profile from the Gulf side to the Red Sea. A leaf marks the current land, and tapping a name goes to it. The strip runs right to left in both languages because it follows the map, not the text.
6. With reduced motion, photos stay still and the strip jumps instead of scrolling.

Every other page opens with a shorter view of one land, built by `LandPage`:

- A photo fills the top of the page, with the title in large white Alexandria over a dark shade and the photo credit under it. The page then rises in front of the photo along that land's ridge line. The photo scrolls slower than the page, or stays with it when motion is reduced.
- Explore shows the valleys, Traits the coasts, Learn the mountains, photo identification the plains and the account pages the sands. They reuse the five photos of Home, so no page adds a new download.
- Plants and lands appear as `PhotoTile`: the photo fills the tile and the name sits on it.
- On pages without the bottom bar, back and language stay at the top. After the photo scrolls away they sit on ivory next to the page title.

### B. Explore — balanced

The search field sits in the photo, with the same light gold photo-identification button beside it as on Home. Search by plant name, optional type chips only when supported by the data, responsive plant-card grid, loading/empty/error states and tap-through to plant details. No fake result counts; use actual API count. On absent images use an elegant leaf placeholder rather than an unrelated plant picture.

### C. Trait Search — balanced

Show user-friendly selections generated from `GET /plants/traits/options?lang=ar|en`. Leaf color, flower color, leaf shape and plant type are chips. The land (`habitat`) comes first as photos, and the chosen land becomes the photo of the page. Other trait options in concept artwork are **future ideas**, not guaranteed API fields. Allow unspecified values, reset all, and submit selection to the trait-search endpoint. Explain if no matches. Show results from the backend, not manually invented matches.

### D. Results — balanced

Show selected filters as removable chips; actual matching count; two-column image cards on normal mobile widths (adapt on small screens); clear empty/loading/error states; navigate to details. Sorting and bookmarking are future functionality unless genuinely implemented.

### E. Plant Details — airy/spacious

The plant's own photo, or the leaf placeholder, fills two thirds of the screen and is cut by the ridge of its land. Over it: the common name in large type, its other name, the italic Latin name and the family. Below: description, toxicity in a warm yellow panel, traits, photos of its lands that open each land's page, habitat, seasons, uses and care, **only when data exists and is usable**. Regional records, sources and the photo credit are collapsible at the end. Label missing information respectfully. Do not assert Saudi native/endemic or regional occurrence on the basis of `TEST_DATA` sample records. Avoid fake image galleries if `images: []`.

### F. Learn — educational design, planned

Topical modules (botany basics, care, Saudi environments), short verified articles. Show a polished but unmistakable **coming soon** state until content endpoints and reviewed articles are available; do not fabricate facts and cite scientific content when added.

### G. Saudi Plants — local discovery, planned

Can initially use a filtered/curated verified subset only if data supports it. Region-based distribution, maps, and counts require validated occurrence records; otherwise keep a planned-state screen and a route back to catalog.

### H. Daily Plant Fact — planned API-backed feature

Warm yellow informational panel, placed when the feature is built, and a dedicated detail view. Use verified bilingual facts, a source link/citation and consistent daily rotation based on `Asia/Riyadh` calendar date once a backend endpoint exists. Avoid changing the fact on every rebuild. **Backend endpoint does not yet exist**, so Home does not mention it.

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
- Home as described in section 4.A, with routing to minimal truthful destination states where functionality is not connected.
- Widget tests, `flutter analyze`, `flutter test`, and a README documenting startup.
- Do not modify backend/database; do not commit/push without instruction.

**Milestone 2: API-connected discovery**
- Actual Explore/search, Trait Search, Results, Plant Details; integrate endpoints; error/empty/loading states; no scientific fabrications.

**Milestone 3: Educational features**
- Once curated bilingual content and API are ready: Daily Fact, Learn, Saudi Plants. Extend to image/text identification later when validated services exist.

## 7. Definition of done for Milestone 1

- Arabic launches by default; English toggles correctly.
- Home follows section 4.A; responsive without overflow at narrow and wide sizes.
- Color and typography theme tokens centralized.
- Navigation works and labels aren't deceptive.
- No missing placeholder photos disguised as real catalog photos; test data clearly identified in developer-only examples.
- `flutter analyze` + `flutter test` pass if SDK available; disclose blockers otherwise.
- Codex reports files created, test results, how to run, and outstanding API connections.

## 8. Approved reference materials

`docs/design/lamina_home_reference.webp` is the first reference for color and type. Pages now follow section 4.A. Other generated page concepts are inspiration only; respect the chosen home style, not decorative gradients, excessive leaf ornaments, fake images or questionable botanical captions.
