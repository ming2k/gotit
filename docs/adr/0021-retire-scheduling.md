# ADR-0021: Retire background scheduling

- **Status**: Accepted
- **Date**: 2026-12-21
- **Amends**: [ADR-0018](0018-decoupled-tests-and-minimalist-review.md)

## Context

The Review screen uses the latest graded practice answers and explicit stars. After the removal of the Due queue, practice still calculated and persisted a rating on every graded answer. No screen used the schedule.

## Decision

Remove the scheduling service, state, repository and practice rating write. Database version 3 drops `srs_reviews` and its indexes. Fresh installs omit them. The [database migration](../explanation/database-design.md) also runs on staged copies of older backups.

## Consequences

Upgrading permanently discards scheduling data. Existing backup archives remain unchanged. Practice answers, stars, session positions, test snapshots and AI history stay independent of the removed table. Review membership remains defined by `ReviewRepository`.
