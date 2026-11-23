---
description: "Create or update a tracked project note in $OBSIDIAN_VAULT/Projects/, or move it across its lifecycle (pending → progressing → completed → shelved)."
---

Create or update a project note in `$OBSIDIAN_VAULT/Projects/` (resolve `$OBSIDIAN_VAULT` from
the environment; default `~/vault`).

If the vault has its own `AGENTS.md`, read it first and follow its conventions. Remember:
**status is the subfolder** (`Pending`/`Progressing`/`Completed`/`Shelved`). **Do not git
commit**. Leave sync to the vault's own mechanism.

Interpret `$ARGUMENTS` and recent context to decide the action:

**Create a new project:**
1. Derive a title and tags from context. Confirm the title if it is ambiguous.
2. Create `Projects/<Status>/<Title>.md` (default `Pending`; `Progressing` when the context
   says that the work is under way) with frontmatter: `title`, `tags`, `created` = today,
   `updated` = today, `status` = matching folder.
3. Body: `> [!summary]` callout, then `## Problem`, `## Proposed Solution`, `## TODO` (use
   `- [ ]`), `## Considerations`. Fill in what is known, and leave stubs for the rest.

**Move or update an existing project:**
1. Find the note under `Projects/**/<name>.md` (match loosely).
2. To change status: **move the file** to the new status folder, and update the `status` and
   `updated` (= today) frontmatter to match.
3. To update content: edit in place, and set `updated` to today.

Always report: the path, the (new) status, and whether it was created or moved.
