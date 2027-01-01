# The Mattson Movie Poster Wall Builder

Planner for a basement movie poster wall: search movies (TMDB), tap to hang, release-date order by default, drag to rearrange, fixed 10½ × 15¾ in poster size (the acrylic cut size); across and down are computed from the wall size, gap, side border and top/bottom border, sheet-yield math, and a printable install plan.

Live: https://the80swall.github.io/wade-wall/

- Static page, served by GitHub Pages from `main`.
- Data: Supabase project `poster-wall`, tables `ww_walls` / `ww_posters` (separate from the 80s wall's `wall_posters`). Schema in `supabase/schema.sql`.
- Movie search: the existing `tmdb` edge function in that project. Its `images` action lists every English poster for a movie, biggest first.
- Poster review: each poster has a chosen print poster (`print_path`, usually the official one-sheet), an alternate, and a status (still to download, to review, locked, questionable). The **Review** button shows status badges on the wall; with it off the wall looks exactly as it will be hung.
- Print status: green check = printed, yellow caution = iffy resolution, red x = not recommended, no mark = good to print but not printed yet. Saved in `print_mark` / `print_note` (set from the `?cut=1` view); with nothing saved, the image's resolution decides. The count line and the Left to print list show how many alternates are needed.
- Edit access: the wall's edit link (`?k=...`). Without it the page is view-only.
