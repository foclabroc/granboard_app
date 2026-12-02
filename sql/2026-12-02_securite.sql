-- Foclaboard : check-up sécurité (v0.6.44).
--  1. Liaison d'un écran : au plus 30 codes faux par minute (tous téléphones
--     confondus, réponse « tv_busy »), code tiré au hasard sûr
--     (gen_random_bytes au lieu de random()).
--  2. Inscriptions : au plus 20 nouveaux comptes par heure (« too_many »).
--  3. Accents cassés (fichiers chargés dans un mauvais encodage) :
--     gb_tv_open, gb_tv_link, gb_tv_push, gb_submit recréées en UTF-8.
--  4. Direct (gb_live_push) : les joueurs de la partie ne sont plus pris sur
--     parole, seulement ceux dont le téléphone envoie le jeton (p_tokens).
--  5. Photos, sons et voix (gb_media) : seulement pour un compte connecté
--     ou un écran relié (jeton « tv:<code>:<clé> ») ; sinon rien (l'appli
--     garde ce qu'elle a déjà en cache).
--  6. Sessions inutilisées depuis 6 mois supprimées (ici, puis à chaque
--     connexion / inscription).
-- Relançable. À lancer en postgres, en UTF-8 :
--   PGCLIENTENCODING=UTF8 psql -U postgres -d postgres -f 2026-12-02_securite.sql

\encoding UTF8
begin;

-- Compteur d'essais (tv_link = code d'écran faux)
create table if not exists public.gb_rate (
  k  text not null,
  at timestamptz not null default now()
);
create index if not exists gb_rate_k_at on public.gb_rate (k, at);
alter table public.gb_rate owner to rc_owner;
revoke all on public.gb_rate from public, anon, authenticated;

-- ---------------------------------------------------------------- écrans
create or replace function public.gb_tv_open(p_name text default null)
 returns jsonb
 language plpgsql security definer
 set search_path to 'public'
as $$
declare
  v_alpha constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; -- 32 signes
  v_code text;
  v_key  text := encode(extensions.gen_random_bytes(16), 'hex');
  v_rnd  bytea;
  i int;
begin
  -- Ménage : salons inactifs depuis 2 jours
  delete from gb_tv where updated_at < now() - interval '2 days';
  loop
    v_rnd := extensions.gen_random_bytes(4);
    v_code := '';
    for i in 0..3 loop
      -- 256 est un multiple de 32 : tirage uniforme
      v_code := v_code || substr(v_alpha, 1 + get_byte(v_rnd, i) % 32, 1);
    end loop;
    exit when not exists (select 1 from gb_tv where code = v_code);
  end loop;
  insert into gb_tv (code, tv_key_hash, tv_name)
  values (v_code, gb__sha(v_key), left(coalesce(nullif(btrim(p_name), ''), 'Écran'), 20));
  return jsonb_build_object('code', v_code, 'key', v_key, 'topic', gb__tv_topic(v_code));
end $$;

create or replace function public.gb_tv_link(p_code text, p_name text default null)
 returns jsonb
 language plpgsql security definer
 set search_path to 'public'
as $$
declare
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_key  text := encode(extensions.gen_random_bytes(16), 'hex');
  v_name text;
begin
  -- Trop de codes faux dans la dernière minute : on refuse (code deviné au hasard)
  if (select count(*) from gb_rate
       where k = 'tv_link' and at > now() - interval '1 minute') >= 30 then
    return jsonb_build_object('error', 'tv_busy');
  end if;
  update gb_tv
     set host_key_hash = gb__sha(v_key),
         host_name = left(btrim(coalesce(p_name, '')), 16),
         state = jsonb_build_object('screen', 'lobby', 'host', left(btrim(coalesce(p_name, '')), 16)),
         seq = seq + 1,
         updated_at = now()
   where code = v_code
  returning coalesce(tv_name, 'Écran') into v_name;
  if v_name is null then
    delete from gb_rate where at < now() - interval '1 day';
    insert into gb_rate (k) values ('tv_link');
    return jsonb_build_object('error', 'tv_code');
  end if;
  perform rc__rt_safe(gb__tv_topic(v_code), 'gb', jsonb_build_object('seq', 0));
  return jsonb_build_object('code', v_code, 'host_key', v_key, 'name', v_name);
end $$;

create or replace function public.gb_tv_push(p_code text, p_host_key text, p_state jsonb)
 returns bigint
 language plpgsql security definer
 set search_path to 'public'
as $$
declare v_seq bigint;
begin
  if octet_length(p_state::text) > 131072 then
    raise exception 'too_big';
  end if;
  update gb_tv
     set state = p_state, seq = seq + 1, updated_at = now()
   where code = upper(p_code) and host_key_hash = gb__sha(coalesce(p_host_key, ''))
  returning seq into v_seq;
  if v_seq is null then
    raise exception 'tv_host';  -- code inconnu ou un autre téléphone a pris la main
  end if;
  perform rc__rt_safe(gb__tv_topic(upper(p_code)), 'gb', jsonb_build_object('seq', v_seq));
  return v_seq;
