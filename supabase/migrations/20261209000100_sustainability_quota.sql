-- Dedicated counters, accessible only by the Edge Function's service role.
create table public.fb_sustainability_daily (
  quota_day date not null,
  bucket text not null,
  used integer not null check (used > 0),
  primary key (quota_day, bucket)
);
alter table public.fb_sustainability_daily enable row level security;
revoke all on public.fb_sustainability_daily from public, anon, authenticated;

create function public.fb_take_sustainability_quota(p_user uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  bucket_day date := timezone('UTC', now())::date;
  accepted integer;
begin
  if p_user is null then return false; end if;
  begin
    insert into public.fb_sustainability_daily as q values (bucket_day, p_user::text, 1)
      on conflict (quota_day, bucket) do update set used = q.used + 1 where q.used < 5
      returning used into accepted;
    if accepted is null then return false; end if;
    insert into public.fb_sustainability_daily as q values (bucket_day, 'global', 1)
      on conflict (quota_day, bucket) do update set used = q.used + 1 where q.used < 100
      returning used into accepted;
    if accepted is null then raise exception using errcode = 'P0002', message = 'quota'; end if;
  exception when no_data_found then
    -- Roll back the per-user increment if the aggregate cap was reached.
    return false;
  end;
  delete from public.fb_sustainability_daily where quota_day < bucket_day - 7;
  return true;
end;
$$;
revoke all on function public.fb_take_sustainability_quota(uuid) from public, anon, authenticated;
grant execute on function public.fb_take_sustainability_quota(uuid) to service_role;
