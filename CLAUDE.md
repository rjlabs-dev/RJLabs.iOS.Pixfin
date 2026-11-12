# Pixfin

Multi-metric 2D-cartoon aquarium iOS app. The Composable Architecture (TCA),
Swift 6 (strict concurrency), iOS / watchOS 26, Swift Package Manager, Xcode 26.

## Source of truth - read before coding

The specification is the authority on product behavior, architecture, and the rules
every feature follows. When it answers a question, follow it instead of inventing a
new approach; if it and the code disagree, surface the conflict rather than guessing.

- `README.md`, imported below, is the condensed spec: the rules every session needs.
- The full spec is split across `docs/Features.md` (Part I), `docs/Stack.md` (Part II),
  `docs/Conventions.md` (Part III) and `docs/Marketing.md` (Part IV). They are not
  loaded automatically: **before working in an area, read the relevant sections** (find
  them with grep on the section number or a type name), and put new detail there, not
  in README.

@README.md
