-- Season 2 reconstruction: fills the replay between the starting-board snapshot and
-- the Dec 24 snapshot with every logged action plus the most likely moves.
-- Every row it adds is marked guess = true and shows "🔍 reconstructed" in the replay.
-- Safe to run again: it deletes its own rows first.
-- Needs: the latest schema.sql, and the "Season 2 starting positions" snapshot.

alter table replay_log add column if not exists guess boolean not null default false;

delete from replay_log where guess;

-- The 🇮🇱 at (11,9) on the start screenshot was the deleted duplicate account.
-- The real YuviElProMaxs most likely started where he is now, (14,8): from there range 4
-- reaches both W.D Goonster and PRAT, and his AP leaves no room for moves.
update replay_log r set board = (
  select jsonb_agg(case when e->>'name' = 'YuviElProMaxs'
                        then e || '{"x": 14, "y": 8}'::jsonb else e end)
  from jsonb_array_elements(r.board) e)
where kind = 'snapshot' and detail = 'Season 2 starting positions';

drop table if exists st;
create temp table st (id uuid, name text, x int, y int, hp int, ap int, range int, alive boolean);

-- starting board from the screenshot snapshot (everyone 3 HP, 2 AP, range 2)
insert into st
select (e->>'id')::uuid, e->>'name', (e->>'x')::int, (e->>'y')::int, 3, 2, 2, true
from (select board from replay_log where kind = 'snapshot' and detail = 'Season 2 starting positions'
      order by id desc limit 1) r, jsonb_array_elements(r.board) e;

do $$
declare
  st_ts timestamptz; r record; tgt st; act st; kind text; det text;