end $$;

-- ---------------------------------------------------------------- comptes
create or replace function public.gb_register(p_pseudo text, p_pin text, p_color integer default 0)
 returns jsonb
 language plpgsql security definer
 set search_path to 'public'
as $$
declare
  v_pseudo text := btrim(coalesce(p_pseudo, ''));
  v_pid bigint;
begin
  if char_length(v_pseudo) < 2 or char_length(v_pseudo) > 16 then
    raise exception 'pseudo';
  end if;
  if coalesce(p_pin, '') !~ '^[0-9]{4}$' then
    raise exception 'pin_format';
  end if;
  -- Création de comptes en masse
  if (select count(*) from gb_players where created_at > now() - interval '1 hour') >= 20 then
    raise exception 'too_many';
  end if;
  if exists (select 1 from gb_players where lower(pseudo) = lower(v_pseudo)) then
    raise exception 'taken';
  end if;
  delete from gb_sessions where used_at < now() - interval '180 days';
  insert into gb_players (pseudo, pin_hash, color)
  values (v_pseudo, extensions.crypt(p_pin, extensions.gen_salt('bf', 8)), greatest(0, coalesce(p_color, 0)))
  returning id into v_pid;
  return gb__account(v_pid, gb__session(v_pid));
end $$;

create or replace function public.gb_login(p_pseudo text, p_pin text)
 returns jsonb
 language plpgsql security definer
 set search_path to 'public'
as $$
declare v gb_players;
begin
  delete from gb_sessions where used_at < now() - interval '180 days';
  select * into v from gb_players where lower(pseudo) = lower(btrim(coalesce(p_pseudo, '')));
  if v.id is null then
    return jsonb_build_object('error', 'unknown');
  end if;
  if v.locked_until is not null and v.locked_until > now() then
    return jsonb_build_object('error', 'locked',
      'minutes', ceil(extract(epoch from v.locked_until - now()) / 60));
  end if;
  if extensions.crypt(coalesce(p_pin, ''), v.pin_hash) <> v.pin_hash then
    update gb_players
       set fails = fails + 1,
           locked_until = case when fails + 1 >= 5 then now() + interval '15 minutes' end
     where id = v.id;
    return jsonb_build_object('error', 'pin', 'left', greatest(0, 4 - v.fails));
  end if;
  update gb_players set fails = 0, locked_until = null, seen_at = now() where id = v.id;
  return gb__account(v.id, gb__session(v.id));
end $$;

delete from public.gb_sessions where used_at < now() - interval '180 days';

-- ---------------------------------------------------------------- parties
create or replace function public.gb_submit(p_game jsonb)
 returns bigint
 language plpgsql security definer
 set search_path to 'public'
as $$
declare
  v_gid bigint;
  v_pid bigint;
  p jsonb;
  v_seen bigint[] := '{}';
  v_kind text := coalesce(nullif(p_game->>'kind', ''), 'x01');
  v_darts int; v_points int; v_marks int; v_high int;
