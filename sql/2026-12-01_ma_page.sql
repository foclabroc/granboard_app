-- Foclaboard : « Ma page » (v0.6.38). Chaque fléchette des parties est
-- gardée (segments touchés, détail tour par tour) avec des stats avancées
-- calculées par l'appli (9 premières fléchettes, doubles de fin, 100+ / 140+,
-- marques par manche au Cricket…). Les parties d'avant n'en ont pas.
-- Relançable. À lancer en postgres :
--   psql -U postgres -d postgres -f 2026-12-01_ma_page.sql

begin;

-- throws : manches séparées par « , », fléchettes par « . » :
--   o20 / i20 = simple extérieur / intérieur, d20, t20, b = 25, B = 50, m = ratée
--   01 : « <reste avant>:<fléchettes> », « ! » à la fin = bust, « * » = fini
-- adv : nombres calculés par l'appli (clé → valeur), additionnés par gb_mypage
alter table public.gb_game_players add column if not exists throws text;
alter table public.gb_game_players add column if not exists adv jsonb;

-- Ajouté après gb_submit, une fois par joueur de la partie (son jeton)
create or replace function public.gb_game_extra(p_token text, p_cid text,
                                                p_throws text, p_adv jsonb)
 returns boolean
 language plpgsql security definer
 set search_path to 'public'
as $$
declare v_pid bigint; v_gid bigint;
begin
  v_pid := gb__auth(p_token);
  select id into v_gid from gb_games where client_id = p_cid;
  if v_gid is null then
    return false;
  end if;
  if length(coalesce(p_throws, '')) > 30000
     or coalesce(p_throws, '') !~ '^[0-9oidtbBm.,:!*]*$' then
    raise exception 'values';
  end if;
  if p_adv is not null and (jsonb_typeof(p_adv) <> 'object'
       or length(p_adv::text) > 4000) then
    raise exception 'values';
  end if;
  update gb_game_players
     set throws = nullif(p_throws, ''),
         adv = p_adv
   where game_id = v_gid and player_id = v_pid;
  return found;
end $$;

-- Historique : + gid (pour ouvrir le détail d'une partie) et « suivie »
create or replace function public.gb_history(p_id bigint, p_before timestamptz default null,
                                             p_limit int default 30)
 returns jsonb
 language sql stable security definer
 set search_path to 'public'
as $$
  select coalesce(jsonb_agg(r.j order by r.date desc), '[]')
    from (
      select g.played_at as date,
             jsonb_build_object(
               'gid', g.id,
               'date', g.played_at, 'kind', g.kind, 'mode', g.mode, 'variant', g.variant,
               'won', gp.won,
               'avg', case when gp.darts > 0 then round(gp.points * 3.0 / gp.darts, 1) else 0 end,
               'mpr', case when gp.darts > 0 then round(gp.marks * 3.0 / gp.darts, 2) else 0 end,
               'checkout', gp.checkout, 'darts', gp.darts, 'points', gp.points,
               'n180', gp.n180, 'highest', gp.highest, 'n', g.n_players,
               'online', g.link is not null,
               'tracked', gp.throws is not null,
               'with', coalesce((
                 select jsonb_agg(jsonb_build_object(
                          'id', o.player_id, 'pseudo', p.pseudo, 'color', p.color, 'won', o.won)
                          order by o.won desc, p.pseudo)
                   from (select distinct on (o.player_id) o.player_id, o.won
                           from gb_game_players o
                           join gb_games og on og.id = o.game_id
                          where o.player_id <> p_id
                            and (og.id = g.id or (g.link is not null and og.link = g.link))
                          order by o.player_id, o.won desc) o
                   join gb_players p on p.id = o.player_id), '[]')) as j
        from gb_game_players gp join gb_games g on g.id = gp.game_id
       where gp.player_id = p_id
         and (p_before is null or g.played_at < p_before)
       order by g.played_at desc
       limit least(greatest(coalesce(p_limit, 30), 1), 50)) r
$$;

-- Ma page d'un joueur (n'importe lequel). p_kind : null = tous les jeux,
-- sinon x01 | cricket | practice ; p_days : null = depuis toujours.
create or replace function public.gb_mypage(p_id bigint, p_kind text default null,
                                            p_days int default null)
 returns jsonb
 language plpgsql stable security definer
 set search_path to 'public'
