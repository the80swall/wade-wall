-- Wade's poster wall. Lives in the poster-wall Supabase project, fully separate tables (ww_*).
create table public.ww_walls (
  id bigserial primary key,
  slug text not null unique,
  name text not null,
  cols int not null default 8 check (cols between 1 and 30),
  rows int not null default 7 check (rows between 1 and 30),
  poster_w numeric not null default 8,
  poster_h numeric not null default 12,
  gap numeric not null default 0.5 check (gap >= 0 and gap <= 6),
  wall_w numeric,
  wall_h numeric,
  auto_sort boolean not null default true,
  photo_url text,
  corners jsonb,
  edit_key text not null default encode(extensions.gen_random_bytes(9), 'hex'),
  created_at timestamptz not null default now()
);
create table public.ww_posters (
  id bigserial primary key,
  wall_id bigint not null references public.ww_walls(id) on delete cascade,
  tmdb_id int not null,
  title text not null,
  release_date date,
  poster_path text,
  pos int,
  added_by text,
  created_at timestamptz not null default now(),
  unique (wall_id, tmdb_id)
);
create index ww_posters_wall_idx on public.ww_posters (wall_id);
alter table public.ww_walls enable row level security;
alter table public.ww_posters enable row level security;
create policy ww_walls_read on public.ww_walls for select to anon, authenticated using (true);
create policy ww_posters_read on public.ww_posters for select to anon, authenticated using (true);
revoke all on public.ww_walls from anon, authenticated;
revoke all on public.ww_posters from anon, authenticated;
grant select (id, slug, name, cols, rows, poster_w, poster_h, gap, wall_w, wall_h, auto_sort, photo_url, corners, created_at) on public.ww_walls to anon, authenticated;
grant select on public.ww_posters to anon, authenticated;

create function public.ww_wall_for(p_slug text, p_key text)
returns public.ww_walls language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  select * into w from public.ww_walls where slug = p_slug;
  if w.id is null then raise exception 'Wall not found'; end if;
  if p_key is null or p_key <> w.edit_key then raise exception 'This link is view-only'; end if;
  return w;
end $$;
revoke execute on function public.ww_wall_for(text, text) from public, anon, authenticated;

create function public.ww_check_key(p_slug text, p_key text)
returns boolean language sql security definer set search_path = public stable as $$
  select exists (select 1 from public.ww_walls where slug = p_slug and edit_key = p_key);
$$;

create function public.ww_add(p_slug text, p_key text, p_movie jsonb, p_by text default null)
returns public.ww_posters language plpgsql security definer set search_path = public as $$
declare w public.ww_walls; r public.ww_posters; v_pos int; n int;
begin
  w := public.ww_wall_for(p_slug, p_key);
  if exists (select 1 from public.ww_posters where wall_id = w.id and tmdb_id = (p_movie->>'tmdb_id')::int) then
    raise exception '% is already on the wall', p_movie->>'title';
  end if;
  select count(*) into n from public.ww_posters where wall_id = w.id;
  if n >= 200 then raise exception 'Too many posters'; end if;
  if not w.auto_sort then
    select min(s) into v_pos from generate_series(0, w.cols * w.rows - 1) s
      where not exists (select 1 from public.ww_posters p where p.wall_id = w.id and p.pos = s);
  end if;
  insert into public.ww_posters (wall_id, tmdb_id, title, release_date, poster_path, pos, added_by)
  values (w.id, (p_movie->>'tmdb_id')::int, left(p_movie->>'title', 200),
          nullif(p_movie->>'release_date', '')::date, nullif(p_movie->>'poster_path', ''),
          v_pos, nullif(left(trim(p_by), 30), ''))
  returning * into r;
  return r;
end $$;

