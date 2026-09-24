---
name: Andean Urban Mobility
colors:
  surface: '#f9f9ff'
  surface-dim: '#d9d9e0'
  surface-bright: '#f9f9ff'
  surface-container-lowest: '#ffffff'
  surface-container-low: '#f3f3fa'
  surface-container: '#ededf4'
  surface-container-high: '#e8e7ef'
  surface-container-highest: '#e2e2e9'
  on-surface: '#1a1b21'
  on-surface-variant: '#5a4139'
  inverse-surface: '#2e3036'
  inverse-on-surface: '#f0f0f7'
  outline: '#8e7067'
  outline-variant: '#e3bfb4'
  surface-tint: '#ad3300'
  primary: '#a93200'
  on-primary: '#ffffff'
  primary-container: '#d14307'
  on-primary-container: '#fffbff'
  inverse-primary: '#ffb59e'
  secondary: '#b9100b'
  on-secondary: '#ffffff'
  secondary-container: '#dd3022'
  on-secondary-container: '#fffbff'
  tertiary: '#006953'
  on-tertiary: '#ffffff'
  tertiary-container: '#1f836b'
  on-tertiary-container: '#f5fff9'
  error: '#ba1a1a'
  on-error: '#ffffff'
  error-container: '#ffdad6'
  on-error-container: '#93000a'
  primary-fixed: '#ffdbd0'
  primary-fixed-dim: '#ffb59e'
  on-primary-fixed: '#390b00'
  on-primary-fixed-variant: '#842500'
  secondary-fixed: '#ffdad5'
  secondary-fixed-dim: '#ffb4a8'
  on-secondary-fixed: '#410000'
  on-secondary-fixed-variant: '#930002'
  tertiary-fixed: '#99f4d6'
  tertiary-fixed-dim: '#7cd7bb'
  on-tertiary-fixed: '#002018'
  on-tertiary-fixed-variant: '#005140'
  background: '#f9f9ff'
  on-background: '#1a1b21'
  surface-variant: '#e2e2e9'
typography:
  headline-xl:
    fontFamily: Plus Jakarta Sans
    fontSize: 36px
    fontWeight: '800'
    lineHeight: 44px
  headline-xl-mobile:
    fontFamily: Plus Jakarta Sans
    fontSize: 28px
    fontWeight: '800'
    lineHeight: 36px
  headline-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 24px
    fontWeight: '700'
    lineHeight: 32px
  headline-md:
    fontFamily: Plus Jakarta Sans
    fontSize: 20px
    fontWeight: '700'
    lineHeight: 28px
  price-display:
    fontFamily: Plus Jakarta Sans
    fontSize: 32px
    fontWeight: '800'
    lineHeight: 36px
    letterSpacing: -0.02em
  price-display-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 22px
    fontWeight: '700'
    lineHeight: 26px
    letterSpacing: -0.01em
  body-lg:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '500'
    lineHeight: 24px
  body-md:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
  body-sm:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
  label-lg:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '600'
    lineHeight: 20px
    letterSpacing: 0.01em
  label-md:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '600'
    lineHeight: 16px
    letterSpacing: 0.02em
  label-sm:
    fontFamily: Inter
    fontSize: 11px
    fontWeight: '600'
    lineHeight: 14px
    letterSpacing: 0.03em
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 1rem
  margin: 1rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 0.75rem
  space-lg: 1rem
  space-xl: 1.5rem
---

## Brand & Style
The design system caters to agile urban transport in Huamanga, Ayacucho, connecting passengers and motorcycle drivers through rapid fare bidding. The brand identity balances high-velocity utility with local trust, safety, and straightforward legibility under intense daylight conditions.

The visual aesthetic is modern and strictly minimalist:
- Generous functional whitespace ensures one-handed mobile interactions without cognitive overload while walking or waiting on city corners.
- Surfaces avoid dense drop shadows, heavy skeuomorphism, and complex gradients in favor of crisp delineation, solid flat fills, and hairline structural borders.
- Tactile affordances prioritize large hit areas (minimum 48dp height) with consistent 14px curvature across actionable buttons, ensuring rapid tapping on moving vehicles or during quick pedestrian halts.

## Colors
The color palette serves clear operational functions in high-pace street situations:

- **Primary (`#D9480F`)**: Dedicated exclusively to forward actions, primary CTAs, bid submissions, and ride confirmations. Always paired with pure white text (`#FFFFFF`) for maximum contrast ratio.
- **Secondary (`#D92D20`)**: Brand mark anchor and identity touchpoints.
- **SOS & Critical Alert (`#DC2626`)**: Reserved for safety triggers, active ride emergency toggles, and fatal network interruptions.
- **Success & Value Guidance (`#0E7A62`)**: Highlights recommended fare baselines, driver acceptance, and verified identification badges.
- **Warning Notice (`#FFF1C2`)**: Warm, low-saturation yellow background for negotiation counter-offers and traffic alerts, paired strictly with primary text (`#15171C`) for readable notice containers.
- **Neutrals & Surfaces**:
  - Primary text: `#15171C` (high-legibility dark carbon).
  - Secondary/metadata text: `#6B7280` (neutral mid-gray).
  - Base canvas: `#FFFFFF`.
  - Secondary grouping canvas / bottom sheets: `#F3F5F7`.
  - Structural hairline borders: `#E5E7EB`.

## Typography
The typographic hierarchy prioritizes geometric authority for destination headers and monetary values, paired with utilitarian, neutral letterforms for reading data fields.