begin
  if not exists (select 1 from st) then
    raise exception 'Run the "Season 2 starting positions" snapshot first';
  end if;

  -- step list: New York time, action, actor, target, extra
  --   move: extra = up/down/left/right      give: extra = amount
  --   hit: one attack (a kill is detected automatically, +1 AP bounty)
  --   payout: extra = jury winner (or null)  join: extra = 'x,y'
  for r in select * from (values
    ('2026-12-16 08:36', 'join',    'nick',            null,              '8,17'),
    ('2026-12-16 08:37', 'upgrade', 'nick',            null,              null),
    ('2026-12-16 09:00', 'move',    'Alloy',           null,              'left'),
    ('2026-12-16 09:01', 'move',    'Alloy',           null,              'down'),
    ('2026-12-16 09:30', 'move',    'JiggleWiggle123', null,              'left'),
    ('2026-12-16 09:31', 'move',    'JiggleWiggle123', null,              'left'),
    ('2026-12-16 10:18', 'move',    'DP95',            null,              'down'),
    ('2026-12-16 10:19', 'hit',     'DP95',            'W.D Goonster',    null),
    ('2026-12-16 16:00', 'payout',  null,              null,              null),
    ('2026-12-16 17:37', 'upgrade', 'SaranWrap',       null,              null),
    ('2026-12-16 17:38', 'give',    'SaranWrap',       'Alloy',           '1'),
    ('2026-12-16 17:38', 'upgrade', 'Alloy',           null,              null),
    ('2026-12-17 16:00', 'payout',  null,              null,              null),
    ('2026-12-17 17:43', 'upgrade', 'JiggleWiggle123', null,              null),
    ('2026-12-17 18:30', 'move',    'W.D Goonster',    null,              'left'),
    ('2026-12-17 18:31', 'move',    'W.D Goonster',    null,              'left'),
    ('2026-12-17 18:32', 'move',    'W.D Goonster',    null,              'down'),
    ('2026-12-17 19:58', 'upgrade', 'YuviElProMaxs',   null,              null),
    ('2026-12-17 20:11', 'upgrade', 'YuviElProMaxs',   null,              null),
    ('2026-12-17 22:35', 'upgrade', 'PRAT',            null,              null),
    ('2026-12-18 16:00', 'payout',  null,              null,              null),
    ('2026-12-18 21:53', 'hit',     'PRAT',            'RadianceExists',  null),
    ('2026-12-18 21:53', 'hit',     'PRAT',            'RadianceExists',  null),
    ('2026-12-18 21:53', 'hit',     'PRAT',            'RadianceExists',  null),
    ('2026-12-19 18:00', 'move',    'DP95',            null,              'left'),
    ('2026-12-19 18:01', 'move',    'DP95',            null,              'left'),
    ('2026-12-20 14:42', 'move',    'la fairs',        null,              'right'),
    ('2026-12-20 14:43', 'move',    'la fairs',        null,              'up'),
    ('2026-12-20 14:44', 'hit',     'la fairs',        'HackedCrusade',   null),
    ('2026-12-20 14:44', 'hit',     'la fairs',        'HackedCrusade',   null),
    ('2026-12-20 14:44', 'hit',     'la fairs',        'HackedCrusade',   null),
    ('2026-12-21 08:36', 'move',    'nick',            null,              'up'),
    ('2026-12-21 08:37', 'move',    'nick',            null,              'up'),
    ('2026-12-21 08:38', 'give',    'Alloy',           'nick',            '2'),
    ('2026-12-21 08:38', 'hit',     'nick',            'Ozzy',            null),
    ('2026-12-21 08:38', 'hit',     'nick',            'Ozzy',            null),
    ('2026-12-21 08:38', 'hit',     'nick',            'Ozzy',            null),
    ('2026-12-21 09:00', 'move',    'nick',            null,              'left'),
    ('2026-12-21 16:00', 'payout',  null,              null,              'putta'),
    ('2026-12-21 17:35', 'upgrade', 'PRAT',            null,              null),
    ('2026-12-21 19:44', 'hit',     'YuviElProMaxs',   'W.D Goonster',    null),
    ('2026-12-21 19:44', 'hit',     'YuviElProMaxs',   'W.D Goonster',    null),
    ('2026-12-22 08:13', 'upgrade', 'JiggleWiggle123', null,              null),
    ('2026-12-22 12:16', 'move',    'bomb',            null,              'left'),
    ('2026-12-22 12:17', 'upgrade', 'bomb',            null,              null),
    ('2026-12-22 12:18', 'hit',     'bomb',            'nick',            null),
    ('2026-12-22 16:00', 'payout',  null,              null,              'putta'),
    ('2026-12-22 19:00', 'move',    'PRAT',            null,              'left'),
    ('2026-12-23 08:06', 'give',    'Alloy',           'nick',            '1'),
    ('2026-12-23 08:07', 'hit',     'nick',            'bomb',            null),
    ('2026-12-23 08:07', 'hit',     'nick',            'bomb',            null),
    ('2026-12-23 08:07', 'hit',     'nick',            'bomb',            null),
    ('2026-12-23 08:07', 'give',    'Alloy',           'JiggleWiggle123', '1'),
    ('2026-12-23 08:07', 'heal',    'JiggleWiggle123', 'nick',            null),
    ('2026-12-23 08:58', 'hit',     'DP95',            'Tung Tung God',   null),
    ('2026-12-23 08:58', 'hit',     'DP95',            'Tung Tung God',   null),
    ('2026-12-23 08:58', 'hit',     'DP95',            'Tung Tung God',   null),
    ('2026-12-23 16:00', 'payout',  null,              null,              null),
    ('2026-12-23 20:31', 'hit',     'YuviElProMaxs',   'PRAT',            null),
    ('2026-12-23 20:31', 'hit',     'YuviElProMaxs',   'PRAT',            null),
    ('2026-12-23 20:31', 'hit',     'YuviElProMaxs',   'PRAT',            null),
    ('2026-12-23 21:36', 'move',    'la fairs',        null,              'up'),
    ('2026-12-23 21:37', 'hit',     'la fairs',        'whipped cream',   null),
    ('2026-12-23 21:37', 'hit',     'la fairs',        'whipped cream',   null),
    ('2026-12-23 21:37', 'hit',     'la fairs',        'whipped cream',   null)
  ) v(t, what, actor, target, extra)
  loop
    st_ts := (r.t || ':00')::timestamp at time zone 'America/New_York';
    select * into act from st where name = r.actor;
    select * into tgt from st where name = r.target;
    kind := r.what; det := null;

    if r.what = 'join' then
      insert into st select id, name, split_part(r.extra, ',', 1)::int, split_part(r.extra, ',', 2)::int, 3, 2, 2, true
      from players where name = r.actor;
      kind := 'snapshot'; det := r.actor || ' joins the game (spawn spot guessed)';
    elsif r.what = 'move' then
      update st set x = x + case r.extra when 'left' then -1 when 'right' then 1 else 0 end,
                    y = y + case r.extra when 'up' then -1 when 'down' then 1 else 0 end,
                    ap = ap - 1 where name = r.actor;
      det := r.extra;
    elsif r.what = 'upgrade' then
      update st set range = range + 1, ap = ap - 2 where name = r.actor;
      det := 'range ' || (act.range + 1);
    elsif r.what = 'give' then
      update st set ap = ap - r.extra::int where name = r.actor;
      update st set ap = ap + r.extra::int where name = r.target;
      det := r.extra || ' AP';
    elsif r.what = 'heal' then
      update st set ap = ap - 2 where name = r.actor;
      update st set hp = least(3, hp + 1) where name = r.target;
    elsif r.what = 'hit' then
      update st set ap = ap - 1 where name = r.actor;
      update st set hp = hp - 1, alive = hp - 1 > 0 where name = r.target;
      kind := case when tgt.hp - 1 <= 0 then 'kill' else 'attack' end;
      if kind = 'kill' then update st set ap = ap + 1 where name = r.actor; end if;
      det := greatest(0, tgt.hp - 1) || ' HP left';
    elsif r.what = 'payout' then
      update st set ap = ap + 1 where alive;
      if r.extra is not null then update st set ap = ap + 1 where name = r.extra; end if;
      det := r.extra;
    end if;

    insert into replay_log (ts, kind, actor, target, detail, test, guess, board)
    select st_ts, kind, r.actor, r.target, det, false, true,
           jsonb_agg(jsonb_build_object('id', id, 'name', name, 'x', x, 'y', y, 'hp', hp,
                     'ap', ap, 'range', range, 'alive', alive) order by name)
    from st;
  end loop;
end $$;

-- How well does the reconstruction land on the real Dec 24 board? (should list nobody)
select st.name, st.x || ',' || st.y as reconstructed, p.x || ',' || p.y as real
from st join players p on p.id = st.id
where st.x is distinct from p.x or st.y is distinct from p.y;
