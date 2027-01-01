# Decisions

- **Look**: Design A, a plain list. Calendar has Week and Day; Day is the timeline from design D. Ranks use original crest artwork.
- **Views read plain values, not live database objects**, so importing or deleting can't pull data out from under a screen.
- **One XP ledger**: the brief's separate CompletionEvent is folded into it. Each entry already names its quest date, reason and time, and has a fixed key that stops double awards.
- **Daily bonus**: undoing a priority takes the bonus back. Planning another priority after earning it does not.
- **Sync**: local only, with export and combine. iCloud sync needs a capability this project does not assume a free account has. A Supabase option needs your sign-in and approval.
- **Sample data lives in its own file**, so it can't mix with yours.
- **XP amounts and tier thresholds are still the brief's starting values.** A simulated year gave: light use Diamond I, balanced Champion I, strong Legend.