as $$
declare v gb_players; v_since timestamptz;
begin
  select * into v from gb_players where id = p_id;
  if v.id is null then
    raise exception 'unknown';
  end if;
  v_since := case when p_days is null then '-infinity'::timestamptz
                  else now() - make_interval(days => p_days) end;
  return (
    with mine as (
      select g.id, g.kind, g.variant, g.mode, g.played_at, gp.*
        from gb_game_players gp join gb_games g on g.id = gp.game_id
       where gp.player_id = p_id and g.played_at >= v_since
         and (p_kind is null or g.kind = p_kind)
    )
    select jsonb_build_object(
      'id', v.id, 'pseudo', v.pseudo, 'color', v.color,
      'since', v.created_at,
      -- Totaux par jeu
      'totals', coalesce((
        select jsonb_object_agg(kind, j) from (
          select kind, jsonb_build_object(
                   'games', count(*), 'wins', count(*) filter (where won),
                   'darts', sum(darts), 'points', sum(points), 'marks', sum(marks),
                   'n100', sum(n100), 'n180', sum(n180),
                   'highest', max(highest), 'checkout', max(checkout),
                   'bestAvg', max(case when darts >= 9 then round(points * 3.0 / darts, 2) end),
                   'bestMpr', max(case when darts >= 9 then round(marks * 3.0 / darts, 2) end),
                   'tracked', count(*) filter (where throws is not null)) as j
            from mine group by kind) t), '{}'),
      -- Stats avancées : somme de chaque clé, par jeu
      'adv', coalesce((
        select jsonb_object_agg(kind, j) from (
          select kind, jsonb_object_agg(key, total) as j
            from (select m.kind, e.key, sum(e.value::numeric) as total
                    from mine m, jsonb_each_text(m.adv) e
                   where m.adv is not null and e.value ~ '^-?[0-9.]+$'
                   group by m.kind, e.key) s
           group by kind) t), '{}'),
      -- Segments touchés
      'zones', coalesce((
        select jsonb_object_agg(z, n) from (
          select x[1] as z, count(*) as n
            from mine m, regexp_matches(m.throws, '(m|b|B|[oidt][0-9]{1,2})', 'g') x
           where m.throws is not null
           group by x[1]) t), '{}'),
      -- Courbe : les 200 dernières parties (plus anciennes d'abord)
      'series', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'd', played_at, 'k', kind, 'v', variant, 'm', mode, 'w', won,
                 'avg', case when darts > 0 then round(points * 3.0 / darts, 2) end,
                 'mpr', case when darts > 0 then round(marks * 3.0 / darts, 2) end,
                 'co', checkout, 'n180', n180, 'darts', darts, 'pts', points,
                 'f9', case when (adv->>'f9d')::numeric > 0
                            then round((adv->>'f9p')::numeric * 3 / (adv->>'f9d')::numeric, 2) end)
                 order by played_at)
          from (select * from mine order by played_at desc limit 200) s), '[]')));
end $$;

-- Détail d'une partie : tous les joueurs (et la partie de l'adversaire en
-- ligne, reliée par link), avec leurs fléchettes
create or replace function public.gb_game_detail(p_gid bigint)
 returns jsonb
 language sql stable security definer
 set search_path to 'public'
as $$
  select jsonb_build_object(
    'gid', g.id, 'date', g.played_at, 'kind', g.kind, 'mode', g.mode,
    'variant', g.variant, 'start', g.start_score, 'n', g.n_players,
    'online', g.link is not null,
    'players', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', p.id, 'pseudo', p.pseudo, 'color', p.color,
               'won', gp.won, 'team', gp.team, 'darts', gp.darts,
               'points', gp.points, 'marks', gp.marks, 'highest', gp.highest,
               'n100', gp.n100, 'n180', gp.n180, 'checkout', gp.checkout,
               'remaining', gp.remaining, 'throws', gp.throws, 'adv', gp.adv)
               order by gp.won desc, p.pseudo)
        from gb_game_players gp
        join gb_games og on og.id = gp.game_id
        join gb_players p on p.id = gp.player_id
       where og.id = g.id or (g.link is not null and og.link = g.link)), '[]'))
    from gb_games g
   where g.id = p_gid
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.gb_game_extra(text, text, text, jsonb)',
    'public.gb_history(bigint, timestamptz, int)',
    'public.gb_mypage(bigint, text, int)',
    'public.gb_game_detail(bigint)'] loop
    execute format('alter function %s owner to rc_owner', f);
    execute format('grant execute on function %s to anon', f);
  end loop;
end $$;

commit;

notify pgrst, 'reload schema';