begin
  if coalesce(p_game->>'cid', '') = '' then
    raise exception 'cid';
  end if;
  if v_kind not in ('x01', 'cricket', 'practice') then
    raise exception 'kind';
  end if;
  select id into v_gid from gb_games where client_id = p_game->>'cid';
  if v_gid is not null then
    return v_gid;
  end if;
  if jsonb_typeof(p_game->'players') <> 'array' or jsonb_array_length(p_game->'players') = 0 then
    raise exception 'players';
  end if;

  insert into gb_games (client_id, kind, variant, mode, start_score, is_freeze, in_rule, out_rule, rounds, n_players)
  values (p_game->>'cid', v_kind,
          left(p_game->>'variant', 20),
          left(coalesce(p_game->>'mode', '?'), 30),
          coalesce((p_game->>'start')::int, 0),
          coalesce((p_game->>'freeze')::boolean, false),
          left(p_game->>'in', 10),
          left(p_game->>'out', 10),
          nullif(p_game->>'rounds', '')::int,
          greatest(1, coalesce((p_game->>'n')::int, 1)))
  returning id into v_gid;

  for p in select * from jsonb_array_elements(p_game->'players') loop
    v_pid := gb__auth(p->>'token');
    if v_pid = any(v_seen) then
      raise exception 'duplicate';
    end if;
    v_seen := v_seen || v_pid;
    v_darts  := coalesce((p->>'darts')::int, 0);
    v_points := coalesce((p->>'points')::int, 0);
    v_marks  := coalesce((p->>'marks')::int, 0);
    v_high   := coalesce((p->>'highest')::int, 0);
    -- Garde-fous (valeurs impossibles = refus)
    if v_darts < 0 or v_darts > 3000 or v_marks < 0
       or (v_kind <> 'practice' and v_points < 0) then
      raise exception 'values';
    end if;
    -- Entraînement : score du jeu (peut être négatif : Bob's 27, CR Multiple…)
    if v_kind = 'practice' and (v_points < -100000 or v_points > 2000000
         or v_marks > v_darts) then
      raise exception 'values';
    end if;
    if v_kind = 'x01' and (v_points > v_darts * 60 or v_high > 180
         or coalesce((p->>'n180')::int, 0) * 3 > v_darts
         or coalesce((p->>'checkout')::int, 0) > 180) then
      raise exception 'values';
    end if;
    -- Cricket : 3 marques au plus par fléchette, 9 par manche ;
    -- Cut Throat à 8 joueurs : jusqu'à 60 points donnés à 7 adversaires
    if v_kind = 'cricket' and (v_marks > v_darts * 3 or v_high > 9
         or v_points > v_darts * 60 * 7) then
      raise exception 'values';
    end if;
    insert into gb_game_players (game_id, player_id, team, won, darts, points, highest,
                                 n100, n180, checkout, remaining, marks)
    values (v_gid, v_pid,
            nullif(p->>'team', '')::int,
            coalesce((p->>'won')::boolean, false),
            v_darts, v_points, v_high,
            case when v_kind = 'x01' then coalesce((p->>'n100')::int, 0) else 0 end,
            case when v_kind = 'x01' then coalesce((p->>'n180')::int, 0) else 0 end,
            case when v_kind = 'x01' then nullif(p->>'checkout', '')::int end,
            coalesce((p->>'remaining')::int, 0),
            v_marks);
  end loop;
  return v_gid;
end $$;

-- Direct : joueurs = moi + ceux dont le jeton est envoyé (comptes du même
-- téléphone). p_players n'est plus lu (gardé pour les anciennes versions).
drop function if exists public.gb_live_push(text, jsonb, bigint[]);
create or replace function public.gb_live_push(p_token text, p_state jsonb,
                                               p_players bigint[] default null,
                                               p_tokens text[] default null)
 returns integer
 language plpgsql security definer
 set search_path to 'public'
as $$
declare v_pid bigint := gb__auth(p_token); v_seq int;
begin
  delete from gb_live where updated_at < now() - interval '1 day';
  if p_state is null then
    delete from gb_live where owner_id = v_pid;
    return 0;
  end if;
  if pg_column_size(p_state) > 400000 then raise exception 'live_big'; end if;
  insert into gb_live (owner_id, players, state)
  values (v_pid,
          array(select distinct x from (
                  select v_pid as x
                  union
                  select s.player_id from gb_sessions s
                   where s.token_hash = any (
                     select gb__sha(t) from unnest((coalesce(p_tokens, '{}'))[1:16]) t)) y),
          p_state)
  on conflict (owner_id) do update
     set players = excluded.players, state = excluded.state,
         seq = gb_live.seq + 1, updated_at = now()
  returning seq into v_seq;
  return v_seq;
end $$;

-- ---------------------------------------------------------------- médias
-- Jeton accepté : session d'un compte, ou « tv:<code>:<clé> » d'un écran
create or replace function public.gb__media_ok(p_token text)
 returns boolean
 language sql stable
 set search_path to 'public'
as $$
  select case
    when coalesce(p_token, '') = '' then false
    when p_token like 'tv:%' then exists (
      select 1 from gb_tv
       where code = upper(split_part(p_token, ':', 2))
         and tv_key_hash = gb__sha(split_part(p_token, ':', 3)))
    else exists (
      select 1 from gb_sessions
       where token_hash = gb__sha(p_token)
         and used_at > now() - interval '180 days')
  end
$$;

drop function if exists public.gb_media(bigint[], jsonb);
create or replace function public.gb_media(p_ids bigint[], p_known jsonb default '{}'::jsonb,
                                           p_token text default null)
 returns jsonb
 language sql stable security definer
 set search_path to 'public'
as $$
  select case when not gb__media_ok(p_token) then '{}'::jsonb else (
  select coalesce(jsonb_object_agg(p.id::text,
           case when coalesce(m.v, 0) = coalesce((p_known->>(p.id::text))::int, -1)
                then jsonb_build_object('v', coalesce(m.v, 0))
                else jsonb_build_object('v', coalesce(m.v, 0), 'photo', m.photo,
                                        'sound', coalesce(m.sound, ''),
                                        'voice', case when m.sound = 'voice' then m.voice end,
                                        'board', coalesce(m.board, ''))
           end), '{}'::jsonb)
    from gb_players p left join gb_media m on m.player_id = p.id
   where p.id = any (p_ids[1:32])) end
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.gb_tv_open(text)',
    'public.gb_tv_link(text, text)',
    'public.gb_tv_push(text, text, jsonb)',
    'public.gb_register(text, text, integer)',
    'public.gb_login(text, text)',
    'public.gb_submit(jsonb)',
    'public.gb_live_push(text, jsonb, bigint[], text[])',
    'public.gb_media(bigint[], jsonb, text)'] loop
    execute format('alter function %s owner to rc_owner', f);
    execute format('revoke all on function %s from public', f);
    execute format('grant execute on function %s to anon', f);
  end loop;
  -- interne : fermée à l'API
  alter function public.gb__media_ok(text) owner to rc_owner;
  revoke all on function public.gb__media_ok(text) from public, anon, authenticated;
end $$;

commit;

notify pgrst, 'reload schema';