- **Headlines & Prices (Plus Jakarta Sans)**: Used in Bold and Extra-Bold weights. Price amounts are deliberately oversized (`price-display`, `price-display-sm`) with tighter letter spacing to create rapid, unmissable monetary anchors during bidding.
- **Interface & Operational Text (Inter)**: Handles route steps, driver specifications, input states, and regulatory disclaimers. Regular (400) provides readable density, Medium (500) separates route stops, and Semi-Bold (600) drives button labels and chip targets.

## Layout & Spacing
The layout model is mobile-first, adhering to an edge-to-edge interactive map layer overlaid with dynamic sheet containers:

- **Canvas & Screen Margins**: Main outer viewport gutters adhere strictly to `16px` (`margin: 1rem`), preventing UI elements from crowding physical device edges or camera cuts.
- **Component Padding Scale**:
  - `space-xs` (4px): Micro-spacing between icon indicators and auxiliary status pips.
  - `space-sm` (8px): Internal gap inside compact input badges, pills, and fare adjustment steps (`- S/ 0.50 +`).
  - `space-md` (12px): Standard gap between sequential list items and vertical stacked bidding cards.
  - `space-lg` (16px): Internal container padding for sheets, cards, and modal bodies.
  - `space-xl` (24px): Structural section splits separating ride parameter forms from primary submission triggers.
- **Responsiveness**: Bottom sheets adapt up to tablet sizes (max-width `540px` centered), while retaining full viewport width spanning on devices below `600px`.

## Elevation & Depth
In line with the flat, modern, minimalist approach, depth is defined by tonal containment and subtle boundary lines rather than diffuse drop shadows.

- **Surface Levels**:
  - **Base Map / Ground**: Native map canvas with muted map markers.
  - **Level 1 (Card/Container Surfaces)**: Solid `#FFFFFF` enclosed by a 1px border of `#E5E7EB`.
  - **Level 2 (Active Sheets & Floating Panels)**: Solid `#FFFFFF` resting on `#F3F5F7` backdrop trays. Uses an ultra-light ambient boundary: `0px 4px 16px rgba(0, 0, 0, 0.04)`.
  - **Floating Controls (GPS, SOS, Back Buttons)**: Crisp circular `#FFFFFF` containers with 1px `#E5E7EB` border and subtle `0px 2px 8px rgba(0, 0, 0, 0.06)` boundary to separate from active street layers.

## Shapes
Geometry is standardized around controlled curvatures that maintain clean structural alignment:

- **Buttons & Input Enclosures**: Strictly curved to a uniform `14px` border radius (`0.875rem`), fulfilling tactile clarity while retaining a modern silhouette.
- **Floating Sheets & Modal Bottom Drawers**: Top-left and top-right radii set to `20px` to indicate pull-up behavior.
- **Counter Tags & Small Filter Chips**: Standardized at `8px` or fully rounded pill styles where instant dismissability is needed.
- **Brand Mark Enclosure**: A balanced `12px` rounded square enclosing the central white lettermark.

## Components

### Buttons
- **Primary Action (Confirm / Bid / Accept)**:
  - Height: Minimum `48px` (preferred `52px` on bottom sheets).
  - Background: `#D9480F`, text: `#FFFFFF`, weight: `600`.
  - Radius: Exactly `14px`. Border: None.
- **Secondary / Counter-Offer**:
  - Height: `48px`.
  - Background: `#FFFFFF`, border: `1.5px solid #D9480F`, text: `#D9480F`, weight: `600`.
- **Destructive / SOS**:
  - Height: `48px`.
  - Background: `#DC2626`, text: `#FFFFFF`, radius: `14px`.
- **Stepping Counters (`+` / `-` Fare Buttons)**:
  - Square form factor: `44px` x `44px` or `48px` x `48px`.
  - Background: `#F3F5F7`, text: `#15171C`, border: `1px solid #E5E7EB`, radius: `12px`.

### Input Fields (Pick-up, Drop-off, Fare)
- Minimum height `50px`.
- Inactive state: Background `#FFFFFF`, border `1px solid #E5E7EB`, text `#15171C`, placeholder `#6B7280`.
- Active focus state: Border `1.5px solid #D9480F`, background `#FFFFFF`.
- Leading icons: Outlined Material Symbols style (e.g., green dot for origin, orange pin for destination).

### Driver Offer Cards (Bidding Feed)
- Container: Background `#FFFFFF`, border `1px solid #E5E7EB`, radius `14px`, padding `16px`.
- Price display: Anchored top-right or adjacent to the CTA, rendered with `price-display-sm` in `#15171C`.
- ETA & Distance: Small badge with `#F3F5F7` background, `#15171C` text, and `label-sm` weight.
- Quick Accept: Right-aligned orange button `#D9480F` (`40px` to `48px` height) with white text.

### Info Banners & Price Recommendation
- **Recommended Fare Chip**:
  - Background: Pure white `#FFFFFF`, border: `1px solid #0E7A62`, text: `#0E7A62`. Includes a clean micro-check or trend indicator.
- **Advisory / Negotiation Alert**:
  - Background: `#FFF1C2`, border: `1px solid #FFE082`, text: `#15171C`, radius: `12px`, padding `12px 14px`.

### Lists & Dividers
- Full-width dividers between route items use 1px `#E5E7EB`.
- List tiles maintain standard `48px` touch targets with secondary helper text in `#6B7280`.