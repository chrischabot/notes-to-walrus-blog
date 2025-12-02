# macOS App Design Specification

SwiftUI macOS app following Apple Human Interface Guidelines.

## Design Principles

1. **Clarity** - Legible text, clear hierarchy, minimal chrome
2. **Deference** - Subtle backgrounds, system colors, content-first
3. **Depth** - Layered layout with subtle shadows
4. **Consistency** - Standard macOS components and patterns

## Layout Structure

Three-column macOS Notes-style layout:

| Column | Width | Background |
|--------|-------|------------|
| Sidebar (folders) | 260-280px | `#F7F7F9` with vibrancy |
| Notes list | 340-380px | `#FFFFFF` |
| Note editor | Flexible, max 740px | `#FFFFFF` |

**Spacing grid**: 8pt base (4, 8, 12, 16, 24, 32px)

## Window & Toolbar

### Traffic Light Buttons
- Close: `#FF5F57`, Minimize: `#FEBC2E`, Maximize: `#28C840`
- Diameter: 12px, spacing: 8px, left margin: 12px

### Toolbar
- Height: 56-60px
- Background: `#F9F9FA` with vibrancy (92-96% opacity)
- Bottom border: 1px `rgba(0,0,0,0.06)`
- Center title: SF Pro Semibold, 15-17px, `#3A3A3C`

### Toolbar Icons
- Size: 15-18px
- Color: `#6E6E73` default, `#1C1C1E` hover
- Padding between: 10-16px
- Hit target: 44x44px minimum

## Sidebar

- Left padding: 20px
- Item height: 26-32px
- Section headers: SF Pro Semibold, 12-13px, `#6E6E73`
- Icon size: 16-18px, 8px from text
- Hover: slightly darker background (vibrancy)

## Notes List

### Row Dimensions
- Height: 56-64px
- Padding: 18-20px left, 16px right, 6-8px vertical

### Typography
- Title: SF Pro Semibold, 15-16px, `#1C1C1E`
- Preview: SF Pro Regular, 13-14px, `#6E6E73`, truncated
- Timestamp: SF Pro Regular, 12px, `#6E6E73`, right-aligned

### Selected Row
- Background: `#FCEFC2` (Notes yellow)
- Border radius: 6-8px
- Left accent bar: 4px `#E9D79F`
- Transition: 120-180ms

### Dividers
- Color: `#D4D4D6` at 30% opacity
- Thickness: 0.5-1px

## Note Editor

### Header
- Date: SF Pro Regular, 13-14px, `#6E6E73`
- Title: SF Pro Bold, 24-28px, `#1C1C1E`
- Top padding: 24px
- Spacing after date: 8px

### Body
- Max width: 680-740px
- Side padding: 40px
- Paragraph spacing: 8-12px
- List indent: 20-24px

## Colors

| Element | Value |
|---------|-------|
| Primary background | `#F5F5F7` |
| Sidebar | `#F7F7F9` |
| Editor | `#FFFFFF` |
| Primary text | `#1C1C1E` |
| Secondary text | `#6E6E73` |
| Tertiary text | `#A0A0A5` |
| Icon tint | `#6F7278` |
| Link | `#0A84FF` |
| Selected row | `#FCEFC2` |

## SF Symbols

| Function | Symbol |
|----------|--------|
| Formatting | `textformat` |
| Checklist | `checklist` |
| Share | `square.and.arrow.up` |
| More | `ellipsis.circle` |
| Search | `magnifyingglass` |
| Folders | `folder`, `folder.fill` |
| Notes | `note.text` |
| Tags | `tag` |

## Interactions

- **Hover**: Slight background darkening
- **Selection**: Animate to yellow over 120-180ms
- **Scrolling**: Standard macOS inertial, independent scroll views
- **Keyboard**: Arrow keys for selection, Cmd+F for search
- **Pointer**: Hand cursor for clickable, I-beam for text

## Accessibility

- Support Dynamic Type
- VoiceOver labels on all interactive elements
- Respect Reduce Motion (use crossfades instead of transitions)
- Minimum 44x44px touch/click targets

## Tags (if used)

- Background: `#E5E5EA`
- Text: `#3A3A3C`
- Padding: 6px vertical, 10px horizontal
- Border radius: 8-10px
