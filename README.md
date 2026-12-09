# The Mattson Movie Poster Wall Builder

Planner for a basement movie poster wall: search movies (TMDB), tap to hang, release-date order by default, drag to rearrange, poster size presets (including a 10.6 × 15.9 in 2:3 large size) that auto-fit the measured wall, sheet-yield math, and a printable install plan.

Live: https://the80swall.github.io/wade-wall/

- Static page, served by GitHub Pages from `main`.
- Data: Supabase project `poster-wall`, tables `ww_walls` / `ww_posters` (separate from the 80s wall's `wall_posters`). Schema in `supabase/schema.sql`.
- Movie search: the existing `tmdb` edge function in that project.
- Edit access: the wall's edit link (`?k=...`). Without it the page is view-only.
