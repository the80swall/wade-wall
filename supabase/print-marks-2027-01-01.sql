-- First print status marks for Wade's wall, from the completed print folder (57 large prints as of 2026-12-31).
-- Run after the 2027-01-01 block in schema.sql.
begin;
create table if not exists public.ww_posters_bak_20270101 as select * from public.ww_posters;
create table if not exists public.ww_walls_bak_20270101 as select * from public.ww_walls;
alter table public.ww_posters_bak_20270101 enable row level security;
alter table public.ww_walls_bak_20270101 enable row level security;
revoke all on public.ww_posters_bak_20270101, public.ww_walls_bak_20270101 from anon, authenticated;

with w as (select id from public.ww_walls where slug = 'wade'),
left_to_print(title, mark, note) as (values
  ('Caddyshack', 'ready', 'Still marked questionable. Lock it in if you want it printed'),
  ('Conan the Barbarian', 'ready', 'Still marked questionable. Lock it in if you want it printed'),
  ('Monty Python and the Holy Grail', 'iffy', 'Looks enlarged from a small copy, so edges and small text are soft'),
  ('Sixteen Candles', 'ready', 'Still marked questionable. Lock it in if you want it printed'),
  ('Pitch Black', 'ready', 'Still to review. Lock it in if you want it printed'),
  ('The Sixth Sense', 'iffy', 'Looks enlarged from a small copy, so the small credits are rough'),
  ('Raising Arizona', 'iffy', 'Sharpest copy found is 1722 × 2586, about 164 dpi'),
  ('Tommy Boy', 'no', 'This copy is only 1000 × 1500. The bigger one is missing the names and credits')
)
update public.ww_posters p
   set print_mark = coalesce(l.mark, 'printed'), print_note = l.note
  from public.ww_posters q left join left_to_print l on l.title = q.title
 where q.id = p.id and p.wall_id = (select id from w);
commit;