create function public.ww_remove(p_slug text, p_key text, p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  delete from public.ww_posters where id = p_id and wall_id = w.id;
end $$;

-- p_layout: [{"id":1,"pos":0}, ...]; pos null = on deck
create function public.ww_set_layout(p_slug text, p_key text, p_layout jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  update public.ww_posters p set pos = null where p.wall_id = w.id;
  update public.ww_posters p set pos = (e->>'pos')::int
    from jsonb_array_elements(p_layout) e
    where p.wall_id = w.id and p.id = (e->>'id')::bigint
      and (e->>'pos') is not null and (e->>'pos')::int between 0 and w.cols * w.rows - 1;
  update public.ww_walls set auto_sort = false where id = w.id;
end $$;

create function public.ww_set_auto(p_slug text, p_key text)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  update public.ww_posters set pos = null where wall_id = w.id;
  update public.ww_walls set auto_sort = true where id = w.id;
end $$;

create function public.ww_set_size(p_slug text, p_key text, p_cols int, p_rows int, p_gap numeric, p_poster_w numeric, p_poster_h numeric, p_wall_w numeric default null, p_wall_h numeric default null)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  update public.ww_walls set cols = least(30, greatest(1, p_cols)), rows = least(30, greatest(1, p_rows)),
    gap = least(6, greatest(0, p_gap)), poster_w = least(60, greatest(1, p_poster_w)), poster_h = least(60, greatest(1, p_poster_h)),
    wall_w = nullif(least(1200, greatest(0, p_wall_w)), 0), wall_h = nullif(least(1200, greatest(0, p_wall_h)), 0)
  where id = w.id;
  update public.ww_posters set pos = null where wall_id = w.id and pos >= least(30, greatest(1, p_cols)) * least(30, greatest(1, p_rows));
end $$;

grant execute on function public.ww_check_key(text,text), public.ww_add(text,text,jsonb,text),
  public.ww_remove(text,text,bigint), public.ww_set_layout(text,text,jsonb),
  public.ww_set_auto(text,text), public.ww_set_size(text,text,int,int,numeric,numeric,numeric,numeric,numeric) to anon, authenticated;

insert into public.ww_walls (slug, name) values ('wade', 'Wade''s Poster Wall');

-- 2026-12-11: rows/cols are computed from the wall size, gap and borders (border_x = each side, border_y = top and bottom).
alter table public.ww_walls add column if not exists border_x numeric, add column if not exists border_y numeric;
grant select (border_x, border_y) on public.ww_walls to anon, authenticated;
create or replace function public.ww_set_setup(p_slug text, p_key text, p_cols int, p_rows int, p_gap numeric, p_wall_w numeric, p_wall_h numeric, p_border_x numeric, p_border_y numeric)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  update public.ww_walls set cols = least(30, greatest(1, p_cols)), rows = least(30, greatest(1, p_rows)),
    gap = least(6, greatest(0, p_gap)),
    wall_w = least(1200, greatest(12, p_wall_w)), wall_h = least(1200, greatest(12, p_wall_h)),
    border_x = least(120, greatest(0, p_border_x)), border_y = least(120, greatest(0, p_border_y))
  where id = w.id;
  update public.ww_posters set pos = null where wall_id = w.id and pos >= least(30, greatest(1, p_cols)) * least(30, greatest(1, p_rows));
end $$;
revoke execute on function public.ww_set_setup(text,text,int,int,numeric,numeric,numeric,numeric,numeric) from public;
grant execute on function public.ww_set_setup(text,text,int,int,numeric,numeric,numeric,numeric,numeric) to anon, authenticated;

-- 2026-12-11: poster review. print_path = the poster chosen to print (usually the official one-sheet);
-- the wall shows print_path, falling back to TMDB's default poster_path. alt_path = the runner-up.
-- status: needed (still to download, default for new adds), review, locked, questionable.
alter table public.ww_posters
  add column if not exists print_path text,
  add column if not exists alt_path text,
  add column if not exists status text not null default 'needed';
alter table public.ww_posters add constraint ww_posters_status_chk check (status in ('needed','review','locked','questionable'));
create or replace function public.ww_set_status(p_slug text, p_key text, p_id bigint, p_status text)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  if p_status not in ('needed','review','locked','questionable') then raise exception 'Bad status'; end if;
  update public.ww_posters set status = p_status where id = p_id and wall_id = w.id;
end $$;
create or replace function public.ww_set_print(p_slug text, p_key text, p_id bigint, p_path text)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  if p_path !~ '^/[A-Za-z0-9]+\.(jpg|png)$' then raise exception 'Bad poster path'; end if;
  update public.ww_posters
     set alt_path = case when coalesce(print_path, poster_path) is distinct from p_path then coalesce(print_path, poster_path) else alt_path end,
         print_path = p_path, status = 'review'
   where id = p_id and wall_id = w.id;
end $$;
revoke execute on function public.ww_set_status(text,text,bigint,text), public.ww_set_print(text,text,bigint,text) from public;
grant execute on function public.ww_set_status(text,text,bigint,text), public.ww_set_print(text,text,bigint,text) to anon, authenticated;

-- 2026-12-11: download lock. downloaded_path = the art Nate downloaded to print. While it is set,
-- the poster's art, status and removal are locked (moving it on the wall is still fine).
-- Only the ?cut=1 view (Nate) shows the Downloaded toggle.
alter table public.ww_posters add column if not exists downloaded_path text;
create or replace function public.ww_locked_check(p_wall bigint, p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.ww_posters where id = p_id and wall_id = p_wall and downloaded_path is not null) then
    raise exception 'Already downloaded for printing. Ask Nate to unlock it.';
  end if;
end $$;
revoke execute on function public.ww_locked_check(bigint, bigint) from public, anon, authenticated;
create or replace function public.ww_set_status(p_slug text, p_key text, p_id bigint, p_status text)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  perform public.ww_locked_check(w.id, p_id);
  if p_status not in ('needed','review','locked','questionable') then raise exception 'Bad status'; end if;
  update public.ww_posters set status = p_status where id = p_id and wall_id = w.id;
end $$;
create or replace function public.ww_set_print(p_slug text, p_key text, p_id bigint, p_path text)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  perform public.ww_locked_check(w.id, p_id);
  if p_path !~ '^/[A-Za-z0-9]+\.(jpg|png)$' then raise exception 'Bad poster path'; end if;
  update public.ww_posters
     set alt_path = case when coalesce(print_path, poster_path) is distinct from p_path then coalesce(print_path, poster_path) else alt_path end,
         print_path = p_path, status = 'review'
   where id = p_id and wall_id = w.id;
end $$;
create or replace function public.ww_remove(p_slug text, p_key text, p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  perform public.ww_locked_check(w.id, p_id);
  delete from public.ww_posters where id = p_id and wall_id = w.id;
end $$;
-- p_on true: record the current art as downloaded (and lock the status in); false: unlock.
create or replace function public.ww_set_downloaded(p_slug text, p_key text, p_id bigint, p_on boolean)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  update public.ww_posters
     set downloaded_path = case when p_on then coalesce(print_path, poster_path) end,
         status = case when p_on then 'locked' else status end
   where id = p_id and wall_id = w.id;
end $$;
revoke execute on function public.ww_set_downloaded(text,text,bigint,boolean) from public;
grant execute on function public.ww_set_downloaded(text,text,bigint,boolean) to anon, authenticated;

-- 2027-01-01: print status marks. print_mark: printed (green check), ready (good to print, no mark on the wall),
-- iffy (yellow caution), no (red x). null = the page decides from the image's resolution.
-- Printed posters are locked like downloaded ones. Choosing different art clears the mark.
alter table public.ww_posters
  add column if not exists print_mark text check (print_mark in ('printed','ready','iffy','no')),
  add column if not exists print_note text;
create or replace function public.ww_locked_check(p_wall bigint, p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.ww_posters where id = p_id and wall_id = p_wall and print_mark = 'printed') then
    raise exception 'Already printed. Ask Nate if it needs to change.';
  end if;
  if exists (select 1 from public.ww_posters where id = p_id and wall_id = p_wall and downloaded_path is not null) then
    raise exception 'Already downloaded for printing. Ask Nate to unlock it.';
  end if;
end $$;
create or replace function public.ww_set_print(p_slug text, p_key text, p_id bigint, p_path text)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  perform public.ww_locked_check(w.id, p_id);
  if p_path !~ '^/[A-Za-z0-9]+\.(jpg|png)$' then raise exception 'Bad poster path'; end if;
  update public.ww_posters
     set alt_path = case when coalesce(print_path, poster_path) is distinct from p_path then coalesce(print_path, poster_path) else alt_path end,
         print_path = p_path, status = 'review', print_mark = null, print_note = null
   where id = p_id and wall_id = w.id;
end $$;
create or replace function public.ww_set_mark(p_slug text, p_key text, p_id bigint, p_mark text, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare w public.ww_walls;
begin
  w := public.ww_wall_for(p_slug, p_key);
  if p_mark is not null and p_mark not in ('printed','ready','iffy','no') then raise exception 'Bad mark'; end if;
  update public.ww_posters set print_mark = p_mark, print_note = nullif(left(trim(p_note), 200), '')
   where id = p_id and wall_id = w.id;
end $$;
revoke execute on function public.ww_set_mark(text,text,bigint,text,text) from public;
grant execute on function public.ww_set_mark(text,text,bigint,text,text) to anon, authenticated;
