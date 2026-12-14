-- Run after migration in an isolated test database; all changes roll back.
begin;
truncate public.fb_sustainability_daily;
do $$
declare
  account uuid := '10000000-0000-0000-0000-000000000001';
  count_before integer;
begin
  if has_function_privilege('anon', 'public.fb_take_sustainability_quota(uuid)', 'EXECUTE') or
     has_function_privilege('authenticated', 'public.fb_take_sustainability_quota(uuid)', 'EXECUTE') then
    raise exception 'client can take quota directly';
  end if;
  if not has_function_privilege('service_role', 'public.fb_take_sustainability_quota(uuid)', 'EXECUTE') then
    raise exception 'service role cannot take quota';
  end if;
  for i in 1..5 loop
    if not public.fb_take_sustainability_quota(account) then
      raise exception 'premature user limit';
    end if;
  end loop;
  if public.fb_take_sustainability_quota(account) then
    raise exception 'daily user limit exceeded';
  end if;
  update public.fb_sustainability_daily set used = 100 where bucket = 'global';
  if public.fb_take_sustainability_quota('10000000-0000-0000-0000-000000000002') then
    raise exception 'global limit exceeded';
  end if;
  select count(*) into count_before from public.fb_sustainability_daily where bucket <> 'global';
  if count_before <> 1 then raise exception 'globally denied request consumed a user quota'; end if;
end $$;
rollback;
