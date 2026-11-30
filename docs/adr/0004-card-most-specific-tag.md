# 0004: A card stores only its most specific tag

- **Status:** Accepted
- **Date:** 2026-11-29

## Context
The spec says a card has "a tag and an optional sub-tag", while the data model
has a single `cards.tag_id` and tags form an arbitrary-depth tree.

## Decision
`cards.tag_id` (and `card_templates.tag_id`) points at the **most specific** tag
the user picked: a top-level tag, or a sub-tag at any depth. The top-level tag
and the full path (Study › Coding › Algorithms) are derived by walking
`parent_id`. Statistics roll time up the tree.

## Consequences
- No redundant columns that could disagree with each other.
- Prayer stats filter cards whose tag is the Prayer tag or one of its children.

## Rejected
- **`tag_id` + `sub_tag_id` columns:** only supports two levels and can become
  inconsistent (sub-tag not under tag).
